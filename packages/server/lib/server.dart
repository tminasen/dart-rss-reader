import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_static/shelf_static.dart';

import 'src/articles_handler.dart';
import 'src/cors_middleware.dart';
import 'src/feeds_handler.dart';
import 'src/repository/article_repository.dart';
import 'src/repository/subscription_repository.dart';

export 'src/default_subscription_repository.dart';
export 'src/feed_client.dart';
export 'src/feed_fetch_exception.dart';
export 'src/fetch_feed_command.dart';

/// [staticDirectory] を指定すると、API で処理されなかったリクエストに対して
/// そのディレクトリのファイルを配信する（`/` は `index.html`）。
/// 存在しないディレクトリを指定すると [ArgumentError] を投げる。
Handler buildHandler({
  required SubscriptionRepository subscriptionRepository,
  required ArticleRepository articleRepository,
  Set<String> allowedOrigins = const {},
  void Function(String message, bool isError)? logger,
  String? staticDirectory,
}) {
  final router = Router()
    ..get('/healthz', (Request request) => Response.ok('ok'))
    ..get('/feeds', feedsHandler(subscriptionRepository, articleRepository))
    ..get('/articles', listArticlesHandler(articleRepository))
    ..patch('/articles/<id>', updateArticleHandler(articleRepository));
  // API を先に評価し、どのルートにもマッチしなかったときだけ静的ファイルを探す
  // （API ハンドラ自身が返す 404 はそのまま返す）。
  final Handler handler = staticDirectory == null
      ? router.call
      : Cascade(
              shouldCascade: (response) =>
                  identical(response, Router.routeNotFound),
            )
            .add(router.call)
            .add(
              createStaticHandler(
                staticDirectory,
                defaultDocument: 'index.html',
              ),
            )
            .handler;
  return const Pipeline()
      .addMiddleware(logRequests(logger: logger))
      .addMiddleware(corsMiddleware(allowedOrigins: allowedOrigins))
      .addHandler(handler);
}

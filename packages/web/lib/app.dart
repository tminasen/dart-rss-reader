import 'dart:async';

import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:shared/shared.dart';

import 'src/components/article_list_section.dart';
import 'src/components/feed_info_section.dart';
import 'src/components/header.dart';
import 'src/theme.dart';

class App extends StatefulComponent {
  const App({
    required this.loadFeeds,
    required this.loadArticles,
    required this.updateArticleRead,
    this.becameVisible,
    super.key,
  });

  final Future<List<FeedSummary>> Function() loadFeeds;
  final Future<List<ArticleItem>> Function() loadArticles;
  final Future<ArticleItem> Function(String id, {required bool isRead})
  updateArticleRead;

  /// タブが表示に戻ったことの通知。省略時はタブ復帰では取得し直さない。
  final Stream<void>? becameVisible;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  /// ヘッダーの「更新」ボタンの押下を記事一覧へ伝える。
  final _refreshRequests = StreamController<void>.broadcast();

  @override
  void dispose() {
    _refreshRequests.close();
    super.dispose();
  }

  @override
  Component build(BuildContext context) {
    return div(
      styles: const Styles(
        minHeight: Unit.vh(100),
        backgroundColor: bgLightGray,
      ),
      [
        Header(onRefresh: () => _refreshRequests.add(null)),
        main_(
          styles: const Styles(
            maxWidth: Unit.pixels(880),
            margin: Margin.symmetric(horizontal: Unit.auto),
            padding: Padding.symmetric(vertical: Unit.pixels(32)),
            display: Display.flex,
            flexDirection: FlexDirection.column,
            gap: Gap.all(Unit.pixels(20)),
          ),
          [
            FeedInfoSection(loadFeeds: component.loadFeeds),
            ArticleListSection(
              loadArticles: component.loadArticles,
              updateArticleRead: component.updateArticleRead,
              refreshRequests: _refreshRequests.stream,
              becameVisible: component.becameVisible,
            ),
          ],
        ),
      ],
    );
  }
}

import 'dart:io';

import 'package:google_cloud_firestore/google_cloud_firestore.dart';
import 'package:sqlite3/sqlite3.dart';

import 'default_subscription_repository.dart';
import 'repository/article_repository.dart';
import 'repository/firestore_article_repository.dart';
import 'repository/firestore_subscription_repository.dart';
import 'repository/in_memory_article_repository.dart';
import 'repository/in_memory_subscription_repository.dart';
import 'repository/sqlite_article_repository.dart';
import 'repository/sqlite_schema.dart';
import 'repository/sqlite_subscription_repository.dart';
import 'repository/subscription_repository.dart';
import 'repository_config.dart';

/// 組み立てたリポジトリと、使い終わったときに呼ぶ [close]。
final class Repositories {
  const Repositories({
    required this.subscriptions,
    required this.articles,
    required this.close,
  });

  final SubscriptionRepository subscriptions;
  final ArticleRepository articles;
  final Future<void> Function() close;
}

/// [config] に従ってリポジトリを組み立てる。
/// [feedUrl] を指定したときは、その購読を未取得状態で登録する。
/// sqlite のときは DB の親ディレクトリを作り、マイグレーションを当てる。
/// firestore のときは [RepositoryConfig.databasePath] を使わない。
Future<Repositories> openRepositories(
  RepositoryConfig config, {
  String? feedUrl,
}) async {
  final Repositories repositories;
  switch (config.kind) {
    case RepositoryKind.memory:
      repositories = Repositories(
        subscriptions: InMemorySubscriptionRepository(),
        articles: InMemoryArticleRepository(),
        close: () async {},
      );
    case RepositoryKind.sqlite:
      final file = File(config.databasePath);
      file.parent.createSync(recursive: true);
      final db = sqlite3.open(config.databasePath);
      migrateSqliteSchema(db);
      repositories = Repositories(
        subscriptions: SqliteSubscriptionRepository(db),
        articles: SqliteArticleRepository(db),
        close: () async => db.close(),
      );
    case RepositoryKind.firestore:
      // プロジェクト ID と接続先は、ライブラリが環境変数
      // （GOOGLE_CLOUD_PROJECT、FIRESTORE_EMULATOR_HOST）から決める。
      final firestore = Firestore();
      repositories = Repositories(
        subscriptions: FirestoreSubscriptionRepository(firestore),
        articles: FirestoreArticleRepository(firestore),
        close: firestore.terminate,
      );
  }
  if (feedUrl != null) {
    await registerSubscriptions(repositories.subscriptions, [feedUrl]);
  }
  return repositories;
}

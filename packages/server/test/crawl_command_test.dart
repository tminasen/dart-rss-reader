import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:server/src/crawl_command.dart';
import 'package:server/src/json_logger.dart';
import 'package:server/src/repositories.dart';
import 'package:server/src/repository/sqlite_article_repository.dart';
import 'package:server/src/repository/sqlite_subscription_repository.dart';
import 'package:server/src/repository_config.dart';
import 'package:test/test.dart';

import 'repository/fixtures.dart';
import 'repository/sqlite_fixtures.dart';

final _now = DateTime.utc(2026, 11, 23, 9);

http.Response _rssOk(List<String> guids) {
  final items = [
    for (final g in guids)
      '<item><title>記事 $g</title>'
          '<link>https://tminasen.dev/posts/$g</link><guid>$g</guid></item>',
  ].join();
  return http.Response.bytes(
    utf8.encode(
      '<?xml version="1.0" encoding="UTF-8"?><rss version="2.0"><channel>'
      '<title>tminasen.dev</title><link>https://tminasen.dev/</link>'
      '<description>desc</description>$items</channel></rss>',
    ),
    200,
    headers: {'content-type': 'application/rss+xml'},
  );
}

final class _ClosingMockClient extends http.BaseClient {
  _ClosingMockClient(this._inner, this.onClose);

  final MockClient _inner;
  final void Function() onClose;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _inner.send(request);

  @override
  void close() {
    onClose();
    _inner.close();
  }
}

void main() {
  group('runCrawlCommand', () {
    // T29
    test(
      'should register FEED_URLS, crawl once, persist to SQLite, close client, '
      'and return 0 when all feeds succeed',
      () async {
        // Given: 2件のフィードを設定した SQLite 環境と両方 200 を返す MockClient
        final dbPath = tempDbPath();
        final env = {
          'REPOSITORY': 'sqlite',
          'DATABASE_PATH': dbPath,
          'FEED_URLS': '$feedUrlA,$feedUrlB',
        };
        var clientClosed = false;
        final sink = StringBuffer();
        final mockClient = MockClient((request) async {
          if (request.url.toString() == feedUrlA) return _rssOk(['a-1']);
          if (request.url.toString() == feedUrlB) return _rssOk(['b-1']);
          return http.Response('', 404);
        });

        // When: 1回巡回コマンドを実行する
        final exitCode = await runCrawlCommand(
          environment: env,
          createHttpClient: () =>
              _ClosingMockClient(mockClient, () => clientClosed = true),
          logger: JsonLogger(sink),
          now: () => _now,
        );

        // Then: 終了コード0・SQLite再オープンで2購読と記事が保存済み・クローズ済み・エラー出力空
        expect(exitCode, equals(0));
        expect(clientClosed, isTrue);
        expect(sink.toString(), isEmpty);

        final db = reopen(dbPath);
        final subscriptions = await SqliteSubscriptionRepository(db).findAll();
        final articles = await SqliteArticleRepository(db).find();
        expect(
          [for (final s in subscriptions) (s.feedUrl, s.lastFetchedAt)],
          [(feedUrlA, _now), (feedUrlB, _now)],
        );
        expect(articles, hasLength(2));
      },
    );

    // T30
    test(
      'should log error JSON for the failed feed and return 0 on partial failure',
      () async {
        // Given: feedUrlA が HTTP 500、feedUrlB が正常な memory 環境
        final env = {
          'REPOSITORY': 'memory',
          'FEED_URLS': '$feedUrlA,$feedUrlB',
        };
        final sink = StringBuffer();
        final mockClient = MockClient((request) async {
          if (request.url.toString() == feedUrlA) return http.Response('', 500);
          if (request.url.toString() == feedUrlB) return _rssOk(['b-1']);
          return http.Response('', 404);
        });

        // When: 1回巡回コマンドを実行する
        final exitCode = await runCrawlCommand(
          environment: env,
          createHttpClient: () => mockClient,
          logger: JsonLogger(sink),
          now: () => _now,
        );

        // Then: 終了コード0で、feedUrlA を含む ERROR の 1行 JSON が1件出力される
        expect(exitCode, equals(0));
        final output = sink.toString();
        expect(output, endsWith('\n'));
        final lines = output.substring(0, output.length - 1).split('\n');
        expect(lines, hasLength(1));
        final decoded = jsonDecode(lines.single) as Map<String, dynamic>;
        expect(decoded['severity'], equals('ERROR'));
        expect(decoded['message'], contains(feedUrlA));
      },
    );

    // T31
    test(
      'should log error JSON for each failed feed and return 1 when all feeds fail',
      () async {
        // Given: feedUrlA が HTTP 500、feedUrlB が HTTP 404 の memory 環境
        final env = {
          'REPOSITORY': 'memory',
          'FEED_URLS': '$feedUrlA,$feedUrlB',
        };
        final sink = StringBuffer();
        final mockClient = MockClient((request) async {
          if (request.url.toString() == feedUrlA) return http.Response('', 500);
          if (request.url.toString() == feedUrlB) return http.Response('', 404);
          return http.Response('', 404);
        });

        // When: 1回巡回コマンドを実行する
        final exitCode = await runCrawlCommand(
          environment: env,
          createHttpClient: () => mockClient,
          logger: JsonLogger(sink),
          now: () => _now,
        );

        // Then: 終了コード1で、2行の有効な ERROR JSON が出力される
        expect(exitCode, equals(1));
        final output = sink.toString();
        expect(output, endsWith('\n'));
        final lines = output.substring(0, output.length - 1).split('\n');
        expect(lines, hasLength(2));
        for (final line in lines) {
          final decoded = jsonDecode(line) as Map<String, dynamic>;
          expect(decoded['severity'], equals('ERROR'));
        }
      },
    );

    // T32
    test(
      'should log error JSON and return 1 without creating HTTP client when FEED_URLS is invalid',
      () async {
        // Given: 不正な FEED_URLS と生成時に記録する createHttpClient
        final env = {
          'REPOSITORY': 'memory',
          'FEED_URLS': 'ftp://invalid.example/feed.xml',
        };
        final sink = StringBuffer();
        var clientCreated = false;

        // When: 1回巡回コマンドを実行する
        final exitCode = await runCrawlCommand(
          environment: env,
          createHttpClient: () {
            clientCreated = true;
            return MockClient((_) async => http.Response('', 500));
          },
          logger: JsonLogger(sink),
          now: () => _now,
        );

        // Then: 終了コード1、ERROR の1行 JSON 出力、HTTP クライアント未生成
        expect(exitCode, equals(1));
        expect(clientCreated, isFalse);
        final output = sink.toString();
        expect(output, endsWith('\n'));
        final lines = output.substring(0, output.length - 1).split('\n');
        expect(lines, hasLength(1));
        final decoded = jsonDecode(lines.single) as Map<String, dynamic>;
        expect(decoded['severity'], equals('ERROR'));
      },
    );

    // T33
    test(
      'should return 0 and log error JSON for failed feed when one feed is 304 and one fails',
      () async {
        // Given: feedUrlA が HTTP 304、feedUrlB が HTTP 500 の memory 環境
        final env = {
          'REPOSITORY': 'memory',
          'FEED_URLS': '$feedUrlA,$feedUrlB',
        };
        final sink = StringBuffer();
        final mockClient = MockClient((request) async {
          if (request.url.toString() == feedUrlA) return http.Response('', 304);
          if (request.url.toString() == feedUrlB) return http.Response('', 500);
          return http.Response('', 404);
        });

        // When: 1回巡回コマンドを実行する
        final exitCode = await runCrawlCommand(
          environment: env,
          createHttpClient: () => mockClient,
          logger: JsonLogger(sink),
          now: () => _now,
        );

        // Then: 304 が成功扱いのため終了コード0、feedUrlB を含む ERROR JSON が1件出力される
        expect(exitCode, equals(0));
        final output = sink.toString();
        expect(output, endsWith('\n'));
        final lines = output.substring(0, output.length - 1).split('\n');
        expect(lines, hasLength(1));
        final decoded = jsonDecode(lines.single) as Map<String, dynamic>;
        expect(decoded['severity'], equals('ERROR'));
        expect(decoded['message'], contains(feedUrlB));
      },
    );

    // T34
    test(
      'should not duplicate existing subscriptions when re-run against SQLite DB',
      () async {
        // Given: 事前に feedUrlA を登録済みの SQLite DB
        final dbPath = tempDbPath();
        final initial = await openRepositories(
          RepositoryConfig(kind: RepositoryKind.sqlite, databasePath: dbPath),
          feedUrl: feedUrlA,
        );
        await initial.close();

        final env = {
          'REPOSITORY': 'sqlite',
          'DATABASE_PATH': dbPath,
          'FEED_URLS': '$feedUrlA,$feedUrlB',
        };
        final sink = StringBuffer();
        final mockClient = MockClient((request) async {
          if (request.url.toString() == feedUrlA) return _rssOk(['a-1']);
          if (request.url.toString() == feedUrlB) return _rssOk(['b-1']);
          return http.Response('', 404);
        });

        // When: 1回巡回コマンドを実行する
        final exitCode = await runCrawlCommand(
          environment: env,
          createHttpClient: () => mockClient,
          logger: JsonLogger(sink),
          now: () => _now,
        );

        // Then: 終了コード0で、SQLite DB の購読が重複なく [feedUrlA, feedUrlB] のみ
        expect(exitCode, equals(0));
        final db = reopen(dbPath);
        final subscriptions = await SqliteSubscriptionRepository(db).findAll();
        expect([
          for (final s in subscriptions) s.feedUrl,
        ], equals([feedUrlA, feedUrlB]));
      },
    );
  });
}

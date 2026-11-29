import 'dart:convert';
import 'dart:io';

import 'package:server/server.dart';
import 'package:server/src/repository/in_memory_article_repository.dart';
import 'package:server/src/repository/in_memory_subscription_repository.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void noopLogger(String message, bool isError) {}

Request get(String path) => Request('GET', Uri.parse('http://localhost$path'));

void main() {
  group('buildHandler static files', () {
    late Directory staticDir;
    late Handler handlerWithStatic;

    setUp(() {
      staticDir = Directory.systemTemp.createTempSync('mth127_static_');
      File(
        '${staticDir.path}/index.html',
      ).writeAsStringSync('<!DOCTYPE html><title>t</title>');
      File(
        '${staticDir.path}/main.client.dart.js',
      ).writeAsStringSync('console.log(1);');
      File('${staticDir.path}/main.css').writeAsStringSync('body{}');
      handlerWithStatic = buildHandler(
        subscriptionRepository: InMemorySubscriptionRepository(),
        articleRepository: InMemoryArticleRepository(),
        logger: noopLogger,
        staticDirectory: staticDir.path,
      );
    });

    tearDown(() {
      staticDir.deleteSync(recursive: true);
    });

    test('should return index.html when GET / is requested', () async {
      // Given: 静的ディレクトリを指定したハンドラ
      // When: GET / を処理する
      final response = await handlerWithStatic(get('/'));

      // Then: index.html の内容が 200 で返る
      expect(response.statusCode, equals(200));
      expect(
        await response.readAsString(),
        equals('<!DOCTYPE html><title>t</title>'),
      );
    });

    test(
      'should return main.client.dart.js when GET /main.client.dart.js is requested',
      () async {
        // Given: 静的ディレクトリを指定したハンドラ
        // When: GET /main.client.dart.js を処理する
        final response = await handlerWithStatic(get('/main.client.dart.js'));

        // Then: JS の内容が 200 で返る
        expect(response.statusCode, equals(200));
        expect(await response.readAsString(), equals('console.log(1);'));
      },
    );

    test(
      'should return main.css as text/css when GET /main.css is requested',
      () async {
        // Given: 静的ディレクトリを指定したハンドラ
        // When: GET /main.css を処理する
        final response = await handlerWithStatic(get('/main.css'));

        // Then: CSS の内容が text/css で 200 で返る
        expect(response.statusCode, equals(200));
        expect(await response.readAsString(), equals('body{}'));
        expect(response.headers['content-type'], startsWith('text/css'));
      },
    );

    test('should return 404 when the requested file does not exist', () async {
      // Given: 静的ディレクトリを指定したハンドラ
      // When: 存在しないファイルを要求する
      final response = await handlerWithStatic(get('/missing.js'));

      // Then: 404 が返る
      expect(response.statusCode, equals(404));
    });

    test(
      'should return the API response when a static file has the same name as /feeds',
      () async {
        // Given: /feeds と同名の静的ファイルがあるハンドラ
        File('${staticDir.path}/feeds').writeAsStringSync('static-feeds');

        // When: GET /feeds を処理する
        final response = await handlerWithStatic(get('/feeds'));

        // Then: 静的ファイルではなく API の JSON 配列が返る
        expect(response.statusCode, equals(200));
        final body = await response.readAsString();
        expect(body, isNot(equals('static-feeds')));
        expect(jsonDecode(body), equals([]));
      },
    );

    test(
      'should return the API response when a static file has the same name as /healthz',
      () async {
        // Given: /healthz と同名の静的ファイルがあるハンドラ
        File('${staticDir.path}/healthz').writeAsStringSync('static');

        // When: GET /healthz を処理する
        final response = await handlerWithStatic(get('/healthz'));

        // Then: 静的ファイルではなく API の ok が返る
        expect(response.statusCode, equals(200));
        expect(await response.readAsString(), equals('ok'));
      },
    );

    test(
      'should return the API JSON 404 when PATCH targets an unknown article',
      () async {
        // Given: 静的ディレクトリを指定したハンドラ（記事0件）
        // When: 存在しない記事を PATCH する
        final response = await handlerWithStatic(
          Request(
            'PATCH',
            Uri.parse('http://localhost/articles/unknown'),
            body: '{"isRead": true}',
          ),
        );

        // Then: 静的ハンドラの平文 404 ではなく、API の JSON 404 がそのまま返る
        expect(response.statusCode, equals(404));
        expect(
          response.headers['content-type'],
          startsWith('application/json'),
        );
        expect(
          jsonDecode(await response.readAsString()),
          equals({'error': 'article not found: unknown'}),
        );
      },
    );

    test('should return 404 when staticDirectory is not given', () async {
      // Given: staticDirectory を指定しないハンドラ
      final handler = buildHandler(
        subscriptionRepository: InMemorySubscriptionRepository(),
        articleRepository: InMemoryArticleRepository(),
        logger: noopLogger,
      );

      // When: GET / を処理する
      final response = await handler(get('/'));

      // Then: 404 が返る
      expect(response.statusCode, equals(404));
    });

    test('should throw ArgumentError when staticDirectory does not exist', () {
      // Given: 存在しないディレクトリのパス
      final missingPath = '${staticDir.path}/nope';

      // When / Then: ハンドラの構築に失敗する
      expect(
        () => buildHandler(
          subscriptionRepository: InMemorySubscriptionRepository(),
          articleRepository: InMemoryArticleRepository(),
          logger: noopLogger,
          staticDirectory: missingPath,
        ),
        throwsArgumentError,
      );
    });
  });
}

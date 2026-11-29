import 'dart:math';

import 'package:server/src/crawl_config.dart';
import 'package:test/test.dart';

import 'repository/fixtures.dart';

void main() {
  group('CrawlConfig.fromEnvironment', () {
    // T4
    test('should use defaults when nothing is set', () {
      // Given: 何も指定していない環境変数
      final environment = <String, String>{};

      // When: 設定を作る
      final config = CrawlConfig.fromEnvironment(environment);

      // Then: 既定の URL リスト・30分・timer モードになる
      expect(config.feedUrls, equals([feedUrlA]));
      expect(config.interval, equals(const Duration(minutes: 30)));
      expect(config.mode, equals(CrawlMode.timer));
    });

    // T5
    test('should treat empty values as unset when they are empty strings', () {
      // Given: 空文字の環境変数
      final environment = {
        'FEED_URLS': '',
        'CRAWL_INTERVAL_MINUTES': '',
        'CRAWL_MODE': '',
      };

      // When: 設定を作る
      final config = CrawlConfig.fromEnvironment(environment);

      // Then: 既定値になる
      expect(config.feedUrls, equals([feedUrlA]));
      expect(config.interval, equals(const Duration(minutes: 30)));
      expect(config.mode, equals(CrawlMode.timer));
    });

    // T6
    test('should trim, drop empty items, and deduplicate preserving order '
        'when FEED_URLS has multiple URLs', () {
      // Given: 空白・空要素・重複を含むカンマ区切りの FEED_URLS
      final environment = {
        'FEED_URLS': ' $feedUrlB , $feedUrlC , $feedUrlB , ',
      };

      // When: 設定を作る
      final config = CrawlConfig.fromEnvironment(environment);

      // Then: 空白トリム・空要素除去・重複除去され順序が保持される
      expect(config.feedUrls, equals([feedUrlB, feedUrlC]));
    });

    // T7
    test(
      'should ignore legacy FEED_URL and use default when only FEED_URL is set',
      () {
        // Given: 旧 FEED_URL のみを指定した環境変数
        final environment = {'FEED_URL': feedUrlB};

        // When: 設定を作る
        final config = CrawlConfig.fromEnvironment(environment);

        // Then: 無視されて既定値になる
        expect(config.feedUrls, equals([feedUrlA]));
      },
    );

    // T8
    test('should parse CRAWL_MODE=timer as CrawlMode.timer', () {
      // Given: CRAWL_MODE=timer の環境変数
      final environment = {'CRAWL_MODE': 'timer'};

      // When: 設定を作る
      final config = CrawlConfig.fromEnvironment(environment);

      // Then: CrawlMode.timer になる
      expect(config.mode, equals(CrawlMode.timer));
    });

    // T9
    test('should parse CRAWL_MODE=off as CrawlMode.off', () {
      // Given: CRAWL_MODE=off の環境変数
      final environment = {'CRAWL_MODE': 'off'};

      // When: 設定を作る
      final config = CrawlConfig.fromEnvironment(environment);

      // Then: CrawlMode.off になる
      expect(config.mode, equals(CrawlMode.off));
    });

    // T11
    test(
      'should throw ArgumentError when FEED_URLS contains non-http scheme',
      () {
        // Given: ftp スキームを含む FEED_URLS
        final environment = {
          'FEED_URLS': '$feedUrlA,ftp://example.com/feed.xml',
        };

        // When / Then: 拒否される
        expect(
          () => CrawlConfig.fromEnvironment(environment),
          throwsArgumentError,
        );
      },
    );

    // T12
    test(
      'should throw ArgumentError when FEED_URLS contains URL without host',
      () {
        // Given: ホストのない URL を含む FEED_URLS
        final environment = {'FEED_URLS': 'https:///feed.xml'};

        // When / Then: 拒否される
        expect(
          () => CrawlConfig.fromEnvironment(environment),
          throwsArgumentError,
        );
      },
    );

    // T13
    test(
      'should throw ArgumentError when FEED_URLS has no valid URLs after trimming',
      () {
        // Given: カンマと空白のみで有効 URL が 0 件の FEED_URLS
        final environment = {'FEED_URLS': ', , '};

        // When / Then: 拒否される
        expect(
          () => CrawlConfig.fromEnvironment(environment),
          throwsArgumentError,
        );
      },
    );

    // T14
    test(
      'should throw ArgumentError when FEED_URLS contains whitespace in URL',
      () {
        // Given: 要素内に空白文字を含む FEED_URLS
        final environment = {'FEED_URLS': 'https://example.com/feed 1.xml'};

        // When / Then: 拒否される
        expect(
          () => CrawlConfig.fromEnvironment(environment),
          throwsArgumentError,
        );
      },
    );

    // T19
    test(
      'should return an unmodifiable single-element list when FEED_URLS has one URL',
      () {
        // Given: 1件だけ指定した FEED_URLS
        final environment = {'FEED_URLS': feedUrlB};

        // When: 設定を作る
        final config = CrawlConfig.fromEnvironment(environment);

        // Then: 要素数1のリストになり、変更操作が UnsupportedError を投げる
        expect(config.feedUrls, equals([feedUrlB]));
        expect(() => config.feedUrls.add(feedUrlA), throwsUnsupportedError);
      },
    );

    // T15
    test(
      'should throw ArgumentError when CRAWL_MODE is neither timer nor off',
      () {
        // Given: 不正な CRAWL_MODE
        final environment = {'CRAWL_MODE': 'manual'};

        // When / Then: 拒否される
        expect(
          () => CrawlConfig.fromEnvironment(environment),
          throwsArgumentError,
        );
      },
    );

    // T10
    test('should use the given minutes when CRAWL_INTERVAL_MINUTES is set', () {
      // Given: 間隔を5分と指定した環境変数
      final environment = {'CRAWL_INTERVAL_MINUTES': '5'};

      // When: 設定を作る
      final config = CrawlConfig.fromEnvironment(environment);

      // Then: 5分になる
      expect(config.interval, equals(const Duration(minutes: 5)));
    });

    // T16
    test('should throw ArgumentError when CRAWL_INTERVAL_MINUTES is not an '
        'integer', () {
      // Given: 整数でない間隔
      final environment = {'CRAWL_INTERVAL_MINUTES': 'abc'};

      // When / Then: 拒否される
      expect(
        () => CrawlConfig.fromEnvironment(environment),
        throwsArgumentError,
      );
    });

    // T17
    test('should throw ArgumentError when CRAWL_INTERVAL_MINUTES is 0', () {
      // Given: 0分の間隔
      final environment = {'CRAWL_INTERVAL_MINUTES': '0'};

      // When / Then: 拒否される
      expect(
        () => CrawlConfig.fromEnvironment(environment),
        throwsArgumentError,
      );
    });

    // T18
    test('should accept 1 minute when CRAWL_INTERVAL_MINUTES is 1', () {
      // Given: 1分の間隔
      final environment = {'CRAWL_INTERVAL_MINUTES': '1'};

      // When: 設定を作る
      final config = CrawlConfig.fromEnvironment(environment);

      // Then: 1分になる
      expect(config.interval, equals(const Duration(minutes: 1)));
    });
  });

  group('P1: CrawlConfig invariants', () {
    final random = Random(42);
    const hosts = ['tminasen.dev', 'example.com', 'example.org', 'feeds.local'];

    for (var i = 0; i < 100; i++) {
      final count = 1 + random.nextInt(5);
      final rawUrls = [
        for (var j = 0; j < count; j++)
          '${random.nextBool() ? 'http' : 'https'}://'
              '${hosts[random.nextInt(hosts.length)]}'
              '/feed-${random.nextInt(3)}.xml',
      ];
      final feedUrlsEnv = [
        for (final url in rawUrls)
          '${' ' * random.nextInt(3)}$url${' ' * random.nextInt(3)}',
      ].join(',');

      final expectedOrder = <String>[];
      for (final url in rawUrls) {
        if (!expectedOrder.contains(url)) {
          expectedOrder.add(url);
        }
      }

      test('should satisfy invariants for generated case $i', () {
        // Given: 有効入力ドメインから生成した FEED_URLS
        final environment = {'FEED_URLS': feedUrlsEnv};

        // When: 設定を作る
        final config = CrawlConfig.fromEnvironment(environment);

        // Then: 非空・前後空白なし・http(s)開始・重複なし・初出順保持を満たす
        expect(config.feedUrls, isNotEmpty);
        expect(
          config.feedUrls.every(
            (u) =>
                u == u.trim() &&
                (u.startsWith('http://') || u.startsWith('https://')),
          ),
          isTrue,
        );
        expect(config.feedUrls.toSet(), hasLength(config.feedUrls.length));
        expect(config.feedUrls, equals(expectedOrder));
      });
    }
  });
}

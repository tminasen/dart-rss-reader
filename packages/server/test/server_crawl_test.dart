import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:server/server.dart';
import 'package:server/src/crawl_config.dart';
import 'package:server/src/json_logger.dart';
import 'package:server/src/repository/in_memory_article_repository.dart';
import 'package:server/src/repository/in_memory_subscription_repository.dart';
import 'package:server/src/server_crawl.dart';
import 'package:test/test.dart';

import 'repository/fixtures.dart';

final _now = DateTime.utc(2026, 11, 23, 9);

final class _FakeTimer implements Timer {
  _FakeTimer(this.duration, this.callback);

  final Duration duration;
  final void Function(Timer) callback;
  bool _active = true;

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}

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

void main() {
  late InMemorySubscriptionRepository subscriptions;
  late InMemoryArticleRepository articles;
  late List<String> requested;
  late List<_FakeTimer> timers;
  late StringBuffer sink;

  setUp(() {
    subscriptions = InMemorySubscriptionRepository();
    articles = InMemoryArticleRepository();
    requested = [];
    timers = [];
    sink = StringBuffer();
  });

  group('startCrawlIfEnabled', () {
    // T35
    test(
      'should not register subscriptions, crawl, or start timer when mode is off',
      () async {
        // Given: CRAWL_MODE=off の設定と空リポジトリ・記録用 FakeTimer / MockClient
        const config = CrawlConfig(
          feedUrls: [feedUrlA, feedUrlB],
          interval: Duration(minutes: 30),
          mode: CrawlMode.off,
        );
        final client = FeedClient(
          MockClient((request) async {
            requested.add(request.url.toString());
            return _rssOk(['post-1']);
          }),
        );

        // When: startCrawlIfEnabled を呼ぶ
        final scheduler = await startCrawlIfEnabled(
          crawlConfig: config,
          subscriptions: subscriptions,
          articles: articles,
          client: client,
          logger: JsonLogger(sink),
          createTimer: (duration, callback) {
            final timer = _FakeTimer(duration, callback);
            timers.add(timer);
            return timer;
          },
          now: () => _now,
        );

        // Then: null を返し、購読・HTTP要求・タイマー生成のいずれも発生しない
        expect(scheduler, isNull);
        expect(await subscriptions.findAll(), isEmpty);
        expect(requested, isEmpty);
        expect(timers, isEmpty);
      },
    );

    // T36
    test(
      'should register feedUrls, crawl immediately, and start timer when mode is timer',
      () async {
        // Given: CRAWL_MODE=timer（間隔10分）と空リポジトリ・両方 rssOk の MockClient
        const config = CrawlConfig(
          feedUrls: [feedUrlA, feedUrlB],
          interval: Duration(minutes: 10),
          mode: CrawlMode.timer,
        );
        final client = FeedClient(
          MockClient((request) async {
            final url = request.url.toString();
            requested.add(url);
            return _rssOk(['post-1']);
          }),
        );

        // When: startCrawlIfEnabled を呼び、stop で進行中巡回を待つ
        final scheduler = await startCrawlIfEnabled(
          crawlConfig: config,
          subscriptions: subscriptions,
          articles: articles,
          client: client,
          logger: JsonLogger(sink),
          createTimer: (duration, callback) {
            final timer = _FakeTimer(duration, callback);
            timers.add(timer);
            return timer;
          },
          now: () => _now,
        );
        await scheduler?.stop();

        // Then: スケジューラを返し、全購読が登録され、即時巡回と10分タイマーが起動される
        expect(scheduler, isNotNull);
        expect([
          for (final s in await subscriptions.findAll()) s.feedUrl,
        ], equals([feedUrlA, feedUrlB]));
        expect(requested, equals([feedUrlA, feedUrlB]));
        expect(timers, hasLength(1));
        expect(timers.single.duration, equals(const Duration(minutes: 10)));
      },
    );

    // T37
    test(
      'should log error JSON via JsonLogger when feed fetch fails in timer mode',
      () async {
        // Given: CRAWL_MODE=timer で feedUrlA が HTTP 500 を返す
        const config = CrawlConfig(
          feedUrls: [feedUrlA],
          interval: Duration(minutes: 30),
          mode: CrawlMode.timer,
        );
        final client = FeedClient(
          MockClient((_) async => http.Response('', 500)),
        );

        // When: startCrawlIfEnabled を呼び、stop で進行中巡回を待つ
        final scheduler = await startCrawlIfEnabled(
          crawlConfig: config,
          subscriptions: subscriptions,
          articles: articles,
          client: client,
          logger: JsonLogger(sink),
          createTimer: (duration, callback) {
            final timer = _FakeTimer(duration, callback);
            timers.add(timer);
            return timer;
          },
          now: () => _now,
        );
        await scheduler?.stop();

        // Then: severity='ERROR' かつ feedUrlA を含む 1行 JSON が1件出力される
        final output = sink.toString();
        expect(output, endsWith('\n'));
        final lines = output.substring(0, output.length - 1).split('\n');
        expect(lines, hasLength(1));
        final decoded = jsonDecode(lines.single) as Map<String, dynamic>;
        expect(decoded['severity'], equals('ERROR'));
        expect(decoded['message'], contains(feedUrlA));
      },
    );
  });
}

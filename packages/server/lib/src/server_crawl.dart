import 'dart:async';

import 'crawl_config.dart';
import 'crawl_scheduler.dart';
import 'default_subscription_repository.dart';
import 'feed_client.dart';
import 'feed_crawler.dart';
import 'json_logger.dart';
import 'repository/article_repository.dart';
import 'repository/subscription_repository.dart';

/// [crawlConfig.mode] に応じて購読登録と定期巡回を開始する。
/// `CrawlMode.off` のときは何もせず `null` を返す。
Future<CrawlScheduler?> startCrawlIfEnabled({
  required CrawlConfig crawlConfig,
  required SubscriptionRepository subscriptions,
  required ArticleRepository articles,
  required FeedClient client,
  required JsonLogger logger,
  Timer Function(Duration, void Function(Timer)) createTimer = Timer.periodic,
  DateTime Function() now = DateTime.now,
}) async {
  if (crawlConfig.mode == CrawlMode.off) return null;
  await registerSubscriptions(subscriptions, crawlConfig.feedUrls);
  final crawler = FeedCrawler(
    subscriptions: subscriptions,
    articles: articles,
    client: client,
    feedUrls: crawlConfig.feedUrls,
    now: now,
    onError: (feedUrl, error, _) =>
        logger.error('crawl failed: $feedUrl: $error'),
  );
  return CrawlScheduler(
    task: crawler.crawl,
    interval: crawlConfig.interval,
    createTimer: createTimer,
    onError: (error, _) => logger.error('crawl failed: $error'),
  )..start();
}

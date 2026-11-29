import 'package:http/http.dart' as http;

import 'crawl_config.dart';
import 'default_subscription_repository.dart';
import 'feed_client.dart';
import 'feed_crawler.dart';
import 'json_logger.dart';
import 'repositories.dart';
import 'repository_config.dart';

/// 登録済みフィードを 1 回巡回して終了する CLI の本体。終了コードを返す。
Future<int> runCrawlCommand({
  required Map<String, String> environment,
  required http.Client Function() createHttpClient,
  required JsonLogger logger,
  DateTime Function() now = DateTime.now,
}) async {
  Repositories? repositories;
  http.Client? httpClient;
  try {
    final crawlConfig = CrawlConfig.fromEnvironment(environment);
    final repositoryConfig = RepositoryConfig.fromEnvironment(environment);
    repositories = await openRepositories(repositoryConfig);
    await registerSubscriptions(
      repositories.subscriptions,
      crawlConfig.feedUrls,
    );
    httpClient = createHttpClient();
    final crawler = FeedCrawler(
      subscriptions: repositories.subscriptions,
      articles: repositories.articles,
      client: FeedClient(httpClient),
      feedUrls: crawlConfig.feedUrls,
      now: now,
      onError: (feedUrl, error, _) =>
          logger.error('crawl failed: $feedUrl: $error'),
    );
    final result = await crawler.crawl();
    return result.allFailed ? 1 : 0;
  } on Object catch (error) {
    logger.error('crawl failed: $error');
    return 1;
  } finally {
    httpClient?.close();
    await repositories?.close();
  }
}

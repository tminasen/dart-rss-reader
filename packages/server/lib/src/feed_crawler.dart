import 'feed_client.dart';
import 'repository/article_repository.dart';
import 'repository/subscription.dart';
import 'repository/subscription_repository.dart';

/// 1 回の巡回結果。
final class CrawlResult {
  const CrawlResult({required this.succeeded, required this.failed});

  final int succeeded;
  final int failed;

  /// 1 件以上失敗し、成功が 0 件のとき `true`。
  bool get allFailed => failed > 0 && succeeded == 0;
}

/// 登録済みのフィードを取得して記事を保存する。
final class FeedCrawler {
  FeedCrawler({
    required SubscriptionRepository subscriptions,
    required ArticleRepository articles,
    required FeedClient client,
    required List<String> feedUrls,
    DateTime Function() now = DateTime.now,
    void Function(String feedUrl, Object error, StackTrace stackTrace)? onError,
  }) : _subscriptions = subscriptions,
       _articles = articles,
       _client = client,
       _feedUrls = feedUrls,
       _now = now,
       _onError = onError;

  final SubscriptionRepository _subscriptions;
  final ArticleRepository _articles;
  final FeedClient _client;
  final List<String> _feedUrls;
  final DateTime Function() _now;
  final void Function(String feedUrl, Object error, StackTrace stackTrace)?
  _onError;

  /// 設定のURLのうち購読済みのフィードを1回ずつ取得して保存する。
  /// 1フィードの失敗は `onError` に渡し、残りのフィードの巡回を続ける。
  Future<CrawlResult> crawl() async {
    final subscriptions = await _subscriptions.findAll();
    var succeeded = 0;
    var failed = 0;
    for (final subscription in subscriptions) {
      if (!_feedUrls.contains(subscription.feedUrl)) continue;
      try {
        await _crawlOne(subscription);
        succeeded++;
      } on Object catch (error, stackTrace) {
        failed++;
        _onError?.call(subscription.feedUrl, error, stackTrace);
      }
    }
    return CrawlResult(succeeded: succeeded, failed: failed);
  }

  Future<void> _crawlOne(Subscription subscription) async {
    final result = await _client.fetch(Uri.parse(subscription.feedUrl));
    if (result is! FeedUpdated) return;
    await _articles.addAll(subscription.id, result.articles);
    await _subscriptions.updateFetched(
      subscription.id,
      feed: result.feed,
      fetchedAt: _now(),
    );
  }
}

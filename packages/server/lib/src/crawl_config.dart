const defaultFeedUrl = 'https://tminasen.dev/rss/feed.xml';
const defaultFeedUrls = [defaultFeedUrl];
const defaultCrawlInterval = Duration(minutes: 30);
const defaultCrawlMode = CrawlMode.timer;

final _whitespacePattern = RegExp(r'\s');

/// サーバー起動時の巡回モード。
enum CrawlMode { timer, off }

/// どのフィードを、どの間隔・モードで巡回するか。
final class CrawlConfig {
  const CrawlConfig({
    required this.feedUrls,
    required this.interval,
    this.mode = defaultCrawlMode,
  });

  /// 環境変数 `FEED_URLS`（カンマ区切りの http/https URL、未指定なら [defaultFeedUrls]）、
  /// `CRAWL_INTERVAL_MINUTES`（正の整数・分。未指定なら [defaultCrawlInterval]）、
  /// `CRAWL_MODE`（`timer` / `off`、未指定なら [defaultCrawlMode]）から作る。
  /// 空文字は未指定として扱う。不正値があれば [ArgumentError] を投げる。
  factory CrawlConfig.fromEnvironment(Map<String, String> environment) {
    final feedUrlsRaw = _nonEmpty(environment['FEED_URLS']);
    final minutes = _nonEmpty(environment['CRAWL_INTERVAL_MINUTES']);
    final modeRaw = _nonEmpty(environment['CRAWL_MODE']);
    return CrawlConfig(
      feedUrls: feedUrlsRaw == null
          ? defaultFeedUrls
          : _parseFeedUrls(feedUrlsRaw),
      interval: minutes == null
          ? defaultCrawlInterval
          : Duration(minutes: _parsePositiveInt(minutes)),
      mode: switch (modeRaw) {
        null || 'timer' => CrawlMode.timer,
        'off' => CrawlMode.off,
        _ => throw ArgumentError.value(
          modeRaw,
          'CRAWL_MODE',
          'must be "timer" or "off"',
        ),
      },
    );
  }

  final List<String> feedUrls;
  final Duration interval;
  final CrawlMode mode;
}

List<String> _parseFeedUrls(String raw) {
  final seen = <String>{};
  final urls = <String>[];
  for (final part in raw.split(',')) {
    final trimmed = part.trim();
    if (trimmed.isEmpty) continue;
    final uri = Uri.tryParse(trimmed);
    if (_whitespacePattern.hasMatch(trimmed) ||
        uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw ArgumentError.value(
        trimmed,
        'FEED_URLS',
        'must contain http(s) URLs with a host and no whitespace',
      );
    }
    if (seen.add(trimmed)) {
      urls.add(trimmed);
    }
  }
  if (urls.isEmpty) {
    throw ArgumentError.value(
      raw,
      'FEED_URLS',
      'must contain at least one valid URL',
    );
  }
  return List.unmodifiable(urls);
}

int _parsePositiveInt(String value) {
  final n = int.tryParse(value);
  if (n == null || n < 1) {
    throw ArgumentError.value(
      value,
      'CRAWL_INTERVAL_MINUTES',
      'must be a positive integer',
    );
  }
  return n;
}

String? _nonEmpty(String? s) => (s == null || s.isEmpty) ? null : s;

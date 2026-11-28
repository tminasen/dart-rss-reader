import 'dart:async';

import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:shared/shared.dart';

import '../article_view_helpers.dart';
import '../theme.dart';
import 'article_card.dart';
import 'filter_tabs.dart';

/// タブ復帰による再取得を抑える、直前の取得開始からの経過時間。
const _visibleRefetchInterval = Duration(seconds: 60);

/// 記事一覧の状態（読み込み・絞り込み・既読切替・エラー復帰）を管理して描画する。
class ArticleListSection extends StatefulComponent {
  const ArticleListSection({
    required this.loadArticles,
    required this.updateArticleRead,
    this.refreshRequests,
    this.becameVisible,
    this.now = DateTime.now,
    super.key,
  });

  final Future<List<ArticleItem>> Function() loadArticles;
  final Future<ArticleItem> Function(String id, {required bool isRead})
  updateArticleRead;

  /// 更新の要求のストリーム。要求のたびに記事一覧を取得し直す。
  final Stream<void>? refreshRequests;

  /// タブが表示に戻ったことの通知。直前の取得から一定時間が過ぎていれば取得し直す。
  final Stream<void>? becameVisible;

  /// 現在時刻。直前の取得からの経過時間の判定に使う。
  final DateTime Function() now;

  @override
  State<ArticleListSection> createState() => _ArticleListSectionState();
}

class _ArticleListSectionState extends State<ArticleListSection> {
  List<ArticleItem>? _articles;
  ArticleFilter _selectedFilter = ArticleFilter.all;
  final Set<String> _updatingIds = {};
  final Map<String, ArticleItem> _overridesDuringLoad = {};
  bool _isLoading = true;
  String? _errorMessage;
  DateTime? _lastFetchStartedAt;
  StreamSubscription<void>? _refreshSubscription;
  StreamSubscription<void>? _visibleSubscription;

  @override
  void initState() {
    super.initState();
    _refreshSubscription = component.refreshRequests?.listen((_) => _retry());
    _visibleSubscription = component.becameVisible?.listen(
      (_) => _onBecameVisible(),
    );
    _load();
  }

  @override
  void dispose() {
    _refreshSubscription?.cancel();
    _visibleSubscription?.cancel();
    super.dispose();
  }

  void _onBecameVisible() {
    final lastFetchStartedAt = _lastFetchStartedAt;
    if (lastFetchStartedAt != null &&
        component.now().difference(lastFetchStartedAt) <=
            _visibleRefetchInterval) {
      return;
    }
    _retry();
  }

  void _retry() {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    _load();
  }

  Future<void> _load() async {
    _lastFetchStartedAt = component.now();
    _overridesDuringLoad.clear();
    try {
      final fetched = await component.loadArticles();
      if (!mounted) return;
      setState(() {
        _articles = [
          for (final item in fetched) _overridesDuringLoad[item.id] ?? item,
        ];
        _overridesDuringLoad.clear();
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _overridesDuringLoad.clear();
        _isLoading = false;
        _errorMessage = _articles == null
            ? '記事を取得できませんでした。'
            : 'フィードを取得できませんでした。前回取得した記事を表示しています。';
      });
    }
  }

  Future<void> _toggleRead(ArticleItem item) async {
    if (_updatingIds.contains(item.id)) return;
    setState(() {
      _updatingIds.add(item.id);
    });
    try {
      final updated = await component.updateArticleRead(
        item.id,
        isRead: !item.isRead,
      );
      if (!mounted) return;
      setState(() {
        _updatingIds.remove(item.id);
        if (_isLoading) {
          _overridesDuringLoad[updated.id] = updated;
        }
        final articles = _articles;
        if (articles != null) {
          _articles = [
            for (final current in articles)
              if (current.id == updated.id) updated else current,
          ];
        }
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _updatingIds.remove(item.id);
        _errorMessage = '既読状態の更新に失敗しました。';
      });
    }
  }

  @override
  Component build(BuildContext context) {
    final articles = _articles;
    final errorMessage = _errorMessage;

    if (articles == null) {
      return section(
        styles: const Styles(
          display: Display.flex,
          flexDirection: FlexDirection.column,
          gap: Gap.all(Unit.pixels(12)),
        ),
        [
          if (errorMessage != null && !_isLoading)
            _ErrorBanner(message: errorMessage, onRetry: _retry)
          else
            for (var i = 0; i < 4; i++) const _SkeletonRow(),
        ],
      );
    }

    final filtered = filterArticles(articles, _selectedFilter);
    final unreadCount = countUnread(articles);

    return section(
      styles: const Styles(
        display: Display.flex,
        flexDirection: FlexDirection.column,
        gap: Gap.all(Unit.pixels(12)),
      ),
      [
        if (errorMessage != null)
          _ErrorBanner(message: errorMessage, onRetry: _retry),
        FilterTabs(
          selected: _selectedFilter,
          allCount: articles.length,
          unreadCount: unreadCount,
          onSelect: (filter) {
            setState(() {
              _selectedFilter = filter;
            });
          },
        ),
        if (articles.isEmpty)
          const _EmptyState(
            heading: '記事がありません',
            body: 'フィードの巡回が完了すると、ここに記事が表示されます。',
          )
        else if (filtered.isEmpty)
          const _EmptyState(heading: '未読の記事はありません')
        else
          div(
            styles: const Styles(
              display: Display.flex,
              flexDirection: FlexDirection.column,
              gap: Gap.all(Unit.pixels(12)),
            ),
            [
              for (final item in filtered)
                ArticleCard(
                  key: ValueKey<String>(item.id),
                  item: item,
                  isUpdating: _updatingIds.contains(item.id),
                  onToggleRead: () => _toggleRead(item),
                ),
            ],
          ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessComponent {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Component build(BuildContext context) {
    return div(
      styles: const Styles(
        backgroundColor: bgRed,
        border: Border.all(color: borderBlack, width: Unit.pixels(1)),
        radius: BorderRadius.circular(Unit.pixels(8)),
        padding: Padding.symmetric(
          vertical: Unit.pixels(12),
          horizontal: Unit.pixels(16),
        ),
        display: Display.flex,
        alignItems: AlignItems.center,
        justifyContent: JustifyContent.spaceBetween,
        gap: Gap.all(Unit.pixels(16)),
      ),
      [
        p(
          styles: const Styles(
            margin: Margin.zero,
            fontSize: Unit.pixels(14),
            fontWeight: FontWeight.w500,
            color: textWhite,
            lineHeight: lineHeightBase,
          ),
          [Component.text(message)],
        ),
        button(
          type: ButtonType.button,
          onClick: onRetry,
          styles: const Styles(
            backgroundColor: bgWhite,
            border: Border.all(color: borderBlack, width: Unit.pixels(1)),
            radius: BorderRadius.circular(Unit.pixels(6)),
            padding: Padding.symmetric(
              vertical: Unit.pixels(8),
              horizontal: Unit.pixels(14),
            ),
            fontSize: Unit.pixels(13),
            fontWeight: FontWeight.w500,
            color: textBlack,
            lineHeight: lineHeightBase,
            whiteSpace: WhiteSpace.noWrap,
            flex: Flex.shrink(0),
            cursor: Cursor.pointer,
            fontFamily: notoSansJp,
          ),
          [Component.text('再試行')],
        ),
      ],
    );
  }
}

class _SkeletonRow extends StatelessComponent {
  const _SkeletonRow();

  @override
  Component build(BuildContext context) {
    return div(
      attributes: const {'data-testid': 'article-skeleton-row'},
      styles: const Styles(
        backgroundColor: bgWhite,
        border: Border.all(color: borderBlack, width: Unit.pixels(1)),
        radius: BorderRadius.circular(Unit.pixels(8)),
        padding: Padding.all(Unit.pixels(16)),
        display: Display.flex,
        alignItems: AlignItems.center,
        gap: Gap.all(Unit.pixels(16)),
      ),
      [
        div(
          styles: const Styles(
            width: Unit.pixels(120),
            height: Unit.pixels(68),
            backgroundColor: bgGray,
            radius: BorderRadius.circular(Unit.pixels(4)),
            flex: Flex.shrink(0),
          ),
          [],
        ),
        div(
          styles: const Styles(
            flex: Flex(grow: 1, shrink: 1, basis: Unit.zero),
            minWidth: Unit.zero,
            display: Display.flex,
            flexDirection: FlexDirection.column,
            gap: Gap.all(Unit.pixels(10)),
          ),
          [
            div(
              styles: const Styles(
                height: Unit.pixels(16),
                maxWidth: Unit.pixels(520),
                width: Unit.percent(100),
                backgroundColor: bgGray,
                radius: BorderRadius.circular(Unit.pixels(4)),
              ),
              [],
            ),
            div(
              styles: const Styles(
                height: Unit.pixels(12),
                width: Unit.pixels(160),
                backgroundColor: bgGray,
                radius: BorderRadius.circular(Unit.pixels(4)),
              ),
              [],
            ),
          ],
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessComponent {
  const _EmptyState({required this.heading, this.body});

  final String heading;
  final String? body;

  @override
  Component build(BuildContext context) {
    return div(
      styles: const Styles(
        backgroundColor: bgWhite,
        border: Border.all(color: borderBlack, width: Unit.pixels(1)),
        radius: BorderRadius.circular(Unit.pixels(8)),
        padding: Padding.symmetric(
          vertical: Unit.pixels(64),
          horizontal: Unit.pixels(32),
        ),
        display: Display.flex,
        flexDirection: FlexDirection.column,
        alignItems: AlignItems.center,
        gap: Gap.all(Unit.pixels(8)),
        lineHeight: lineHeightBase,
      ),
      [
        p(
          styles: const Styles(
            margin: Margin.zero,
            fontSize: Unit.pixels(18),
            fontWeight: FontWeight.bold,
            color: textBlack,
          ),
          [Component.text(heading)],
        ),
        if (body != null)
          p(
            styles: const Styles(
              margin: Margin.zero,
              fontSize: Unit.pixels(13),
              fontWeight: FontWeight.normal,
              color: textSubGray,
            ),
            [Component.text(body!)],
          ),
      ],
    );
  }
}

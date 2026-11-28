import 'dart:async';

import 'package:jaspr_test/jaspr_test.dart';
import 'package:shared/shared.dart';
import 'package:web_app/app.dart';

final feedSummaryA = FeedSummary(
  title: 'tminasen.dev',
  url: 'https://tminasen.dev/rss/feed.xml',
  lastFetchedAt: DateTime.utc(2026, 4, 14, 9),
  articleCount: 1,
);

final rssArticleA = RssArticle(
  title: 'Angularを使ってボードゲームの得点計算ツールを作った話',
  link: 'https://tminasen.dev/blog/1',
  pubDate: DateTime(2026, 4, 14),
  enclosure: const RssEnclosure(
    url: 'https://tminasen.dev/images/1.png',
    length: 0,
    type: 'image/png',
  ),
);

final unreadItemA = ArticleItem(
  id: 'a-1',
  feedId: 'f-1',
  isRead: false,
  article: rssArticleA,
);

final readItemB = ArticleItem(
  id: 'a-2',
  feedId: 'f-1',
  isRead: true,
  article: RssArticle(
    title: 'styled-componentsからTailwindCSSに移行する際に困ったこと',
    link: 'https://tminasen.dev/blog/2',
    pubDate: DateTime(2025, 4, 14),
    enclosure: null,
  ),
);

Future<List<FeedSummary>> loadFeeds() async => [feedSummaryA];
Future<List<ArticleItem>> loadArticles() async => [unreadItemA];
Future<ArticleItem> dummyUpdate(String id, {required bool isRead}) async {
  return unreadItemA;
}

void main() {
  group('App', () {
    // T53
    testComponents(
      'should render Header, FeedInfoSection, and ArticleListSection with loaded data',
      (tester) async {
        // Given: フィード1件と記事1件を返す各フェイク関数
        Future<List<FeedSummary>> loadFeeds() async => [feedSummaryA];
        Future<List<ArticleItem>> loadArticles() async => [unreadItemA];
        Future<ArticleItem> dummyUpdate(
          String id, {
          required bool isRead,
        }) async {
          return unreadItemA;
        }

        // When: App を描画し、非同期読み込みの完了を待つ
        tester.pumpComponent(
          App(
            loadFeeds: loadFeeds,
            loadArticles: loadArticles,
            updateArticleRead: dummyUpdate,
          ),
        );
        await tester.pump();

        // Then: アプリ名、フィードタイトル、フィルタ件数、記事タイトルがすべて描画される
        expect(find.text('Dart RSS Reader'), findsOneComponent);
        expect(find.text('tminasen.dev'), findsOneComponent);
        expect(find.text('すべて 1'), findsOneComponent);
        expect(find.text('Angularを使ってボードゲームの得点計算ツールを作った話'), findsOneComponent);
      },
    );

    testComponents(
      'should refetch the article list when the refresh button in Header is clicked',
      (tester) async {
        // Given: 取得回数を数える loadArticles で App を描画し、初回の取得を終える
        var calls = 0;
        Future<List<ArticleItem>> countingLoadArticles() async {
          calls++;
          return calls == 1 ? [unreadItemA] : [unreadItemA, readItemB];
        }

        tester.pumpComponent(
          App(
            loadFeeds: loadFeeds,
            loadArticles: countingLoadArticles,
            updateArticleRead: dummyUpdate,
          ),
        );
        await tester.pump();

        // When: 「更新」ボタンを押す
        await tester.click(
          find.ancestor(of: find.text('更新'), matching: find.tag('button')),
        );
        await tester.pump();

        // Then: 記事一覧が取り直され、件数が更新される
        expect(calls, equals(2));
        expect(find.text('すべて 2'), findsOneComponent);
      },
    );
  });
}

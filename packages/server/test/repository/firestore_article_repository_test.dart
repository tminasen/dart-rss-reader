import 'dart:convert';
import 'dart:math';

import 'package:server/src/repository/article_repository.dart';
import 'package:server/src/repository/firestore_article_repository.dart';
import 'package:server/src/repository/in_memory_article_repository.dart';
import 'package:server/src/repository/repository_exception.dart';
import 'package:server/src/repository/stored_article.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'article_repository_contract.dart';
import 'firestore_fixtures.dart';
import 'fixtures.dart';

const _sentinel = -9223372036854775808;

void main() {
  group('FirestoreArticleRepository', () {
    articleRepositoryContract(
      () async => FirestoreArticleRepository(firestoreForTest()),
    );

    test(
      'should use sha256 of feedId and unique key as id when saved',
      () async {
        // Given: 空のリポジトリ
        final repo = FirestoreArticleRepository(firestoreForTest());

        // When: 記事を保存する
        final stored = await repo.addAll('feed-a', [rss(1)]);

        // Then: ID は [feedId, 一意キー] を JSON にした文字列の sha256
        expect(stored, hasLength(1));
        expect(
          stored.single.id,
          equals(sha256Hex(jsonEncode(['feed-a', 'post-1']))),
        );
      },
    );

    test(
      'should store sentinel as baseDate when article has no date',
      () async {
        // Given: 日時なしの記事
        final firestore = firestoreForTest();
        final repo = FirestoreArticleRepository(firestore);
        const noDate = RssArticle(guid: 'nodate-1', title: '日付なし1');

        // When: 保存して、生のドキュメントを読む
        final stored = await repo.addAll('feed-a', [noDate]);
        final raw = await firestore
            .collection('articles')
            .doc(stored.single.id)
            .get();

        // Then: baseDate は int64 の最小値
        expect(raw.data()?['baseDate'], equals(_sentinel));
      },
    );

    test('should treat id as not found when id is not 64 hex digits', () async {
      // Given: 空のリポジトリ
      final repo = FirestoreArticleRepository(firestoreForTest());

      // When / Then: ドキュメントパスとして不正な ID は見つからない扱い
      expect(await repo.findById('a/b'), isNull);
      await expectLater(
        repo.setRead('a/b', isRead: true),
        throwsA(
          isA<ArticleNotFoundException>().having((e) => e.id, 'id', 'a/b'),
        ),
      );
    });

    test('should treat id as not found when a well-formed id '
        'does not exist', () async {
      // Given: 空のリポジトリ
      final repo = FirestoreArticleRepository(firestoreForTest());
      final id = sha256Hex('not registered');

      // When / Then: 形式は正しいが存在しない ID は見つからない扱い
      expect(await repo.findById(id), isNull);
      await expectLater(
        repo.setRead(id, isRead: true),
        throwsA(isA<ArticleNotFoundException>().having((e) => e.id, 'id', id)),
      );
    });

    // 同じ操作列を当てると、find と count の結果がインメモリ実装と一致する
    for (var seed = 0; seed < 5; seed++) {
      test(
        'should return same results as in-memory when seed is $seed',
        () async {
          // Given: シード固定の操作列と、2つの実装
          final operations = _randomOperations(Random(seed));
          final inMemory = InMemoryArticleRepository();
          final firestore = FirestoreArticleRepository(firestoreForTest());

          // When: 同じ操作列を両方に当てる
          for (final repo in [inMemory, firestore]) {
            await _apply(repo, operations);
          }

          // Then: 全件・limit 付きの結果が ID を除いて一致し、フィードごとの件数も一致する
          expect(_view(await firestore.find()), _view(await inMemory.find()));
          expect(
            _view(await firestore.find(limit: 2)),
            _view(await inMemory.find(limit: 2)),
          );
          for (final feedId in ['feed-a', 'feed-b']) {
            expect(
              await firestore.count(feedId),
              await inMemory.count(feedId),
              reason: feedId,
            );
          }
        },
      );
    }
  }, skip: firestoreSkip);
}

/// addAll の呼び出しと、その戻り値から添字で選んだ記事への setRead。
typedef _Operation = ({
  String feedId,
  List<Article> articles,
  List<({int index, bool isRead})> reads,
});

List<Article> _candidates() => [
  for (var n = 1; n <= 10; n++) rss(n),
  for (var n = 1; n <= 3; n++)
    RssArticle(link: 'https://tminasen.dev/posts/$n'),
  RssArticle(guid: '', link: ''),
  atomArticle,
  for (var n = 1; n <= 2; n++) RssArticle(guid: 'nodate-$n'),
];

List<_Operation> _randomOperations(Random random) {
  final candidates = _candidates();
  final operationCount = 1 + random.nextInt(5);
  return [
    for (var i = 0; i < operationCount; i++)
      (
        feedId: random.nextBool() ? 'feed-a' : 'feed-b',
        articles: [
          for (final _ in List.filled(random.nextInt(6), null))
            candidates[random.nextInt(candidates.length)],
        ],
        reads: [
          for (final _ in List.filled(random.nextInt(4), null))
            (index: random.nextInt(6), isRead: random.nextBool()),
        ],
      ),
  ];
}

Future<void> _apply(ArticleRepository repo, List<_Operation> operations) async {
  for (final op in operations) {
    final added = await repo.addAll(op.feedId, op.articles);
    if (added.isEmpty) continue;
    for (final read in op.reads) {
      await repo.setRead(
        added[read.index % added.length].id,
        isRead: read.isRead,
      );
    }
  }
}

List<(String, Article, bool)> _view(List<StoredArticle> articles) => [
  for (final a in articles) (a.feedId, a.article, a.isRead),
];

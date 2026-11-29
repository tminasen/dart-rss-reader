import 'package:server/src/repository/firestore_subscription_repository.dart';
import 'package:server/src/repository/repository_exception.dart';
import 'package:test/test.dart';

import 'firestore_fixtures.dart';
import 'fixtures.dart';
import 'subscription_repository_contract.dart';

void main() {
  group('FirestoreSubscriptionRepository', () {
    subscriptionRepositoryContract(
      () async => FirestoreSubscriptionRepository(firestoreForTest()),
    );

    test('should use sha256 of feedUrl as id when url is added', () async {
      // Given: 空のリポジトリ
      final repo = FirestoreSubscriptionRepository(firestoreForTest());

      // When: URL を登録する
      final s = await repo.add(feedUrlA);

      // Then: ID は feedUrl の sha256（16進小文字64文字）
      expect(s.id, equals(sha256Hex(feedUrlA)));
      expect(s.id, matches(RegExp(r'^[0-9a-f]{64}$')));
    });

    test('should treat id as not found when id is not 64 hex digits', () async {
      // Given: 空のリポジトリ
      final repo = FirestoreSubscriptionRepository(firestoreForTest());

      // When / Then: ドキュメントパスとして不正な ID は見つからない扱い
      expect(await repo.findById('a/b'), isNull);
      await expectLater(
        repo.updateFetched('a/b', feed: rssFeed, fetchedAt: fetchedAt1),
        throwsA(isA<SubscriptionNotFoundException>()),
      );
    });

    test('should throw SubscriptionNotFoundException when a well-formed id '
        'does not exist', () async {
      // Given: 空のリポジトリ
      final repo = FirestoreSubscriptionRepository(firestoreForTest());
      final id = sha256Hex('not registered');

      // When: 形式は正しいが存在しない購読を更新する
      final call = repo.updateFetched(id, feed: rssFeed, fetchedAt: fetchedAt1);

      // Then: SubscriptionNotFoundException が投げられる
      await expectLater(
        call,
        throwsA(
          isA<SubscriptionNotFoundException>().having((e) => e.id, 'id', id),
        ),
      );
    });
  }, skip: firestoreSkip);
}

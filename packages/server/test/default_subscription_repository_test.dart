import 'dart:math';

import 'package:server/src/default_subscription_repository.dart';
import 'package:server/src/repository/in_memory_subscription_repository.dart';
import 'package:test/test.dart';

import 'repository/fixtures.dart';

void main() {
  group('createDefaultSubscriptionRepository', () {
    test(
      'should register only the fixed feed URL as unfetched when created',
      () async {
        // Given: なし

        // When: 既定リポジトリを生成して全件取得する
        final repo = await createDefaultSubscriptionRepository(
          feedUrl: feedUrlA,
        );
        final subscriptions = await repo.findAll();

        // Then: 固定URLが1件だけ、未取得状態で登録されている
        expect(subscriptions, hasLength(1));
        expect(subscriptions[0].feedUrl, equals(feedUrlA));
        expect(subscriptions[0].feed, isNull);
        expect(subscriptions[0].lastFetchedAt, isNull);
      },
    );

    test(
      'should register the given feed URL as unfetched when created',
      () async {
        // Given: 登録したいURL
        // When: そのURLで既定リポジトリを生成して全件取得する
        final repo = await createDefaultSubscriptionRepository(
          feedUrl: feedUrlB,
        );
        final subscriptions = await repo.findAll();

        // Then: 渡したURLが未取得状態で1件だけ登録されている
        expect(
          [for (final s in subscriptions) (s.feedUrl, s.feed, s.lastFetchedAt)],
          [(feedUrlB, null, null)],
        );
      },
    );

    test(
      'should not register the URL twice when it is already registered',
      () async {
        // Given: 同じURLを登録済みのリポジトリ
        final existing = InMemorySubscriptionRepository();
        await existing.add(feedUrlB);

        // When: 同じURLで既定リポジトリを生成して全件取得する
        final repo = await createDefaultSubscriptionRepository(
          repository: existing,
          feedUrl: feedUrlB,
        );
        final subscriptions = await repo.findAll();

        // Then: 1件のまま
        expect(subscriptions, hasLength(1));
        expect(subscriptions.single.feedUrl, equals(feedUrlB));
      },
    );
  });

  group('registerSubscriptions', () {
    // T20
    test(
      'should register multiple URLs as unfetched in order when given',
      () async {
        // Given: 空の InMemorySubscriptionRepository
        final repo = InMemorySubscriptionRepository();

        // When: 複数 URL を登録する
        await registerSubscriptions(repo, [feedUrlA, feedUrlB]);
        final subscriptions = await repo.findAll();

        // Then: 指定順に未取得状態で登録される
        expect(
          [for (final s in subscriptions) (s.feedUrl, s.feed, s.lastFetchedAt)],
          [(feedUrlA, null, null), (feedUrlB, null, null)],
        );
      },
    );

    // T21
    test(
      'should not duplicate already registered or repeated URLs when called',
      () async {
        // Given: feedUrlA 登録済みの InMemorySubscriptionRepository
        final repo = InMemorySubscriptionRepository();
        await repo.add(feedUrlA);

        // When: 登録済み URL と重複 URL を含むリストを登録する
        await registerSubscriptions(repo, [feedUrlA, feedUrlB, feedUrlB]);
        final subscriptions = await repo.findAll();

        // Then: 重複なく2件だけになる
        expect([
          for (final s in subscriptions) s.feedUrl,
        ], equals([feedUrlA, feedUrlB]));
      },
    );

    // T22
    test('should register nothing when given an empty URL list', () async {
      // Given: 空の InMemorySubscriptionRepository
      final repo = InMemorySubscriptionRepository();

      // When: 空リストを渡す
      await registerSubscriptions(repo, const []);
      final subscriptions = await repo.findAll();

      // Then: 空リストのまま
      expect(subscriptions, isEmpty);
    });
  });

  group('P2: registerSubscriptions invariants', () {
    final random = Random(42);
    const urlPool = [
      feedUrlA,
      feedUrlB,
      feedUrlC,
      'https://example.net/feed.xml',
    ];

    for (var i = 0; i < 50; i++) {
      final initialCount = random.nextInt(3);
      final initialUrls = [
        for (var j = 0; j < initialCount; j++)
          urlPool[random.nextInt(urlPool.length)],
      ];
      final inputCount = random.nextInt(6);
      final inputUrls = [
        for (var j = 0; j < inputCount; j++)
          urlPool[random.nextInt(urlPool.length)],
      ];

      test('should be idempotent for generated case $i', () async {
        // Given: 空または既存購読ありの InMemorySubscriptionRepository
        final repo = InMemorySubscriptionRepository();
        for (final url in initialUrls) {
          await repo.add(url);
        }

        // When: 1回実行後の状態を取得し、同じ引数でもう1回実行する
        await registerSubscriptions(repo, inputUrls);
        final afterFirst = [for (final s in await repo.findAll()) s.feedUrl];
        await registerSubscriptions(repo, inputUrls);
        final afterSecond = [for (final s in await repo.findAll()) s.feedUrl];

        // Then: 1回目と2回目の結果が完全一致し、入力のユニーク要素をすべて含む
        expect(afterSecond, equals(afterFirst));
        expect(afterFirst, containsAll(inputUrls.toSet()));
      });
    }
  });
}

import 'dart:convert';

import 'package:server/server.dart';
import 'package:server/src/repository/article_repository.dart';
import 'package:server/src/repository/in_memory_article_repository.dart';
import 'package:server/src/repository/in_memory_subscription_repository.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'repository/fixtures.dart';

void noopLogger(String message, bool isError) {}

/// id '1'(11/1) '2'(11/2) '3'(11/3) はフィード '1'、'4'(11/9) はフィード '2'。
/// '2' だけ既読。新しい順は ['4', '3', '2', '1']。
Future<InMemoryArticleRepository> seeded() async {
  final repo = InMemoryArticleRepository();
  await repo.addAll('1', [rss(1), rss(2), rss(3)]);
  await repo.addAll('2', [atomArticle]);
  await repo.setRead('2', isRead: true);
  return repo;
}

Handler handlerWith(ArticleRepository repo) => buildHandler(
  subscriptionRepository: InMemorySubscriptionRepository(),
  articleRepository: repo,
  logger: noopLogger,
);

Request get(String q) =>
    Request('GET', Uri.parse('http://localhost/articles$q'));

Request patch(String id, String body) =>
    Request('PATCH', Uri.parse('http://localhost/articles/$id'), body: body);

Future<Map<String, Object?>> decode(Response response) async =>
    jsonDecode(await response.readAsString()) as Map<String, Object?>;

List<Object?> ids(Map<String, Object?> json) =>
    (json['items'] as List).map((e) => (e as Map)['id']).toList();

void main() {
  group('GET /articles', () {
    test('should return 200 and application/json when requested', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: GET /articles を処理する
      final response = await handler(get(''));

      // Then: 200 と JSON の content-type になる
      expect(response.statusCode, equals(200));
      expect(response.mimeType, equals('application/json'));
    });

    test(
      'should return all articles newest first with default limit when no parameters',
      () async {
        // Given: 記事が登録されたリポジトリ
        final handler = handlerWith(await seeded());

        // When: パラメータなしで GET /articles を処理する
        final json = await decode(await handler(get('')));

        // Then: 全件が新しい順で、既定の limit が返る
        expect(ids(json), equals(['4', '3', '2', '1']));
        expect(json['limit'], equals(20));
      },
    );

    test('should represent an article in nested form when listed', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: limit=1 で GET /articles を処理する
      final json = await decode(await handler(get('?limit=1')));

      // Then: 先頭は入れ子の形の atomArticle になる
      expect(json['items'], [
        {
          'id': '4',
          'feedId': '2',
          'isRead': false,
          'article': atomArticle.toJson(),
        },
      ]);
    });

    test('should return only items and limit when listed', () async {
      // Given: feed-a に rss(1)〜rss(3) が保存されたリポジトリ
      final repo = InMemoryArticleRepository();
      await repo.addAll('feed-a', [rss(1), rss(2), rss(3)]);
      final handler = handlerWith(repo);

      // When: limit=2 で GET /articles を処理する
      final response = await handler(get('?limit=2'));

      // Then: 200。body のキーは items と limit だけで、新しい順に2件が返る
      expect(response.statusCode, equals(200));
      final json = await decode(response);
      expect(json.keys.toSet(), equals({'items', 'limit'}));
      expect(
        (json['items'] as List).map((e) => (e as Map)['article']),
        equals([rss(3).toJson(), rss(2).toJson()]),
      );
      expect(json['limit'], equals(2));
    });

    test('should return empty items when no articles exist', () async {
      // Given: 空のリポジトリ
      final handler = handlerWith(InMemoryArticleRepository());

      // When: GET /articles を処理する
      final response = await handler(get(''));

      // Then: 200 で空の items と既定の limit だけが返る
      expect(response.statusCode, equals(200));
      expect(await decode(response), {'items': [], 'limit': 20});
    });

    test(
      'should ignore offset, unread and feedId when they are given',
      () async {
        // Given: feed-a に rss(1)〜rss(3)、feed-b に rss(4) を保存し、rss(4) を既読にしたリポジトリ
        final repo = InMemoryArticleRepository();
        await repo.addAll('feed-a', [rss(1), rss(2), rss(3)]);
        final stored = await repo.addAll('feed-b', [rss(4)]);
        await repo.setRead(stored.single.id, isRead: true);
        final handler = handlerWith(repo);

        // When: 削除したパラメータ付きで GET /articles を処理する
        final response = await handler(
          get('?limit=2&offset=1&unread=true&feedId=feed-a'),
        );

        // Then: 200。?limit=2 だけのときと同じ結果になる
        expect(response.statusCode, equals(200));
        final json = await decode(response);
        expect(
          (json['items'] as List).map((e) => (e as Map)['article']),
          equals([rss(4).toJson(), rss(3).toJson()]),
        );
        expect(json.keys.toSet(), equals({'items', 'limit'}));
      },
    );

    test(
      'should return 200 when offset and unread have values that used to be invalid',
      () async {
        // Given: 空のリポジトリ
        final handler = handlerWith(InMemoryArticleRepository());

        // When: 旧仕様では 400 だった値で GET /articles を処理する
        final response = await handler(get('?offset=-1&unread=yes'));

        // Then: 200 で空の items と既定の limit が返る
        expect(response.statusCode, equals(200));
        expect(await decode(response), {'items': [], 'limit': 20});
      },
    );

    test('should return only one article when limit=1', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: limit=1 で GET /articles を処理する
      final json = await decode(await handler(get('?limit=1')));

      // Then: 最新の1件だけが返る
      expect(ids(json), equals(['4']));
      expect(json['limit'], equals(1));
    });

    test('should accept limit=100 when limit is at upper bound', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: limit=100 で GET /articles を処理する
      final json = await decode(await handler(get('?limit=100')));

      // Then: 全件が返り、limit は 100
      expect(ids(json), equals(['4', '3', '2', '1']));
      expect(json['limit'], equals(100));
    });

    test('should limit to 20 items when limit is omitted', () async {
      // Given: 25 件の記事が登録されたリポジトリ
      final repo = InMemoryArticleRepository();
      await repo.addAll('1', [for (var n = 1; n <= 25; n++) rss(n)]);
      final handler = handlerWith(repo);

      // When: パラメータなしで GET /articles を処理する
      final json = await decode(await handler(get('')));

      // Then: 新しい順に 20 件（'25'〜'6'）が返る
      expect(ids(json), equals([for (var n = 25; n >= 6; n--) '$n']));
      expect(json['limit'], equals(20));
    });

    test('should return 400 when limit=0', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: limit=0 で GET /articles を処理する
      final response = await handler(get('?limit=0'));

      // Then: 400 になる
      expect(response.statusCode, equals(400));
    });

    test('should return 400 when limit=101', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: limit=101 で GET /articles を処理する
      final response = await handler(get('?limit=101'));

      // Then: 400 になる
      expect(response.statusCode, equals(400));
    });

    test('should return 400 when limit is not an integer', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: limit=abc で GET /articles を処理する
      final response = await handler(get('?limit=abc'));

      // Then: 400 になる
      expect(response.statusCode, equals(400));
    });

    test('should return JSON error body when request is invalid', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: limit=0 で GET /articles を処理する
      final response = await handler(get('?limit=0'));

      // Then: application/json で error が文字列の本文になる
      expect(response.mimeType, equals('application/json'));
      expect((await decode(response))['error'], isA<String>());
    });
  });

  group('PATCH /articles/{id}', () {
    test('should mark as read and return the updated article', () async {
      // Given: 記事が登録されたリポジトリ（'1' は未読）
      final handler = handlerWith(await seeded());

      // When: PATCH /articles/1 に {"isRead":true} を送る
      final response = await handler(patch('1', '{"isRead":true}'));

      // Then: 200・application/json で更新後の記事が返る
      expect(response.statusCode, equals(200));
      expect(response.mimeType, equals('application/json'));
      expect(await decode(response), {
        'id': '1',
        'feedId': '1',
        'isRead': true,
        'article': rss(1).toJson(),
      });
    });

    test('should persist read state when marked as read', () async {
      // Given: 記事が登録されたリポジトリ（'1' は未読）
      final repo = await seeded();
      final handler = handlerWith(repo);

      // When: PATCH /articles/1 に {"isRead":true} を送る
      await handler(patch('1', '{"isRead":true}'));

      // Then: リポジトリ上で既読になっている
      expect((await repo.findById('1'))!.isRead, isTrue);
    });

    test('should mark as unread when isRead is false', () async {
      // Given: 記事が登録されたリポジトリ（'2' は既読）
      final repo = await seeded();
      final handler = handlerWith(repo);

      // When: PATCH /articles/2 に {"isRead":false} を送る
      final response = await handler(patch('2', '{"isRead":false}'));

      // Then: 200 で isRead が false になり、リポジトリにも反映される
      expect(response.statusCode, equals(200));
      expect((await decode(response))['isRead'], isFalse);
      expect((await repo.findById('2'))!.isRead, isFalse);
    });

    test('should succeed when the same value is given', () async {
      // Given: 記事が登録されたリポジトリ（'1' は未読）
      final handler = handlerWith(await seeded());

      // When: PATCH /articles/1 に {"isRead":false} を送る
      final response = await handler(patch('1', '{"isRead":false}'));

      // Then: 200 で isRead は false のまま
      expect(response.statusCode, equals(200));
      expect((await decode(response))['isRead'], isFalse);
    });

    test('should return 404 when the article does not exist', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: 存在しない id 999 に PATCH する
      final response = await handler(patch('999', '{"isRead":true}'));

      // Then: 404 になる
      expect(response.statusCode, equals(404));
    });

    test('should return JSON error body when the article is missing', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: 存在しない id 999 に PATCH する
      final response = await handler(patch('999', '{"isRead":true}'));

      // Then: application/json で error が文字列の本文になる
      expect(response.mimeType, equals('application/json'));
      expect((await decode(response))['error'], isA<String>());
    });

    test('should return 400 when body is not JSON', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: PATCH /articles/1 に JSON でないボディを送る
      final response = await handler(patch('1', 'abc'));

      // Then: 400 になる
      expect(response.statusCode, equals(400));
    });

    test('should return 400 when body is empty', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: PATCH /articles/1 に 空のボディを送る
      final response = await handler(patch('1', ''));

      // Then: 400 になる
      expect(response.statusCode, equals(400));
    });

    test('should return 400 when isRead is missing', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: PATCH /articles/1 に isRead がないボディを送る
      final response = await handler(patch('1', '{}'));

      // Then: 400 になる
      expect(response.statusCode, equals(400));
    });

    test('should return 400 when isRead is not a boolean', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: PATCH /articles/1 に 真偽値でない isReadを送る
      final response = await handler(patch('1', '{"isRead":"true"}'));

      // Then: 400 になる
      expect(response.statusCode, equals(400));
    });

    test('should return 400 when body is not a JSON object', () async {
      // Given: 記事が登録されたリポジトリ
      final handler = handlerWith(await seeded());

      // When: PATCH /articles/1 に オブジェクトでないボディを送る
      final response = await handler(patch('1', '[true]'));

      // Then: 400 になる
      expect(response.statusCode, equals(400));
    });

    test('should keep read state when body is invalid', () async {
      // Given: 記事が登録されたリポジトリ（'1' は未読）
      final repo = await seeded();
      final handler = handlerWith(repo);

      // When: PATCH /articles/1 に真偽値でない isRead を送る
      await handler(patch('1', '{"isRead":"true"}'));

      // Then: '1' は未読のまま
      expect((await repo.findById('1'))!.isRead, isFalse);
    });
  });
}

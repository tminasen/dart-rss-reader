import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:google_cloud_firestore/google_cloud_firestore.dart';
import 'package:shared/shared.dart';

import 'article_repository.dart';
import 'repository_exception.dart';
import 'stored_article.dart';

/// 基準日時のない記事の `baseDate`。降順で最後になる int64 の最小値。
const _noBaseDate = -9223372036854775808;

/// Firestore に記事を保存する。
///
/// ドキュメント `articles/{id}` の ID は、フィード ID と一意キーを JSON 配列に
/// した文字列の sha256（16進小文字64文字）。同じ記事は同じ ID になるので、
/// 存在しない場合だけ作成して重複と既読の上書きを防ぐ。
/// 日時なし記事の保存順は、`counters/articles` の `next` を
/// トランザクションで加算して払い出す連番 `seq` で保つ。
/// 並べ替え（`baseDate` 降順、`seq` 昇順）は本番では複合インデックスが必要。
final class FirestoreArticleRepository implements ArticleRepository {
  FirestoreArticleRepository(this._firestore);

  final Firestore _firestore;

  CollectionReference<DocumentData> get _articles =>
      _firestore.collection('articles');

  DocumentReference<DocumentData> get _counter =>
      _firestore.collection('counters').doc('articles');

  @override
  Future<List<StoredArticle>> addAll(
    String feedId,
    List<Article> articles,
  ) async {
    // 入力内の重複は先に出てきたものを残す。
    final candidates = <String, (String, Article)>{};
    for (final a in articles) {
      final key = _uniqueKey(a);
      if (key == null) continue;
      candidates.putIfAbsent(_idOf(feedId, key), () => (key, a));
    }
    if (candidates.isEmpty) return [];

    return _firestore.runTransaction((tx) async {
      final refs = [for (final id in candidates.keys) _articles.doc(id)];
      final existing = await tx.getAll(refs);
      var next = ((await tx.get(_counter)).data()?['next'] as int?) ?? 1;

      final added = <StoredArticle>[];
      for (final (index, snapshot) in existing.indexed) {
        if (snapshot.exists) continue;

        final (key, article) = candidates[refs[index].id]!;
        tx.create(refs[index], {
          'feedId': feedId,
          'uniqueKey': key,
          'baseDate': _baseDate(article)?.microsecondsSinceEpoch ?? _noBaseDate,
          'seq': next++,
          'articleJson': jsonEncode(article.toJson()),
          'isRead': false,
        });
        added.add(
          StoredArticle(
            id: refs[index].id,
            feedId: feedId,
            article: article,
            isRead: false,
          ),
        );
      }
      if (added.isNotEmpty) tx.set(_counter, {'next': next});
      return added;
    });
  }

  @override
  Future<StoredArticle?> findById(String id) async {
    if (!_isValidId(id)) return null;

    final snapshot = await _articles.doc(id).get();
    return snapshot.exists ? _toStoredArticle(id, snapshot.data()!) : null;
  }

  @override
  Future<List<StoredArticle>> find({int? limit}) async {
    if (limit != null && limit < 1) {
      throw ArgumentError.value(limit, 'limit', 'must be at least 1');
    }

    var query = _articles.orderBy('baseDate', descending: true).orderBy('seq');
    if (limit != null) query = query.limit(limit);
    final snapshot = await query.get();
    return [
      for (final doc in snapshot.docs) _toStoredArticle(doc.id, doc.data()),
    ];
  }

  @override
  Future<int> count(String feedId) async {
    final snapshot = await _articles
        .where('feedId', WhereFilter.equal, feedId)
        .count()
        .get();
    return snapshot.count ?? 0;
  }

  @override
  Future<StoredArticle> setRead(String id, {required bool isRead}) async {
    if (!_isValidId(id)) throw ArticleNotFoundException(id);

    final ref = _articles.doc(id);
    return _firestore.runTransaction((tx) async {
      final snapshot = await tx.get(ref);
      if (!snapshot.exists) throw ArticleNotFoundException(id);

      tx.update(ref, {'isRead': isRead});
      return _toStoredArticle(id, {...snapshot.data()!, 'isRead': isRead});
    });
  }
}

StoredArticle _toStoredArticle(String id, DocumentData data) => StoredArticle(
  id: id,
  feedId: data['feedId'] as String,
  article: Article.fromJson(
    jsonDecode(data['articleJson'] as String) as Map<String, dynamic>,
  ),
  isRead: data['isRead'] as bool,
);

String _idOf(String feedId, String uniqueKey) =>
    sha256.convert(utf8.encode(jsonEncode([feedId, uniqueKey]))).toString();

/// フィード内で記事を一意に識別するキー。RSS は guid、なければ link、Atom は id。
/// 空文字の guid / link は「ない」として扱う。
/// キーが作れない記事は null。
String? _uniqueKey(Article article) => switch (article) {
  RssArticle(:final guid, :final link) => _nonEmpty(guid) ?? _nonEmpty(link),
  AtomArticle(:final id) => id,
};

String? _nonEmpty(String? s) => (s == null || s.isEmpty) ? null : s;

/// 並び順の基準日時。
DateTime? _baseDate(Article article) => switch (article) {
  RssArticle(:final pubDate) => pubDate,
  AtomArticle(:final published, :final updated) => published ?? updated,
};

/// 採番した形（16進小文字64文字）だけを有効とする。`/` を含む ID などは
/// ドキュメントパスとして不正になるので、Firestore に問い合わせない。
bool _isValidId(String id) => _idPattern.hasMatch(id);

final _idPattern = RegExp(r'^[0-9a-f]{64}$');

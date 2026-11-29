import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:google_cloud_firestore/google_cloud_firestore.dart';
import 'package:shared/shared.dart';

import 'repository_exception.dart';
import 'subscription.dart';
import 'subscription_repository.dart';

/// Firestore に購読を保存する。
///
/// ドキュメント `subscriptions/{id}` の ID は feedUrl の sha256（16進小文字64文字）。
/// 登録順は、`counters/subscriptions` の `next` をトランザクションで加算して
/// 払い出す連番 `seq` で保つ。
final class FirestoreSubscriptionRepository implements SubscriptionRepository {
  FirestoreSubscriptionRepository(this._firestore);

  final Firestore _firestore;

  CollectionReference<DocumentData> get _subscriptions =>
      _firestore.collection('subscriptions');

  DocumentReference<DocumentData> get _counter =>
      _firestore.collection('counters').doc('subscriptions');

  @override
  Future<Subscription> add(String feedUrl) {
    final ref = _subscriptions.doc(_idOf(feedUrl));
    return _firestore.runTransaction((tx) async {
      final existing = await tx.get(ref);
      if (existing.exists) return _toSubscription(ref.id, existing.data()!);

      final seq = ((await tx.get(_counter)).data()?['next'] as int?) ?? 1;
      tx.create(ref, {'feedUrl': feedUrl, 'seq': seq});
      tx.set(_counter, {'next': seq + 1});
      return Subscription(id: ref.id, feedUrl: feedUrl);
    });
  }

  @override
  Future<Subscription?> findById(String id) async {
    if (!_isValidId(id)) return null;
    return _first(await _subscriptions.doc(id).get());
  }

  @override
  Future<Subscription?> findByUrl(String feedUrl) async =>
      _first(await _subscriptions.doc(_idOf(feedUrl)).get());

  @override
  Future<List<Subscription>> findAll() async {
    final snapshot = await _subscriptions.orderBy('seq').get();
    return [
      for (final doc in snapshot.docs) _toSubscription(doc.id, doc.data()),
    ];
  }

  @override
  Future<Subscription> updateFetched(
    String id, {
    required Feed feed,
    required DateTime fetchedAt,
  }) async {
    if (!_isValidId(id)) throw SubscriptionNotFoundException(id);

    final ref = _subscriptions.doc(id);
    return _firestore.runTransaction((tx) async {
      final snapshot = await tx.get(ref);
      if (!snapshot.exists) throw SubscriptionNotFoundException(id);

      final updates = {
        'feedJson': jsonEncode(feed.toJson()),
        'lastFetchedAt': fetchedAt.toIso8601String(),
      };
      tx.update(ref, updates);
      return _toSubscription(id, {...snapshot.data()!, ...updates});
    });
  }
}

Subscription? _first(DocumentSnapshot<DocumentData> snapshot) =>
    snapshot.exists ? _toSubscription(snapshot.id, snapshot.data()!) : null;

Subscription _toSubscription(String id, DocumentData data) {
  final feedJson = data['feedJson'] as String?;
  final lastFetchedAt = data['lastFetchedAt'] as String?;
  return Subscription(
    id: id,
    feedUrl: data['feedUrl'] as String,
    feed: feedJson == null
        ? null
        : Feed.fromJson(jsonDecode(feedJson) as Map<String, dynamic>),
    lastFetchedAt: lastFetchedAt == null ? null : DateTime.parse(lastFetchedAt),
  );
}

String _idOf(String feedUrl) => sha256.convert(utf8.encode(feedUrl)).toString();

/// 採番した形（16進小文字64文字）だけを有効とする。`/` を含む ID などは
/// ドキュメントパスとして不正になるので、Firestore に問い合わせない。
bool _isValidId(String id) => _idPattern.hasMatch(id);

final _idPattern = RegExp(r'^[0-9a-f]{64}$');

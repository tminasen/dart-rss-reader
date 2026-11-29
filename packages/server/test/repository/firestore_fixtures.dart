import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:google_cloud_firestore/google_cloud_firestore.dart';
import 'package:test/test.dart';

/// Firestore エミュレータに接続できないときの skip 理由。接続できるなら null。
/// `group` / `test` の `skip:` にそのまま渡す。
final String? firestoreSkip =
    Platform.environment['FIRESTORE_EMULATOR_HOST'] == null
    ? 'FIRESTORE_EMULATOR_HOST is not set'
    : null;

var _projectCounter = 0;

/// テストごとに一意の projectId を持つ [Firestore] を作る。
/// エミュレータはプロジェクト単位でデータを分けるので、テスト同士が干渉しない。
/// テストの終了時に [Firestore.terminate] する。テストの中から呼ぶこと。
Firestore firestoreForTest() {
  final projectId =
      'test-$pid-${_projectCounter++}-${DateTime.now().microsecondsSinceEpoch}';
  final firestore = Firestore(settings: Settings(projectId: projectId));
  addTearDown(firestore.terminate);
  return firestore;
}

/// [s] を UTF-8 として sha256 を取った16進小文字64文字。
String sha256Hex(String s) => sha256.convert(utf8.encode(s)).toString();

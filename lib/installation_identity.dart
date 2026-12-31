import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

class InstallationIdentity {
  InstallationIdentity._();

  // v1 ID는 공개 이미지 URL에 노출된 적이 있어, 정식 출시 전에 키를 바꿔 모두 새로 발급한다.
  // 출시 후에 이 키를 바꾸면 모든 사용자가 보관함과 공유 횟수를 잃는다.
  static const _storageKey = 'healing_hi_installation_id_v2';
  static const _exposedStorageKey = 'healing_hi_installation_id_v1';
  static const _storage = FlutterSecureStorage();

  static String? _id;

  static String get id {
    final value = _id;
    if (value == null) {
      throw StateError('InstallationIdentity.initialize() must run first.');
    }
    return value;
  }

  /// 이미지 경로처럼 외부에 공개되는 곳에 쓰는 ID.
  ///
  /// [id]는 요청 헤더로 보내는 인증 수단이라 공개 URL에 넣으면 안 된다.
  static String get publicId => publicIdOf(id);

  /// 설치 ID의 단방향 해시. DB의 `public.request_public_id()`와 계산식이 같아야 한다.
  /// 다르면 이미지 업로드가 RLS로 거부된다.
  static String publicIdOf(String installationId) => sha256
      .convert(utf8.encode('healing-hi:public-id:v1:$installationId'))
      .toString()
      .substring(0, 32);

  static Future<void> initialize() async {
    var storedId = await _storage.read(key: _storageKey);
    if (storedId == null || storedId.isEmpty) {
      storedId = const Uuid().v4();
      await _storage.write(key: _storageKey, value: storedId);
      await _storage.delete(key: _exposedStorageKey);
    }

    _id = storedId;
  }
}

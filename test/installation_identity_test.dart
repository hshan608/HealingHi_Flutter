import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/installation_identity.dart';

void main() {
  const installationId = '00000000-0000-4000-8000-000000000000';

  test('공개 ID는 DB의 request_public_id()와 같은 값이다', () {
    // DB에서 같은 설치 ID 헤더로 public.request_public_id()를 실행해 얻은 값.
    // 이 값이 달라지면 모든 이미지 업로드가 RLS로 거부된다.
    expect(
      InstallationIdentity.publicIdOf(installationId),
      'fd5ec1f49484569a21f6f0f7fc2d8378',
    );
  });

  test('공개 ID로 설치 ID를 알 수 없고 설치마다 값이 다르다', () {
    final publicId = InstallationIdentity.publicIdOf(installationId);

    expect(publicId, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(publicId, isNot(contains(installationId.replaceAll('-', ''))));
    expect(
      InstallationIdentity.publicIdOf('00000000-0000-4000-8000-000000000001'),
      isNot(publicId),
    );
  });

  test('노출된 적 있는 v1 설치 ID는 쓰지 않고 새로 발급한다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({
      'healing_hi_installation_id_v1': installationId,
    });

    try {
      await InstallationIdentity.initialize();
    } catch (_) {
      // 테스트 환경에는 기기 정보 플러그인이 없다. 설치 ID는 이미 발급된 상태다.
    }
    final stored = await const FlutterSecureStorage().readAll();

    expect(InstallationIdentity.id, isNot(installationId));
    expect(stored, {'healing_hi_installation_id_v2': InstallationIdentity.id});
  });
}

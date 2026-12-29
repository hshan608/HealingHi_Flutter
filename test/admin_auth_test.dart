import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/admin_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late int signOutCount;

  setUp(() => signOutCount = 0);

  Future<AdminLoginResult> login({
    Object? signInError,
    bool isAdmin = true,
    Object? checkError,
    Object? signOutError,
  }) {
    return AdminAuth.login(
      ' admin@example.com ',
      'password',
      signIn: (email, _) async {
        expect(email, 'admin@example.com');
        if (signInError != null) throw signInError;
      },
      checkAdmin: () async {
        if (checkError != null) throw checkError;
        return isAdmin;
      },
      signOut: () async {
        signOutCount++;
        if (signOutError != null) throw signOutError;
      },
    );
  }

  test('등록된 관리자 계정은 로그인되고 세션이 유지된다', () async {
    expect(await login(), AdminLoginResult.success);
    expect(signOutCount, 0);
  });

  test('관리자로 등록되지 않은 계정은 세션을 남기지 않는다', () async {
    expect(await login(isAdmin: false), AdminLoginResult.notAdmin);
    expect(signOutCount, 1);
  });

  test('권한 확인에 실패하면 로그아웃 통보까지 실패해도 예외를 던지지 않는다', () async {
    final result = await login(
      checkError: Exception('network'),
      signOutError: Exception('network'),
    );

    expect(result, AdminLoginResult.failed);
    expect(signOutCount, 1);
  });

  test('비밀번호 오류와 네트워크 오류를 구분한다', () async {
    expect(
      await login(
        signInError: AuthApiException(
          'Invalid login credentials',
          statusCode: '400',
          code: 'invalid_credentials',
        ),
      ),
      AdminLoginResult.invalidCredentials,
    );
    expect(
      await login(signInError: AuthRetryableFetchException()),
      AdminLoginResult.failed,
    );
    expect(
      await login(
        signInError: AuthApiException('Too many requests', statusCode: '429'),
      ),
      AdminLoginResult.tooManyAttempts,
    );
    expect(signOutCount, 0);
  });

  test('권한 거절과 만료된 세션만 다시 로그인을 요구한다', () {
    expect(
      AdminAuth.requiresLogin(
        const PostgrestException(message: 'denied', code: '42501'),
      ),
      isTrue,
    );
    expect(
      AdminAuth.requiresLogin(
        const PostgrestException(message: 'JWT expired', code: 'PGRST303'),
      ),
      isTrue,
    );
    expect(AdminAuth.requiresLogin(Exception('network')), isFalse);
  });
}

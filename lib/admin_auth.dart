import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 관리자 로그인 결과. 화면은 결과별 [message]를 그대로 표시한다.
enum AdminLoginResult {
  success(''),
  invalidCredentials('이메일 또는 비밀번호가 올바르지 않습니다'),
  emailNotConfirmed('이메일 인증이 완료되지 않은 계정입니다'),
  notAdmin('관리자로 등록되지 않은 계정입니다'),
  tooManyAttempts('로그인 시도가 많습니다. 잠시 후 다시 시도해 주세요'),
  failed('로그인하지 못했습니다. 네트워크 상태를 확인해 주세요');

  const AdminLoginResult(this.message);

  final String message;
}

/// Supabase Auth 계정 기반 관리자 인증.
///
/// 일반 사용자는 로그인하지 않으며 세션은 관리자에게만 생긴다. 세션은 기기에 저장되어
/// 앱을 다시 켜도 유지된다. 권한 판정은 서버의 `is_admin()`이 하고, 여기서의 확인은
/// 안내 문구를 구분하기 위한 것이다.
class AdminAuth {
  AdminAuth._();

  static GoTrueClient get _auth => Supabase.instance.client.auth;

  static bool get hasSession => _auth.currentSession != null;

  /// 로그인 후 관리자 등록 여부까지 확인한다. 관리자로 확인되지 않으면 세션을 남기지 않는다.
  static Future<AdminLoginResult> login(
    String email,
    String password, {
    @visibleForTesting
    Future<void> Function(String email, String password) signIn = _signIn,
    @visibleForTesting Future<bool> Function() checkAdmin = _checkAdmin,
    @visibleForTesting Future<void> Function() signOut = _signOut,
  }) async {
    try {
      await signIn(email.trim(), password);
    } on AuthException catch (error) {
      return _resultFromAuthError(error);
    } catch (error) {
      debugPrint('관리자 로그인 실패: $error');
      return AdminLoginResult.failed;
    }

    try {
      if (await checkAdmin()) return AdminLoginResult.success;
      await logout(signOut: signOut);
      return AdminLoginResult.notAdmin;
    } catch (error) {
      debugPrint('관리자 권한 확인 실패: $error');
      await logout(signOut: signOut);
      return AdminLoginResult.failed;
    }
  }

  /// 이 기기의 세션만 지운다. 서버 통보가 실패해도 기기의 세션은 이미 지워진 상태다.
  static Future<void> logout({
    @visibleForTesting Future<void> Function() signOut = _signOut,
  }) async {
    try {
      await signOut();
    } catch (error) {
      debugPrint('로그아웃 서버 통보 실패(기기 세션은 삭제됨): $error');
    }
  }

  /// 세션 만료·관리자 해제처럼 다시 로그인해야 하는 오류인지 판정한다.
  static bool requiresLogin(Object error) =>
      error is PostgrestException &&
      const {'42501', 'PGRST301', 'PGRST303'}.contains(error.code);

  static AdminLoginResult _resultFromAuthError(AuthException error) {
    if (error.code == 'invalid_credentials') {
      return AdminLoginResult.invalidCredentials;
    }
    if (error.code == 'email_not_confirmed') {
      return AdminLoginResult.emailNotConfirmed;
    }
    if (error.statusCode == '429') return AdminLoginResult.tooManyAttempts;
    debugPrint('관리자 로그인 실패: $error');
    return AdminLoginResult.failed;
  }

  static Future<void> _signIn(String email, String password) =>
      _auth.signInWithPassword(email: email, password: password);

  static Future<bool> _checkAdmin() async =>
      await Supabase.instance.client.rpc('is_admin') == true;

  static Future<void> _signOut() => _auth.signOut();
}

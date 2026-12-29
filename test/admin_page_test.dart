import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/admin_page.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

void main() {
  var isAdmin = true;
  final requests = <http.Request>[];

  // postgrest가 response.request를 필수로 읽으므로 요청을 응답에 함께 넣는다.
  http.Response json(Object? body, {int status = 200}) => http.Response(
    jsonEncode(body),
    status,
    request: requests.last,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  /// 서명은 검증하지 않으므로 만료 시각만 유효한 가짜 토큰을 쓴다.
  String fakeJwt() {
    String encode(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    final expiresAt =
        DateTime.now().millisecondsSinceEpoch ~/ 1000 +
        const Duration(hours: 1).inSeconds;
    return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.'
        '${encode({'sub': 'admin', 'exp': expiresAt})}.signature';
  }

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'anon-key',
      headers: {'x-installation-id': 'installation-id'},
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      httpClient: MockClient((request) async {
        requests.add(request);
        switch (request.url.pathSegments.last) {
          case 'token':
            return json({
              'access_token': fakeJwt(),
              'token_type': 'bearer',
              'expires_in': 3600,
              'refresh_token': 'refresh',
              'user': {
                'id': 'admin',
                'aud': 'authenticated',
                'app_metadata': <String, dynamic>{},
                'user_metadata': <String, dynamic>{},
                'created_at': '2026-12-29T00:00:00Z',
              },
            });
          case 'is_admin':
            return json(isAdmin);
          case 'admin_get_pending_quotes':
            if (!isAdmin) {
              return json({'code': '42501', 'message': 'denied'}, status: 403);
            }
            return json([
              {
                'id': 7,
                'text_kr': '검토할 명언',
                'resoner_kr': '저자',
                'tag_kr': '위로',
                'device_id': 'applicant',
                'applicant_name': '익명',
              },
            ]);
          case 'admin_approve_quote':
            return isAdmin
                ? json(true)
                : json({'code': '42501', 'message': 'denied'}, status: 403);
        }
        return http.Response('', 204);
      }),
    );
  });

  setUp(() {
    isAdmin = true;
    requests.clear();
  });

  Future<void> submitLogin(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: AdminPage()));
    await tester.enterText(find.byType(TextField).first, 'admin@example.com');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.widgetWithText(ElevatedButton, '로그인'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('이메일과 비밀번호가 비어 있으면 요청하지 않고 안내한다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AdminPage()));
    await tester.tap(find.widgetWithText(ElevatedButton, '로그인'));
    await tester.pump();

    expect(find.text('이메일과 비밀번호를 입력해 주세요'), findsOneWidget);
    expect(requests, isEmpty);
  });

  testWidgets('관리자가 아닌 계정은 목록 대신 안내를 보고 세션이 남지 않는다', (tester) async {
    isAdmin = false;
    await submitLogin(tester);

    expect(find.text('관리자로 등록되지 않은 계정입니다'), findsOneWidget);
    expect(Supabase.instance.client.auth.currentSession, isNull);
  });

  testWidgets('로그인한 관리자는 신청을 보고, 권한이 해제되면 로그인 화면으로 돌아간다', (tester) async {
    await submitLogin(tester);

    expect(find.text('검토할 명언'), findsOneWidget);
    final listRequest = requests.lastWhere(
      (request) => request.url.path.endsWith('admin_get_pending_quotes'),
    );
    // 로그인해도 설치 ID 헤더가 유지되어야 관리자의 보관함·공유 기록이 그대로 보인다.
    expect(listRequest.headers['x-installation-id'], 'installation-id');
    expect(listRequest.headers['Authorization'], isNot('Bearer anon-key'));

    isAdmin = false;
    await tester.tap(find.widgetWithText(ElevatedButton, '승인'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();

    expect(find.text('로그인이 만료되었거나 관리자 권한이 없습니다'), findsOneWidget);
    expect(find.text('검토할 명언'), findsNothing);
    expect(Supabase.instance.client.auth.currentSession, isNull);
  });
}

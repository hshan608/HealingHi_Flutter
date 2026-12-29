import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/admin_reports_view.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final calls = <String>[];
  final bodies = <String>[];
  Map<String, dynamic>? report;
  var storageStatus = 200;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'anon-key',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      httpClient: MockClient((request) async {
        final endpoint = request.url.pathSegments.last;
        calls.add('${request.method} $endpoint');
        bodies.add(request.body);
        Object? response = true;
        var status = 200;
        switch (endpoint) {
          case 'admin_get_user_reports':
            response = [if (report != null) report];
          case 'admin_reset_nickname':
            report!['nickname'] = '익명7';
          case 'admin_remove_profile_image':
            report!['profile_image_url'] = null;
          case 'admin_resolve_user_reports':
            report = null;
          case 'avatars': // Storage 파일 삭제
            status = storageStatus;
            response = status == 200
                ? <Object>[]
                : {'statusCode': '403', 'error': 'denied', 'message': 'denied'};
        }
        return http.Response(
          jsonEncode(response),
          status,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });

  setUp(() {
    calls.clear();
    bodies.clear();
    storageStatus = 200;
    report = {
      'public_id': 'target',
      'nickname': '나쁜닉네임',
      'profile_image_url':
          'https://example.supabase.co/storage/v1/object/public/avatars/profiles/target.jpg?v=1',
      'reported_nicknames': ['나쁜닉네임'],
      'reasons': ['nickname', 'profile_image'],
      'report_count': 2,
      'last_reported_at': '2026-12-30T00:00:00Z',
    };
  });

  Future<List<String>> open(WidgetTester tester) async {
    final errors = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminReportsView(onError: (label, _) => errors.add(label)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return errors;
  }

  testWidgets('신고를 보고 닉네임 초기화·사진 삭제 후 처리 완료할 수 있다', (tester) async {
    final errors = await open(tester);
    expect(find.text('나쁜닉네임'), findsOneWidget);
    expect(find.text('신고 2건 · 부적절한 닉네임, 부적절한 프로필 사진'), findsOneWidget);

    await tester.tap(find.text('닉네임 초기화'));
    await tester.pumpAndSettle();
    expect(find.text('익명7'), findsOneWidget);
    expect(find.text('신고 당시: 나쁜닉네임'), findsOneWidget);

    await tester.tap(find.text('사진 삭제'));
    await tester.pumpAndSettle();
    // 파일을 먼저 지우고 나서 연결을 끊는다. 주소의 캐시용 쿼리는 경로에 넣지 않는다.
    final deleteIndex = calls.indexOf('DELETE avatars');
    expect(jsonDecode(bodies[deleteIndex]), {
      'prefixes': ['profiles/target.jpg'],
    });
    expect(
      calls.indexOf('POST admin_remove_profile_image'),
      greaterThan(deleteIndex),
    );

    await tester.tap(find.text('처리 완료'));
    await tester.pumpAndSettle();
    expect(find.text('처리할 신고가 없습니다'), findsOneWidget);
    expect(errors, isEmpty);
  });

  testWidgets('사진 파일을 지우지 못하면 연결을 끊지 않고 오류를 알린다', (tester) async {
    storageStatus = 403;
    final errors = await open(tester);
    await tester.tap(find.text('사진 삭제'));
    await tester.pumpAndSettle();

    expect(errors, ['사진 삭제 실패']);
    expect(calls, isNot(contains('POST admin_remove_profile_image')));
  });
}

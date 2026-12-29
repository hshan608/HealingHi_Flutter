import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/installation_identity.dart';
import 'package:healing_hi/legal_page.dart';
import 'package:healing_hi/setting_page.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const otherPublicId = 'other-public-id';
  final requests = <http.Request>[];
  var otherHidden = false;
  var reportStatus = 200;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'healing_hi_installation_id_v2': '9d0c3f0e-6f7a-4c55-9f6e-0a4c3c1f2b11',
    });
    try {
      await InstallationIdentity.initialize();
    } catch (_) {
      // 테스트 환경에는 기기 정보 플러그인이 없다. 설치 ID는 이미 읽힌 상태다.
    }
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'anon-key',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      httpClient: MockClient((request) async {
        requests.add(request);
        final endpoint = request.url.pathSegments.last;
        final body = jsonDecode(request.body.isEmpty ? '{}' : request.body);
        Object? response = <Object>[];
        var status = 200;
        switch (endpoint) {
          case 'device_shares':
            response = [
              {'share_count': 12, 'quote_request_share_count': 0},
            ];
          case 'users':
            response = [
              {'user_id': '내이름', 'profile_image_url': null, 'language': 'kor'},
            ];
          case 'get_share_leaderboard':
            response = [
              {
                'rank': 1,
                'display_name': otherHidden ? '숨긴 사용자' : '나쁜닉네임',
                'profile_image_url': null,
                'share_count': 30,
                'is_current_user': false,
                'public_id': otherPublicId,
                'is_hidden': otherHidden,
              },
              {
                'rank': 2,
                'display_name': '내이름',
                'profile_image_url': null,
                'share_count': 12,
                'is_current_user': true,
                'public_id': InstallationIdentity.publicId,
                'is_hidden': false,
              },
            ];
          case 'report_user':
            status = reportStatus;
            if (status == 200) otherHidden = true;
            response = status == 200
                ? true
                : {'message': 'daily report limit exceeded'};
          case 'set_user_hidden':
            otherHidden = (body as Map)['p_hidden'] as bool;
            response = true;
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

  setUp(() async {
    requests.clear();
    otherHidden = false;
    reportStatus = 200;
    await (await SharedPreferences.getInstance()).clear();
  });

  // 메달·반짝이 애니메이션이 계속 돌아 pumpAndSettle을 쓸 수 없다.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> openSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(411.4, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: MyPageScreen(onInterstitialRequested: () {})),
    );
    await settle(tester);
  }

  Future<void> openLeaderboard(WidgetTester tester) async {
    await openSettings(tester);
    await tester.tap(find.byTooltip('공유 리더보드 보기'));
    await settle(tester);
  }

  Map<String, dynamic> bodyOf(String endpoint) =>
      jsonDecode(
            requests.lastWhere((r) => r.url.pathSegments.last == endpoint).body,
          )
          as Map<String, dynamic>;

  testWidgets('랭킹에서 다른 사용자를 신고하면 접수 안내 뒤 이름이 숨겨진다', (tester) async {
    await openLeaderboard(tester);
    expect(find.text('나쁜닉네임'), findsOneWidget);
    // 내 카드에는 신고 메뉴가 없다.
    expect(find.byIcon(Icons.more_vert), findsOneWidget);

    await tester.tap(find.byTooltip('신고 또는 숨기기'));
    await settle(tester);
    await tester.tap(find.text('신고하기'));
    await settle(tester);
    await tester.tap(find.text('부적절한 닉네임'));
    await settle(tester);

    expect(bodyOf('report_user'), {
      'p_public_id': otherPublicId,
      'p_reason': 'nickname',
    });
    expect(find.text('신고가 접수되었어요'), findsOneWidget);
    await tester.tap(find.text('확인'));
    await settle(tester);

    expect(find.text('나쁜닉네임'), findsNothing);
    expect(find.text('숨긴 사용자'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('숨긴 사용자는 같은 메뉴에서 다시 표시할 수 있다', (tester) async {
    await openLeaderboard(tester);
    await tester.tap(find.byTooltip('신고 또는 숨기기'));
    await settle(tester);
    await tester.tap(find.text('이 사용자 숨기기'));
    await settle(tester);
    expect(find.text('숨긴 사용자'), findsOneWidget);

    await tester.tap(find.byTooltip('숨김 해제'));
    await settle(tester);
    await tester.tap(find.widgetWithText(ListTile, '숨김 해제'));
    await settle(tester);
    expect(bodyOf('set_user_hidden')['p_hidden'], isFalse);
    expect(find.text('나쁜닉네임'), findsOneWidget);
  });

  testWidgets('신고가 거절되면 숨기지 않고 이유를 안내한다', (tester) async {
    reportStatus = 400;
    await openLeaderboard(tester);
    await tester.tap(find.byTooltip('신고 또는 숨기기'));
    await settle(tester);
    await tester.tap(find.text('신고하기'));
    await settle(tester);
    await tester.tap(find.text('기타 부적절한 내용'));
    await settle(tester);

    expect(find.text('신고하지 못했어요'), findsOneWidget);
    expect(find.textContaining('하루에 신고할 수 있는 횟수'), findsOneWidget);
    await tester.tap(find.text('확인'));
    await settle(tester);
    expect(find.text('나쁜닉네임'), findsOneWidget);
  });

  testWidgets('닉네임 변경은 약관에 동의해야 시작되고 동의는 한 번만 받는다', (tester) async {
    bool isEditing() =>
        !tester.widget<TextField>(find.byType(TextField)).readOnly;

    await openSettings(tester);
    await tester.tap(find.text('변경하기'));
    await settle(tester);
    expect(find.text('올리기 전에 확인해 주세요'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await settle(tester);
    expect(isEditing(), isFalse);

    await tester.tap(find.text('변경하기'));
    await settle(tester);
    await tester.tap(find.text('동의하고 계속'));
    await settle(tester);
    expect(isEditing(), isTrue);
    expect(
      (await SharedPreferences.getInstance()).getBool(TermsConsent.storageKey),
      isTrue,
    );

    // 화면을 다시 열어도 동의를 또 묻지 않는다.
    await tester.pumpWidget(const SizedBox());
    await openSettings(tester);
    await tester.tap(find.text('변경하기'));
    await settle(tester);
    expect(find.text('올리기 전에 확인해 주세요'), findsNothing);
    expect(isEditing(), isTrue);
  });

  for (final document in LegalDocument.values) {
    testWidgets('설정 화면에서 ${document.title}을 열어 끝까지 볼 수 있다', (tester) async {
      await openSettings(tester);
      await tester.ensureVisible(find.text(document.title));
      await tester.tap(find.text(document.title));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('문서를 불러오지 못했어요.'), findsNothing);
      // 마크다운 기호가 화면에 그대로 보이지 않는다.
      expect(find.textContaining(RegExp(r'^(#|- )')), findsNothing);
      final lastHeading = switch (document) {
        LegalDocument.privacyPolicy => '10. 방침의 변경',
        LegalDocument.termsOfService => '7. 준거법과 문의',
      };
      await tester.ensureVisible(find.text(lastHeading));
      expect(find.text(lastHeading), findsOneWidget);
    });
  }
}

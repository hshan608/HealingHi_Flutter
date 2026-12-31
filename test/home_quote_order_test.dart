import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/home_page.dart';
import 'package:healing_hi/published_request_notice.dart';
import 'package:healing_hi/quote_feed.dart';
import 'package:healing_hi/quote_list_page.dart';
import 'package:healing_hi/resoner_image_helper.dart';
import 'package:healing_hi/saved_quotes.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const seenKey = 'seen_own_request_quote_ids';

  setUp(QuoteFeed.clear);
  setUp(SavedQuotes.reset);
  setUp(PublishedRequestNotice.reset);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await ResonerImageHelper.load();
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'anon-key',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      httpClient: MockClient((request) async {
        final body = switch (request.url.pathSegments.last) {
          // 배너 광고가 끼어들지 않도록 5개 미만으로 둔다.
          'quotes' => [
            {'id': '10001', 'text_kr': '명언 1', 'resoner_kr': '저자 1'},
            {'id': '10002', 'text_kr': '명언 2', 'resoner_kr': '저자 2'},
            {'id': '10003', 'text_kr': '명언 3', 'resoner_kr': '저자 3'},
            {'id': 'req_16', 'text_kr': '내 명언', 'resoner_kr': '신청 저자'},
          ],
          // 17번은 아직 승인 대기 중이라 quotes에 없다.
          'request_quotes' => [
            {'id': 16},
            {'id': 17},
          ],
          _ => <Object>[],
        };
        // postgrest가 response.request를 필수로 읽으므로 요청을 함께 넣는다.
        return http.Response(
          jsonEncode(body),
          200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  // 메뉴를 옮겼다 돌아온 것처럼 전체 트리를 새로 만들어 명언을 다시 불러온다.
  Future<void> openHome(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: HomeScreen(onInterstitialRequested: () {}),
      ),
    );
    await settle(tester);
  }

  Future<void> openList(WidgetTester tester) async {
    await tester.tap(find.text('모든 명언 둘러보기'));
    await settle(tester);
  }

  bool isOwnQuoteFirst(WidgetTester tester) {
    final ownTop = tester.getTopLeft(find.text('내 명언')).dy;
    return [
      '명언 1',
      '명언 2',
      '명언 3',
    ].every((text) => ownTop < tester.getTopLeft(find.text(text)).dy);
  }

  final popup = find.text('신청한 명언이 추가 됐어요!');

  testWidgets('승인된 내 신청 명언은 홈에서 한 번 알리고 처음 여는 목록에서만 맨 위에 뜬다', (tester) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({seenKey: <String>[]});

    // 목록은 매번 섞이므로 여러 번 반복해도 처음 여는 목록에서는 항상 맨 위여야 한다.
    for (var i = 0; i < 10; i++) {
      SharedPreferences.setMockInitialValues({seenKey: <String>[]});
      await openHome(tester);
      expect(popup, findsOneWidget);
      await tester.tap(find.text('확인'));
      await settle(tester);
      expect(popup, findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(seenKey), ['req_16']);

      // 팝업만 닫고 다른 메뉴에 다녀와도 목록을 열기 전까지는 고정이 남아 있다.
      await openHome(tester);
      expect(popup, findsNothing);
      await openList(tester);
      expect(isOwnQuoteFirst(tester), isTrue);
    }

    // 한 번 연 뒤에는 고정이 풀려 다른 명언도 맨 위에 온다(20회 모두 맨 위일 확률은 1/4^20).
    var firstCount = 0;
    for (var i = 0; i < 20; i++) {
      await openHome(tester);
      expect(popup, findsNothing);
      await openList(tester);
      if (isOwnQuoteFirst(tester)) firstCount++;
    }
    expect(firstCount, lessThan(20));
  });

  const quotes = <Map<String, dynamic>>[
    {'id': '10001'},
    {'id': 'req_16'},
    {'id': 10002},
    {'id': null},
    {'id': 'req_20'},
  ];

  List<dynamic> idsOf(List<Map<String, dynamic>> list) =>
      list.map((quote) => quote['id']).toList();

  test('새로 승인된 신청 명언을 맨 앞에 두고 나머지 순서는 유지한다', () {
    expect(idsOf(pinQuotesToTop(quotes, {'req_20'})), [
      'req_20',
      '10001',
      'req_16',
      10002,
      null,
    ]);
  });

  test('여러 건이 한꺼번에 승인되면 모두 앞쪽에 둔다', () {
    expect(idsOf(pinQuotesToTop(quotes, {'req_20', 'req_16'})), [
      'req_16',
      'req_20',
      '10001',
      10002,
      null,
    ]);
  });

  test('새로 승인된 명언이 없으면 순서를 바꾸지 않는다', () {
    expect(idsOf(pinQuotesToTop(quotes, {})), idsOf(quotes));
  });
}

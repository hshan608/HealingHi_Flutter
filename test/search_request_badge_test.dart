import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/request_quote_requester.dart';
import 'package:healing_hi/resoner_image_helper.dart';
import 'package:healing_hi/search_page.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const ownLabel = '내가 신청한 명언';
  const nickname = '사랑스러운여행자1234';

  var requesterStatus = 200;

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
        final endpoint = request.url.pathSegments.last;
        Map<String, Object> quote(String id, String text) => {
          'id': id,
          'text_kr': text,
          'resoner_kr': '테스트 저자',
          'tag_kr': '테스트 주제',
        };
        final body = switch (endpoint) {
          'quotes' => [
            quote('req_17', '남의 문장'),
            quote('req_16', '나의 문장'),
            quote('10001', '일반 문장'),
          ],
          'request_quotes' => [
            {'id': 16},
          ],
          'get_quote_requesters' => [
            {'quote_id': 'req_16', 'nickname': '내닉네임'},
            {'quote_id': 'req_17', 'nickname': nickname},
          ],
          _ => <Object>[],
        };
        // postgrest가 response.request를 필수로 읽으므로 요청을 함께 넣는다.
        return http.Response(
          jsonEncode(body),
          endpoint == 'get_quote_requesters' ? requesterStatus : 200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });

  Future<void> search(
    WidgetTester tester, {
    required String tab,
    required String query,
  }) async {
    tester.view.physicalSize = const Size(411.4, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SearchScreen())),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text(tab));
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), query);
    await tester.pump(const Duration(seconds: 1));
  }

  /// [content] 문장이 들어 있는 명언 카드의 장식
  BoxDecoration cardOf(WidgetTester tester, String content) {
    final cards = tester.widgetList<Container>(
      find.ancestor(
        of: find.textContaining(content, findRichText: true).first,
        matching: find.byType(Container),
      ),
    );
    return cards
        .map((card) => card.decoration)
        .whereType<BoxDecoration>()
        .firstWhere((decoration) => decoration.border != null);
  }

  void expectBadges(WidgetTester tester) {
    expect(tester.takeException(), isNull);
    expect(find.text('내닉네임'), findsNothing);

    final own = tester.widget<Text>(find.text(ownLabel));
    expect(own.style!.color, const Color(0xFF538CD2));
    expect(
      cardOf(tester, '나의 문장').border,
      Border.all(color: RequestQuoteRequester.ownColor),
    );

    final other = tester.widget<Text>(find.text(nickname));
    expect(other.style!.color, const Color(0xFFA6A6A6));
    for (final content in ['남의 문장', '일반 문장']) {
      expect(
        cardOf(tester, content).border,
        isNot(Border.all(color: RequestQuoteRequester.ownColor)),
      );
    }
  }

  testWidgets('본문 검색 결과 카드에 신청 배지를 표시한다', (tester) async {
    requesterStatus = 200;
    await search(tester, tab: '본문', query: '문장');
    expectBadges(tester);
  });

  for (final (tab, item) in [('저자', '테스트 저자'), ('주제', '테스트 주제')]) {
    testWidgets('$tab 검색 팝업 카드에 신청 배지를 표시한다', (tester) async {
      requesterStatus = 200;
      await search(tester, tab: tab, query: '테스트');
      await tester.tap(find.text(item));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expectBadges(tester);
    });
  }

  testWidgets('닉네임 조회가 실패해도 검색 결과는 그대로 표시한다', (tester) async {
    requesterStatus = 500;
    await search(tester, tab: '본문', query: '문장');
    expect(
      find.textContaining('문장', findRichText: true),
      findsAtLeastNWidgets(3),
    );
    expect(find.text(ownLabel), findsOneWidget);
    expect(find.text(nickname), findsNothing);
  });
}

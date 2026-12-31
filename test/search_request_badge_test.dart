import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/quote_feed.dart';
import 'package:healing_hi/request_quote_requester.dart';
import 'package:healing_hi/resoner_image_helper.dart';
import 'package:healing_hi/saved_quotes.dart';
import 'package:healing_hi/search_page.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const ownNickname = '내닉네임';
  const nickname = '사랑스러운여행자1234';

  var requesterStatus = 200;

  setUp(QuoteFeed.clear);
  setUp(SavedQuotes.reset);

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
            {'quote_id': 'req_16', 'nickname': ownNickname},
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

  /// [content] 문장이 들어 있는 명언 카드(테두리가 있는 가장 가까운 Container)
  Finder cardOf(String content) => find
      .ancestor(
        of: find.textContaining(content, findRichText: true).first,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).border != null,
        ),
      )
      .first;

  /// [content] 카드에 겹쳐 그린 테두리(없으면 null)
  BoxBorder? overlayOf(WidgetTester tester, String content) {
    final card = tester.widget<Container>(cardOf(content));
    return (card.foregroundDecoration as BoxDecoration?)?.border;
  }

  void expectBadges(WidgetTester tester) {
    expect(tester.takeException(), isNull);

    // 내 신청은 홈과 같은 파란 문구와 좌우 테두리로 표시하고, 내 닉네임은 쓰지 않는다.
    expect(find.text(ownNickname), findsNothing);
    final own = tester.widget<Text>(find.text(RequestQuoteRequester.ownLabel));
    expect(own.style!.color, const Color(0xFF538CD2));
    expect(overlayOf(tester, '나의 문장'), RequestQuoteRequester.ownCardBorder);
    expect(overlayOf(tester, '남의 문장'), isNull);
    expect(overlayOf(tester, '일반 문장'), isNull);

    final other = tester.widget<Text>(find.text(nickname));
    expect(other.style!.color, const Color(0xFFA6A6A6));

    // 배지는 본문·저자명 오른쪽, 카드 안쪽에 놓인다.
    for (final (content, label) in [
      ('나의 문장', RequestQuoteRequester.ownLabel),
      ('남의 문장', nickname),
    ]) {
      final card = tester.getRect(cardOf(content));
      final badge = tester.getRect(find.text(label));
      expect(badge.left, greaterThan(card.center.dx));
      expect(badge.right, lessThanOrEqualTo(card.right - 16));
    }
  }

  testWidgets('본문 검색 결과 카드에 신청 배지를 표시한다', (tester) async {
    requesterStatus = 200;
    await search(tester, tab: '본문', query: '문장');
    expectBadges(tester);
    // 배지가 있어도 저자명은 잘리지 않는다.
    for (final author in tester.renderObjectList<RenderParagraph>(
      find.text('테스트 저자'),
    )) {
      expect(author.didExceedMaxLines, isFalse);
    }
  });

  testWidgets('저자 검색 팝업 카드에 신청 배지를 표시한다', (tester) async {
    requesterStatus = 200;
    await search(tester, tab: '저자', query: '테스트');
    await tester.tap(find.text('테스트 저자'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expectBadges(tester);
  });

  testWidgets('검색 기준은 저자와 본문 두 가지다', (tester) async {
    await search(tester, tab: '본문', query: '');
    expect(find.text('저자'), findsOneWidget);
    expect(find.text('본문'), findsOneWidget);
    expect(find.text('주제'), findsNothing);
    expect(find.text('저자, 본문, 어느 것을 찾고 싶으세요?'), findsOneWidget);
  });

  testWidgets('닉네임 조회가 실패해도 검색 결과는 그대로 표시한다', (tester) async {
    requesterStatus = 500;
    await search(tester, tab: '본문', query: '문장');
    expect(
      find.textContaining('문장', findRichText: true),
      findsAtLeastNWidgets(3),
    );
    expect(find.text(RequestQuoteRequester.ownLabel), findsOneWidget);
    expect(find.text(nickname), findsNothing);
  });
}

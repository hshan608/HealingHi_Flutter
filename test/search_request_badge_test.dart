import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
  const ownNickname = '내닉네임';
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

  /// 내 신청 카드의 좌우 파란 막대
  final ownBars = find.byWidgetPredicate(
    (widget) =>
        widget is DecoratedBox &&
        widget.decoration is BoxDecoration &&
        (widget.decoration as BoxDecoration).color ==
            RequestQuoteRequester.ownColor,
  );

  void expectBadges(WidgetTester tester) {
    expect(tester.takeException(), isNull);

    // 내 신청도 닉네임으로 표시하고 파란색과 좌우 막대로 구분한다.
    expect(find.text(RequestQuoteRequester.ownLabel), findsNothing);
    final own = tester.widget<Text>(find.text(ownNickname));
    expect(own.style!.color, const Color(0xFF538CD2));
    final ownCard = tester.getRect(cardOf('나의 문장'));
    expect(ownBars, findsNWidgets(2));
    final left = tester.getRect(ownBars.first);
    final right = tester.getRect(ownBars.last);
    expect(
      left,
      Rect.fromLTRB(
        ownCard.left - 2,
        ownCard.top + 1,
        ownCard.left + 12,
        ownCard.bottom - 1,
      ),
    );
    expect(
      right,
      Rect.fromLTRB(
        ownCard.right - 12,
        ownCard.top + 1,
        ownCard.right + 2,
        ownCard.bottom - 1,
      ),
    );

    final other = tester.widget<Text>(find.text(nickname));
    expect(other.style!.color, const Color(0xFFA6A6A6));

    // 배지는 본문·저자명 오른쪽, 카드 안쪽에 놓인다.
    for (final (content, label) in [
      ('나의 문장', ownNickname),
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
    // 내 닉네임을 모르면 홈과 같은 문구로 대신한다.
    expect(find.text(RequestQuoteRequester.ownLabel), findsOneWidget);
    expect(find.text(nickname), findsNothing);
  });
}

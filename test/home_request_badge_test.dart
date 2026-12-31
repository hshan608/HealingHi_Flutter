import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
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
  const ownBlue = Color(0xFF538CD2);
  const nicknameGrey = Color(0xFFA6A6A6);
  const longNickname = '서른글자까지지을수있는아주아주길고긴닉네임을가진사용자입니다';

  var requesterStatus = 200;

  setUp(QuoteFeed.clear);
  setUp(SavedQuotes.reset);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // 16번은 이미 안내한 신청이라 게시 안내 팝업이 뜨지 않는다.
    SharedPreferences.setMockInitialValues({
      'seen_own_request_quote_ids': ['req_16'],
    });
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
        final body = switch (endpoint) {
          // 배너 광고가 끼어들지 않도록 5개 미만으로 둔다.
          'quotes' => [
            {'id': '10001', 'text_kr': '일반 명언', 'resoner_kr': '저자 1'},
            {'id': 'req_16', 'text_kr': '내 명언', 'resoner_kr': '저자 2'},
            {'id': 'req_17', 'text_kr': '남의 명언', 'resoner_kr': '앙드레 지드'},
            {'id': 'req_18', 'text_kr': '긴 닉네임 명언', 'resoner_kr': '저자 4'},
          ],
          'request_quotes' => [
            {'id': 16},
          ],
          'get_quote_requesters' => [
            {'quote_id': 'req_16', 'nickname': '내닉네임'},
            {'quote_id': 'req_17', 'nickname': '사랑스러운여행자1234'},
            {'quote_id': 'req_18', 'nickname': longNickname},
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

  Future<void> openHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(411.4, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: QuoteListScreen(onBack: () {}, onInterstitialRequested: () {}),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  /// [content] 명언이 들어 있는 카드(가장 가까운 장식 Container)
  Finder cardOf(String content) => find
      .ancestor(
        of: find.text(content),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).color == Colors.white,
        ),
      )
      .first;

  bool hasBorder(WidgetTester tester, String content) =>
      (tester.widget<Container>(cardOf(content)).decoration! as BoxDecoration)
          .border !=
      null;

  Finder badgeIconIn(String content) => find.descendant(
    of: cardOf(content),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is SvgPicture &&
          widget.bytesLoader.toString().contains('figma_requested'),
    ),
  );

  testWidgets('다른 사람이 신청한 명언은 회색 배지에 닉네임을 표시한다', (tester) async {
    requesterStatus = 200;
    await openHome(tester);
    expect(tester.takeException(), isNull);

    // 내 신청: 파란 테두리와 기존 문구. 내 닉네임은 쓰지 않는다.
    final own = tester.widget<Text>(find.text('내가 신청한 명언'));
    expect(own.style!.color, ownBlue);
    expect(hasBorder(tester, '내 명언'), isTrue);
    expect(find.text('내닉네임'), findsNothing);
    expect(tester.widget<SvgPicture>(badgeIconIn('내 명언')).colorFilter, isNull);

    // 다른 사람의 신청: 테두리 없이 회색 아이콘과 닉네임
    final other = tester.widget<Text>(find.text('사랑스러운여행자1234'));
    expect(other.style!.color, nicknameGrey);
    expect(hasBorder(tester, '남의 명언'), isFalse);
    expect(
      tester.widget<SvgPicture>(badgeIconIn('남의 명언')).colorFilter,
      const ColorFilter.mode(Color(0xFFD2D2D2), BlendMode.srcIn),
    );

    // 배지가 있어도 저자명은 잘리지 않는다(테스트 글꼴 6자 = 120px).
    final author = tester.renderObject<RenderParagraph>(find.text('앙드레 지드'));
    expect(author.didExceedMaxLines, isFalse);

    // 일반 명언에는 배지가 없다.
    expect(badgeIconIn('일반 명언'), findsNothing);
    expect(hasBorder(tester, '일반 명언'), isFalse);
  });

  testWidgets('긴 닉네임도 한 줄로 카드 안에 들어간다', (tester) async {
    requesterStatus = 200;
    await openHome(tester);

    final nickname = tester.getRect(find.text(longNickname));
    final card = tester.getRect(cardOf('긴 닉네임 명언'));
    expect(nickname.right, lessThanOrEqualTo(card.right - 16));
    expect(nickname.height, lessThan(20));
    expect(tester.takeException(), isNull);
  });

  testWidgets('닉네임 조회가 실패해도 명언과 내 신청 배지는 그대로 표시한다', (tester) async {
    requesterStatus = 500;
    await openHome(tester);

    expect(find.text('일반 명언'), findsOneWidget);
    expect(find.text('남의 명언'), findsOneWidget);
    expect(find.text('내가 신청한 명언'), findsOneWidget);
    expect(badgeIconIn('남의 명언'), findsNothing);
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/installation_identity.dart';
import 'package:healing_hi/like_page.dart';
import 'package:healing_hi/request_quote_requester.dart';
import 'package:healing_hi/resoner_image_helper.dart';
import 'package:healing_hi/saved_quotes.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const nickname = '사랑스러운여행자1234';

  var requesterStatus = 200;

  setUp(SavedQuotes.reset);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'healing_hi_installation_id_v2': 'installation-id',
    });
    try {
      await InstallationIdentity.initialize();
    } catch (_) {
      // 테스트 환경에는 기기 정보 플러그인이 없다. 설치 ID는 이미 읽힌 상태다.
    }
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
          'quotes' => [
            {'id': '10001', 'text_kr': '일반 문장', 'resoner_kr': '저자'},
            {'id': 'req_16', 'text_kr': '나의 문장', 'resoner_kr': '저자'},
            {'id': 'req_17', 'text_kr': '남의 문장', 'resoner_kr': '저자'},
          ],
          'users' => [
            {'idx': 1},
          ],
          'users_quotes' => [
            {'quotes_id': '10001'},
            {'quotes_id': 'req_16'},
            {'quotes_id': 'req_17'},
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

  Future<void> openBookmarks(WidgetTester tester) async {
    tester.view.physicalSize = const Size(411.4, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: BookmarkScreen()));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  }

  /// [content] 문장이 들어 있는 카드의 테두리
  BoxBorder? borderOf(WidgetTester tester, String content) {
    final card = tester.widget<Container>(
      find
          .ancestor(
            of: find.text(content),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Container &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration! as BoxDecoration).color == Colors.white,
            ),
          )
          .first,
    );
    return (card.decoration! as BoxDecoration).border;
  }

  testWidgets('보관함 카드에 홈과 같은 신청 배지를 표시한다', (tester) async {
    requesterStatus = 200;
    await openBookmarks(tester);

    final own = tester.widget<Text>(find.text(RequestQuoteRequester.ownLabel));
    expect(own.style!.color, RequestQuoteRequester.ownColor);
    expect(find.text('내닉네임'), findsNothing);
    expect(borderOf(tester, '나의 문장'), RequestQuoteRequester.ownCardBorder);

    final other = tester.widget<Text>(find.text(nickname));
    expect(other.style!.color, const Color(0xFFA6A6A6));
    expect(borderOf(tester, '남의 문장'), isNull);
    expect(borderOf(tester, '일반 문장'), isNull);

    // 테두리 유무와 관계없이 본문 시작 위치가 같다.
    expect(
      tester.getTopLeft(find.text('나의 문장')).dx,
      tester.getTopLeft(find.text('일반 문장')).dx,
    );
  });

  testWidgets('닉네임 조회가 실패해도 보관한 명언은 그대로 표시한다', (tester) async {
    requesterStatus = 500;
    await openBookmarks(tester);

    for (final content in ['일반 문장', '나의 문장', '남의 문장']) {
      expect(find.text(content), findsOneWidget);
    }
    expect(find.text(RequestQuoteRequester.ownLabel), findsOneWidget);
    expect(find.text(nickname), findsNothing);
  });
}

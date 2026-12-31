import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/installation_identity.dart';
import 'package:healing_hi/like_page.dart';
import 'package:healing_hi/quote_share.dart';
import 'package:healing_hi/quote_feed.dart';
import 'package:healing_hi/quote_list_page.dart';
import 'package:healing_hi/resoner_image_helper.dart';
import 'package:healing_hi/saved_quotes.dart';
import 'package:healing_hi/search_page.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 이미 사진이 있는 저자는 신청 때 올린 사진보다 기존 사진을 우선한다.
void main() {
  const newAuthorPhoto = 'https://example.com/16.jpg';
  const knownAuthorPhoto = 'https://example.com/17.jpg';
  const gandhiAsset = 'assets/resoner/Gandhi.png';

  const official = {
    'id': '10001',
    'text_kr': '기존 문장',
    'resoner_kr': '마하트마 간디',
    'resoner_eng': 'Mahatma Gandhi',
    'imagefile': 'Gandhi',
  };
  // 신청으로 게시된 명언에는 영문명과 이미지 파일명이 없다.
  const requests = [
    {'id': 'req_16', 'text_kr': '새 저자 문장', 'resoner_kr': '새 저자'},
    {'id': 'req_17', 'text_kr': '간디 신청 문장', 'resoner_kr': '마하트마 간디'},
  ];

  setUp(QuoteFeed.clear);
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
        final query = request.url.queryParameters;
        final body = switch (request.url.pathSegments.last) {
          // 보관함은 보관한 명언만 받고, 기존 저자 정보는 따로 받는다.
          'quotes' when query.containsKey('id') => requests,
          'quotes' when query.containsKey('resoner_eng') => [official],
          'quotes' => [official, ...requests],
          'request_quote_images' => [
            {'request_quote_idx': 16, 'image_url': newAuthorPhoto},
            {'request_quote_idx': 17, 'image_url': knownAuthorPhoto},
          ],
          'users' => [
            {'idx': 1},
          ],
          'users_quotes' => [
            {'quotes_id': 'req_16'},
            {'quotes_id': 'req_17'},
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

  Future<void> open(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(411.4, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: screen)));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  Finder photo(String url) => find.byWidgetPredicate(
    (widget) =>
        widget is Image &&
        widget.image is NetworkImage &&
        (widget.image as NetworkImage).url == url,
  );
  final gandhi = find.byWidgetPredicate(
    (widget) =>
        widget is Image &&
        widget.image is AssetImage &&
        (widget.image as AssetImage).assetName == gandhiAsset,
  );

  testWidgets('명언 목록', (tester) async {
    await open(
      tester,
      QuoteListScreen(onBack: () {}, onInterstitialRequested: () {}),
    );
    expect(find.text('간디 신청 문장'), findsOneWidget);
    expect(gandhi, findsNWidgets(2));
    expect(photo(knownAuthorPhoto), findsNothing);
    expect(photo(newAuthorPhoto), findsOneWidget);
  });

  testWidgets('본문 검색 결과', (tester) async {
    await open(tester, const SearchScreen());
    await tester.tap(find.text('본문'));
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), '문장');
    await tester.pump(const Duration(seconds: 1));
    expect(gandhi, findsNWidgets(2));
    expect(photo(knownAuthorPhoto), findsNothing);
    expect(photo(newAuthorPhoto), findsOneWidget);
  });

  testWidgets('보관함', (tester) async {
    await open(tester, const BookmarkScreen());
    expect(find.text('간디 신청 문장'), findsOneWidget);
    expect(gandhi, findsOneWidget);
    expect(photo(knownAuthorPhoto), findsNothing);
    expect(photo(newAuthorPhoto), findsOneWidget);
  });

  test('공유 이미지', () {
    expect(
      QuoteShare.resolveAuthorImage(
        requestImageUrl: knownAuthorPhoto,
        imageFile: 'Gandhi',
        resonerEng: 'Mahatma Gandhi',
      ),
      const AssetImage(gandhiAsset),
    );
    expect(
      QuoteShare.resolveAuthorImage(requestImageUrl: newAuthorPhoto),
      const NetworkImage(newAuthorPhoto),
    );
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/resoner_image_helper.dart';
import 'package:healing_hi/search_page.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const requestImageUrl = 'https://example.com/16.jpg';
  const famousRequestImageUrl = 'https://example.com/17.jpg';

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
          'quotes' => [
            {'id': 'req_17', 'text_kr': '유명인 이름으로 신청', 'resoner_kr': '테스트 손자'},
            {'id': 'req_16', 'text_kr': '신청 명언', 'resoner_kr': '테스트 나르롱'},
            {
              'id': '10001',
              'text_kr': '기존 명언',
              'resoner_kr': '테스트 손자',
              'resoner_eng': 'Sun Tzu',
            },
          ],
          'request_quote_images' => [
            {'request_quote_idx': 16, 'image_url': requestImageUrl},
            {'request_quote_idx': 17, 'image_url': famousRequestImageUrl},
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

  Finder networkImage(String url) => find.byWidgetPredicate(
    (widget) =>
        widget is Image &&
        widget.image is NetworkImage &&
        (widget.image as NetworkImage).url == url,
  );

  testWidgets('저자 검색 목록과 팝업은 신청 사진을 쓰고 유명 저자는 내장 이미지를 유지한다', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SearchScreen())),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), '테스트');
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('테스트 나르롱'), findsOneWidget);
    expect(find.text('테스트 손자'), findsOneWidget);
    expect(networkImage(requestImageUrl), findsOneWidget);
    expect(networkImage(famousRequestImageUrl), findsNothing);

    await tester.tap(find.text('테스트 나르롱'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 목록의 아바타와 팝업 상단 아바타
    expect(networkImage(requestImageUrl), findsNWidgets(2));
  });
}

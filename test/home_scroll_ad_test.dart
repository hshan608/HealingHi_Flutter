import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/home_page.dart';
import 'package:healing_hi/resoner_image_helper.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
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
        final body = request.url.pathSegments.last == 'quotes'
            ? [
                for (var i = 1; i <= 110; i++)
                  {'id': '$i', 'text_kr': '명언 $i', 'resoner_kr': '저자 $i'},
              ]
            : <Object>[];
        return http.Response(
          jsonEncode(body),
          200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });

  testWidgets('홈 전면 광고는 명언 50개를 스크롤할 때마다 요청한다', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // 배너 광고는 테스트 환경(데스크톱)을 지원하지 않아 오류를 낸다. 이 오류만 무시하고
    // 빈 칸으로 그린다. 두 설정은 테스트 본문이 끝나기 전에 되돌려야 한다.
    final originalOnError = FlutterError.onError;
    final originalErrorBuilder = ErrorWidget.builder;
    FlutterError.onError = (details) {
      if (details.exception is! UnsupportedError) {
        originalOnError?.call(details);
      }
    };
    ErrorWidget.builder = (_) => const SizedBox.shrink();

    // 목록은 섞여 있으므로 순번 대신 지금까지 만들어진 서로 다른 카드 수를 센다.
    final seenCards = <String>{};
    final cardCountsAtAd = <int>[];
    var requestCount = 0;

    try {
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(onInterstitialRequested: () => requestCount++),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      final quoteText = RegExp(r'^명언 \d+$');
      for (var step = 0; step < 600 && seenCards.length < 110; step++) {
        final gesture = await tester.startGesture(const Offset(220, 600));
        // 첫 이동은 드래그 시작으로만 처리되어 목록이 움직이지 않는다.
        await gesture.moveBy(const Offset(0, -20));
        await gesture.moveBy(const Offset(0, -120));
        await tester.pump();

        for (final text in tester.widgetList<Text>(
          find.byType(Text, skipOffstage: false),
        )) {
          final data = text.data;
          if (data != null && quoteText.hasMatch(data)) seenCards.add(data);
        }
        while (cardCountsAtAd.length < requestCount) {
          cardCountsAtAd.add(seenCards.length);
        }

        await gesture.up();
        await tester.pump(const Duration(milliseconds: 500));
      }
    } finally {
      FlutterError.onError = originalOnError;
      ErrorWidget.builder = originalErrorBuilder;
    }

    expect(seenCards, hasLength(110));
    expect(cardCountsAtAd, [50, 100]);
  });
}

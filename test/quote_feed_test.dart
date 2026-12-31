import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/home_page.dart';
import 'package:healing_hi/quote_feed.dart';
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
  late int quoteRequests; // 명언 전체 목록을 서버에 요청한 횟수
  late int quoteCount; // 서버에 등록된 명언 수
  late int quoteStatus;
  late int nicknameStatus;
  late int popularityStatus;
  Completer<void>? quoteGate; // 응답을 늦춰 요청이 겹치는 상황을 만든다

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
        var status = 200;
        Object body = <Object>[];
        if (endpoint == 'quotes') {
          quoteRequests++;
          status = quoteStatus;
          body = [
            for (var i = 1; i <= quoteCount; i++)
              {'id': '$i', 'text_kr': '명언 $i', 'resoner_kr': '저자 $i'},
          ];
          await quoteGate?.future;
        } else if (endpoint == 'get_quote_requesters') {
          status = nicknameStatus;
        } else if (endpoint == 'get_quote_popularity') {
          status = popularityStatus;
          body = {
            'popular_quote_id': '1',
            'tag_likes': {'인생': 3},
          };
        }
        return http.Response(
          jsonEncode(status == 200 ? body : {'message': 'error'}),
          status,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });

  setUp(() {
    quoteRequests = 0;
    quoteCount = 3;
    quoteStatus = 200;
    nicknameStatus = 200;
    popularityStatus = 200;
    quoteGate = null;
    QuoteFeed.clear();
    SavedQuotes.reset();
    QuoteFeed.now = DateTime.now;
  });

  test('받은 목록을 다시 쓰고, 새로고침하면 다시 받는다', () async {
    final first = await QuoteFeed.load();
    expect(await QuoteFeed.load(), same(first));
    expect(quoteRequests, 1);

    quoteCount = 4;
    expect((await QuoteFeed.load(refresh: true)).quotes, hasLength(4));
    expect((await QuoteFeed.load()).quotes, hasLength(4));
    expect(quoteRequests, 2);
  });

  test('30분이 지나면 다시 받는다', () async {
    var now = DateTime(2026, 12, 31, 10);
    QuoteFeed.now = () => now;
    await QuoteFeed.load();

    now = DateTime(2026, 12, 31, 10, 29, 59);
    await QuoteFeed.load();
    expect(quoteRequests, 1);

    now = DateTime(2026, 12, 31, 10, 30);
    await QuoteFeed.load();
    expect(quoteRequests, 2);
  });

  test('두 화면이 동시에 요청해도 서버에는 한 번만 요청한다', () async {
    quoteGate = Completer();
    final requests = [QuoteFeed.load(), QuoteFeed.load()];
    quoteGate!.complete();
    final feeds = await Future.wait(requests);

    expect(feeds.first, same(feeds.last));
    expect(quoteRequests, 1);
  });

  test('받는 도중에 비우면 이전 결과를 저장하지 않는다', () async {
    quoteGate = Completer();
    final outdated = QuoteFeed.load();
    QuoteFeed.clear();
    quoteGate!.complete();
    await outdated;

    await QuoteFeed.load();
    expect(quoteRequests, 2);
  });

  test('부가 정보 조회에 실패한 목록은 저장하지 않는다', () async {
    nicknameStatus = 500;
    final feed = await QuoteFeed.load();
    expect(feed.quotes, hasLength(3));
    expect(feed.requesterNicknames, isNull);

    nicknameStatus = 200;
    expect((await QuoteFeed.load()).requesterNicknames, isEmpty);
    expect(quoteRequests, 2);
  });

  test('좋아요 집계에 실패해도 명언은 표시하고, 이전 집계로 채운다', () async {
    final first = await QuoteFeed.load();
    expect(first.popularity!.popularQuoteId, '1');
    expect(first.popularity!.tagLikes, {'인생': 3});

    popularityStatus = 500;
    final second = await QuoteFeed.load(refresh: true);
    expect(second.quotes, hasLength(3));
    expect(second.popularity, isNull);
    expect(second.fillMissingFrom(null).popularity, isNull);
    expect(second.fillMissingFrom(first).popularity, same(first.popularity));
  });

  testWidgets('응답이 없으면 15초 뒤 실패로 처리하고 다음에 다시 받는다', (tester) async {
    quoteGate = Completer();
    Object? error;
    unawaited(
      QuoteFeed.load().then<void>((_) {}, onError: (Object e) => error = e),
    );
    await tester.pump(const Duration(seconds: 14));
    expect(error, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(error, isA<TimeoutException>());

    quoteGate = null;
    QuoteFeed? feed;
    unawaited(QuoteFeed.load().then((value) => feed = value));
    await tester.pump(const Duration(seconds: 1));
    expect(feed?.quotes, hasLength(3));
    expect(quoteRequests, 2);
  });

  test('새로고침에 실패해도 저장된 목록은 남는다', () async {
    final first = await QuoteFeed.load();

    quoteStatus = 500;
    await expectLater(QuoteFeed.load(refresh: true), throwsA(anything));
    expect(await QuoteFeed.load(), same(first));
  });

  testWidgets('홈과 검색을 오가도 명언을 다시 받지 않고, 당기면 다시 받는다', (tester) async {
    Future<void> open(Widget screen) async {
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: Scaffold(body: screen),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    await open(HomeScreen(onInterstitialRequested: () {}));
    await open(const SearchScreen());
    await open(HomeScreen(onInterstitialRequested: () {}));
    expect(find.text('명언 1'), findsOneWidget);
    expect(quoteRequests, 1);

    // 키워드 버블이 계속 움직이므로 pumpAndSettle은 끝나지 않는다.
    await tester.fling(find.text('이번 주 인기 명언'), const Offset(0, 400), 1000);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(quoteRequests, 2);
  });
}

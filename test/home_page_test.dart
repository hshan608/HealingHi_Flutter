import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/card_actions.dart';
import 'package:healing_hi/home_page.dart';
import 'package:healing_hi/keyword_bubbles.dart';
import 'package:healing_hi/published_request_notice.dart';
import 'package:healing_hi/quote_feed.dart';
import 'package:healing_hi/quote_list_page.dart';
import 'package:healing_hi/resoner_image_helper.dart';
import 'package:healing_hi/saved_quotes.dart';
import 'package:healing_hi/tab_pager.dart';
import 'package:healing_hi/tutorial.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late String? popularId;
  late int popularityStatus;
  late int quoteStatus;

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
        final body = switch (endpoint) {
          'quotes' => [
            for (final (id, tag) in const [
              ('1', '인생'),
              ('2', '사랑'),
              ('3', '사랑'),
              ('4', '유머'),
            ])
              {
                'id': id,
                'text_kr': '명언 $id',
                'resoner_kr': '저자 $id',
                'tag_kr': tag,
              },
          ],
          'get_quote_popularity' => {
            'popular_quote_id': popularId,
            'tag_likes': {'사랑': 2},
          },
          _ => <Object>[],
        };
        final status = switch (endpoint) {
          'quotes' => quoteStatus,
          'get_quote_popularity' => popularityStatus,
          _ => 200,
        };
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
    popularId = '3';
    popularityStatus = 200;
    quoteStatus = 200;
    HomeScreen.now = DateTime.now;
    QuoteFeed.clear();
    SavedQuotes.reset();
    PublishedRequestNotice.reset();
  });

  // 키워드 버블이 계속 움직이므로 pumpAndSettle은 끝나지 않는다.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> openHome(
    WidgetTester tester, {
    Size size = const Size(440, 956),
    bool isTutorialActive = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          onInterstitialRequested: () {},
          isTutorialActive: isTutorialActive,
        ),
      ),
    );
    await settle(tester);
  }

  // 목록이 열려 있는 동안 홈은 화면 밖(Offstage)에 남아 있어 기본 검색에 잡히지 않는다.
  final homeTitle = find.text('오늘은 어떤 이야기가 필요하신가요?');
  final listTitle = find.text('마음에 머무는 한마디를 만나보세요.');

  List<String> listedQuotes(WidgetTester tester) => [
    for (final text in tester.widgetList<Text>(find.textContaining('명언 ')))
      if (RegExp(r'^명언 \d$').hasMatch(text.data ?? '')) text.data!,
  ]..sort();

  testWidgets('좋아요가 가장 많은 명언과 명언이 있는 키워드를 보여준다', (tester) async {
    await openHome(tester);
    expect(find.text('이번 주 인기 명언'), findsOneWidget);
    expect(listedQuotes(tester), ['명언 3']);
    for (final tag in ['인생', '사랑', '유머']) {
      expect(find.text('#$tag'), findsOneWidget);
    }
    expect(find.text('#개인'), findsNothing, reason: '명언이 없는 키워드는 숨긴다');
    expect(tester.widget<KeywordBubbles>(find.byType(KeywordBubbles)).likes, {
      '사랑': 2,
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('시안(440×956)과 같은 위치에 놓인다', (tester) async {
    await openHome(tester);
    final card = tester.getRect(find.byKey(TutorialTargets.homeCard));
    // 시안의 본문은 두 줄(54)이고 이 명언은 한 줄(27)이라 높이가 27 작다.
    expect(card, const Rect.fromLTWH(24, 168, 392, 211 - 27));

    Offset fromCard(Offset center) => center - card.bottomRight;
    // 시안: 하트 중심 (333.5, 343.5), 공유 중심 (382, 343.5), 카드 우하단 (416, 379)
    final heart = tester.getCenter(find.byType(SavedHeartButton));
    final share = tester.getCenter(find.byType(IconButton));
    expect(fromCard(heart), const Offset(-82.5, -35.5));
    expect(fromCard(share), const Offset(-34, -35.5));

    final map = tester.getRect(find.byType(KeywordBubbles));
    expect(map.left, 24);
    expect(map.size, const Size(392, 316));
    expect(map.top - card.bottom, 28 + 29 + 12);
    final button = tester.getRect(
      find.ancestor(
        of: find.text('모든 명언 둘러보기'),
        matching: find.byType(InkWell),
      ),
    );
    expect(button.top - map.bottom, 12);
    expect(button.size, const Size(392, 52));
  });

  testWidgets('좋아요가 없거나 집계에 실패하면 날짜마다 바뀌는 오늘의 명언을 보여준다', (tester) async {
    popularId = null;
    final shown = <String>{};
    for (var day = 1; day <= 4; day++) {
      HomeScreen.now = () => DateTime(2027, 1, day, 9);
      await tester.pumpWidget(const SizedBox());
      await openHome(tester);
      expect(find.text('오늘의 명언'), findsOneWidget);
      expect(find.text('이번 주 인기 명언'), findsNothing);
      shown.addAll(listedQuotes(tester));
    }
    expect(shown, hasLength(4));

    popularityStatus = 500;
    QuoteFeed.clear();
    await tester.pumpWidget(const SizedBox());
    await openHome(tester);
    expect(find.text('오늘의 명언'), findsOneWidget);
  });

  testWidgets('버블을 누르면 그 키워드의 명언만, 버튼을 누르면 모든 명언을 보여준다', (tester) async {
    await openHome(tester);
    await tester.tap(find.text('#사랑'));
    await settle(tester);
    expect(listTitle, findsOneWidget);
    expect(homeTitle, findsNothing);
    expect(listedQuotes(tester), ['명언 2', '명언 3']);

    // 목록 안에서 키워드를 바꾼다.
    await tester.tap(find.text('#유머'));
    await settle(tester);
    expect(listedQuotes(tester), ['명언 4']);
    await tester.tap(find.text('전체'));
    await settle(tester);
    expect(listedQuotes(tester), ['명언 1', '명언 2', '명언 3', '명언 4']);

    await tester.tap(find.bySemanticsLabel('뒤로 가기'));
    await settle(tester);
    expect(homeTitle, findsOneWidget);
    expect(listTitle, findsNothing);

    await tester.tap(find.text('모든 명언 둘러보기'));
    await settle(tester);
    expect(listedQuotes(tester), hasLength(4));
  });

  testWidgets('목록에서 뒤로 가기를 하면 앱을 닫지 않고 홈으로 돌아온다', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = PageController();
    addTearDown(controller.dispose);
    final settled = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TabPager(
            controller: controller,
            onTabChanged: (_) {},
            onTabSettled: (index, {required byBack}) => settled.add(index),
            children: [
              HomeScreen(onInterstitialRequested: () {}),
              const Text('검색 화면'),
            ],
          ),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('모든 명언 둘러보기'));
    await settle(tester);
    expect(listTitle, findsOneWidget);

    expect(await tester.binding.handlePopRoute(), isTrue);
    await settle(tester);
    expect(homeTitle, findsOneWidget);
    expect(settled, isEmpty, reason: '탭 전환으로 세지 않는다');
    // 홈에서는 뒤로 가기가 앱을 닫는 기본 동작으로 넘어간다.
    expect(await tester.binding.handlePopRoute(), isFalse);

    // 목록을 연 채 다른 메뉴에 다녀오면 홈부터 보인다.
    await tester.tap(find.text('모든 명언 둘러보기'));
    await settle(tester);
    controller.jumpToPage(1);
    await settle(tester);
    controller.jumpToPage(0);
    await settle(tester);
    expect(homeTitle, findsOneWidget);
    expect(listTitle, findsNothing);
  });

  testWidgets('튜토리얼이 뜨면 열려 있던 목록을 닫는다', (tester) async {
    await openHome(tester);
    await tester.tap(find.text('모든 명언 둘러보기'));
    await settle(tester);
    expect(listTitle, findsOneWidget);

    await openHome(tester, isTutorialActive: true);
    expect(homeTitle, findsOneWidget);
    expect(listTitle, findsNothing);
  });

  testWidgets('작은 화면에서도 넘치지 않고 버튼까지 스크롤된다', (tester) async {
    await openHome(tester, size: const Size(411.4, 560));
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('모든 명언 둘러보기'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('모든 명언 둘러보기'));
    await settle(tester);
    expect(listTitle, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('명언을 받지 못하면 안내하고, 당기면 다시 받는다', (tester) async {
    quoteStatus = 500;
    await openHome(tester);
    final guide = find.textContaining('화면을 아래로 당겨 다시 시도해 주세요.');
    expect(guide, findsOneWidget);

    quoteStatus = 200;
    await tester.fling(guide, const Offset(0, 400), 1000);
    await settle(tester);
    await settle(tester);
    expect(guide, findsNothing);
    expect(find.text('이번 주 인기 명언'), findsOneWidget);
  });

  testWidgets('태그 버튼은 시안과 같은 위치에 한 줄에 네 개씩 놓인다', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final selected = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: QuoteTagFilter(
            tags: const ['인생', '우정', '사랑', '경영', '학업', '유머'],
            selectedTag: null,
            onSelected: selected.add,
          ),
        ),
      ),
    );
    Rect button(String label) => tester.getRect(
      find.descendant(
        of: find.ancestor(
          of: find.text(label),
          matching: find.byType(GestureDetector),
        ),
        matching: find.byType(DecoratedBox),
      ),
    );
    // 시안의 태그 영역은 y 104에서 시작하고 버튼은 y 114, 158에 있다.
    expect(button('전체'), const Rect.fromLTWH(27, 10, 90.5, 36));
    expect(button('#사랑').left, closeTo(322.5, 0.01));
    expect(button('#경영'), const Rect.fromLTWH(27, 54, 90.5, 36));
    expect(tester.getSize(find.byType(QuoteTagFilter)).height, 101);

    // 버튼 위아래 여백을 눌러도 선택된다.
    await tester.tapAt(button('#유머').bottomCenter + const Offset(0, 3));
    await tester.tapAt(button('전체').center);
    expect(selected, ['유머', null]);
  });
}

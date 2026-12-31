import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/card_actions.dart';
import 'package:healing_hi/card_heart_icon.dart';
import 'package:healing_hi/installation_identity.dart';
import 'package:healing_hi/like_page.dart';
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
  late Set<String> server; // 서버에 저장된 보관 목록
  late List<String> writes; // 서버에 도착한 저장·삭제 순서
  late Set<int> failingWrites; // 실패시킬 저장 순번(0부터)
  late bool hasUser;
  late bool isOffline; // 사용자 조회가 네트워크 오류로 실패하는 상황
  Completer<void>? writeGate; // 저장 응답을 늦춘다

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await InstallationIdentity.initialize();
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
        var status = 200;
        Object body = <Object>[];
        final endpoint = request.url.pathSegments.last;
        if (endpoint == 'quotes') {
          body = [
            {'id': '1', 'text_kr': '명언 1', 'resoner_kr': '저자 1'},
            {'id': '2', 'text_kr': '명언 2', 'resoner_kr': '저자 2'},
          ];
        } else if (endpoint == 'users') {
          if (isOffline) throw http.ClientException('offline', request.url);
          body = [
            if (hasUser) {'idx': 1},
          ];
        } else if (endpoint == 'users_quotes' && request.method == 'GET') {
          body = [
            for (final id in server) {'quotes_id': id},
          ];
        } else if (endpoint == 'users_quotes') {
          final isSave = request.method == 'POST';
          final id = isSave
              ? (jsonDecode(request.body) as Map)['quotes_id'].toString()
              : request.url.queryParameters['quotes_id']!.substring(3);
          final order = writes.length;
          writes.add('${isSave ? '저장' : '삭제'} $id');
          await writeGate?.future;
          if (failingWrites.contains(order)) {
            status = 500;
            body = {'message': 'error'};
          } else {
            isSave ? server.add(id) : server.remove(id);
          }
        }
        return http.Response(
          jsonEncode(body),
          status,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });

  setUp(() {
    server = {};
    writes = [];
    failingWrites = {};
    hasUser = true;
    isOffline = false;
    writeGate = null;
    QuoteFeed.clear();
    SavedQuotes.reset();
  });

  Future<void> openHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(411.4, 914);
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

  Finder heartOf(String quoteId) => find.byWidgetPredicate(
    (widget) => widget is SavedHeartButton && widget.quoteId == quoteId,
  );
  bool isActive(WidgetTester tester, String quoteId) => tester
      .widget<CardHeartIcon>(
        find.descendant(
          of: heartOf(quoteId),
          matching: find.byType(CardHeartIcon),
        ),
      )
      .isLiked;

  testWidgets('하트는 서버 응답과 두 번 탭 판정을 기다리지 않고 바로 바뀐다', (tester) async {
    await openHome(tester);
    writeGate = Completer();

    await tester.tap(heartOf('1'));
    await tester.pump();
    expect(isActive(tester, '1'), isTrue);
    expect(find.text('보관함에 저장되었습니다.'), findsNothing);

    // 저장이 끝나기 전에 누른 다른 하트도 빠짐없이 저장된다.
    await tester.tap(heartOf('2'));
    await tester.pump();
    expect(isActive(tester, '2'), isTrue);

    writeGate!.complete();
    await tester.pump(const Duration(seconds: 1));
    expect(server, {'1', '2'});
    expect(find.text('보관함에 저장되었습니다.'), findsOneWidget);
  });

  testWidgets('애니메이션이 끝나기 전에 다시 눌러도 바로 해제된다', (tester) async {
    await openHome(tester);
    await tester.tap(heartOf('1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(heartOf('1'));
    await tester.pump();
    expect(isActive(tester, '1'), isFalse);

    await tester.pump(const Duration(seconds: 1));
    expect(writes, ['저장 1', '삭제 1']);
    expect(server, isEmpty);
  });

  testWidgets('저장에 실패하면 하트를 되돌리고 안내한다', (tester) async {
    await openHome(tester);
    failingWrites = {0};
    writeGate = Completer();

    await tester.tap(heartOf('1'));
    await tester.pump();
    expect(isActive(tester, '1'), isTrue);

    writeGate!.complete();
    await tester.pump(const Duration(seconds: 1));
    expect(isActive(tester, '1'), isFalse);
    expect(find.textContaining('저장하지 못했습니다'), findsOneWidget);
  });

  testWidgets('네트워크 오류 안내에 설치 ID를 노출하지 않는다', (tester) async {
    isOffline = true;
    await openHome(tester);
    await tester.tap(heartOf('1'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('저장하지 못했습니다'), findsOneWidget);

    expect(find.textContaining(InstallationIdentity.id), findsNothing);

    // 앞의 안내가 남아 있지 않도록 앱을 새로 띄운다.
    await tester.pumpWidget(
      MaterialApp(key: UniqueKey(), home: const BookmarkScreen()),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('보관함을 불러오지 못했습니다'), findsOneWidget);
    expect(find.textContaining(InstallationIdentity.id), findsNothing);
  });

  testWidgets('사용자 정보가 없으면 하트를 되돌리고 안내한다', (tester) async {
    hasUser = false;
    await openHome(tester);
    await tester.tap(heartOf('1'));
    await tester.pump(const Duration(seconds: 1));
    expect(isActive(tester, '1'), isFalse);
    expect(find.textContaining('사용자 정보를 불러오지 못했습니다'), findsOneWidget);
  });

  testWidgets('아이콘 바깥의 넓어진 영역을 눌러도 반응하고 아이콘 위치는 그대로다', (tester) async {
    var shareCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: CardActions(
              heart: const SavedHeartButton(quoteId: '1'),
              shareTooltip: '공유하기',
              onShare: () => shareCount++,
            ),
          ),
        ),
      ),
    );
    final icons = find.byType(SvgPicture);
    final heart = tester.getRect(icons.first);
    final share = tester.getRect(icons.last);

    // Figma Action Group: 하트 23×19 → 간격 70 → 공유 18×20 → 오른쪽 여백 19
    expect(heart.size, const Size(23, 19));
    expect(share.size, const Size(18, 20));
    expect(share.left - heart.right, 70);
    expect(tester.getRect(find.byType(CardActions)).right - share.right, 19);
    expect(heart.center.dy, share.center.dy);

    await tester.tapAt(share.center + const Offset(-26, 22));
    await tester.tapAt(share.center + const Offset(17, -22));
    expect(shareCount, 2);

    await tester.tapAt(heart.center + const Offset(26, 22));
    await tester.pump(const Duration(seconds: 1));
    expect(server, {'1'});
    await tester.tapAt(heart.center + const Offset(-15, -22));
    await tester.pump(const Duration(seconds: 1));
    expect(server, isEmpty);
  });

  testWidgets('본문을 두 번 탭하면 복사하는 기능은 그대로다', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await openHome(tester);
    await tester.tap(find.text('명언 1'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('명언 1'));
    await tester.pump(const Duration(seconds: 1));
    expect(copied, contains('명언 1'));
    expect(find.text('클립보드에 복사되었습니다!'), findsOneWidget);
  });

  test('같은 하트를 연달아 누르면 누른 순서대로 저장해 마지막 상태가 남는다', () async {
    final saved = SavedQuotes.instance;
    await saved.load();
    await Future.wait([
      saved.setSaved('1', true),
      saved.setSaved('1', false),
      saved.setSaved('1', true),
    ]);
    expect(writes, ['저장 1', '삭제 1', '저장 1']);
    expect(server, {'1'});
    expect(saved.contains('1'), isTrue);
  });

  test('마지막 저장만 실패하면 서버에 남은 상태로 되돌린다', () async {
    final saved = SavedQuotes.instance;
    await saved.load();
    failingWrites = {1};
    final first = saved.setSaved('1', true);
    final second = saved.setSaved('1', false);
    await first;
    await expectLater(second, throwsA(isA<PostgrestException>()));
    expect(server, {'1'});
    expect(saved.contains('1'), isTrue);
  });

  test('앞선 저장이 실패해도 뒤에 누른 상태를 유지한다', () async {
    final saved = SavedQuotes.instance;
    await saved.load();
    failingWrites = {0};
    final first = saved.setSaved('1', true);
    final second = saved.setSaved('1', false);
    final third = saved.setSaved('1', true);
    await expectLater(first, throwsA(isA<PostgrestException>()));
    await second;
    await third;
    expect(server, {'1'});
    expect(saved.contains('1'), isTrue);
  });

  test('목록을 받는 동안 누른 하트를 조회 결과로 덮지 않는다', () async {
    server = {'1', '2'};
    final saved = SavedQuotes.instance;
    final loading = saved.load();
    final removing = saved.setSaved('1', false);
    final adding = saved.setSaved('3', true);
    await Future.wait([loading, removing, adding]);
    expect(saved.ids.toSet(), {'2', '3'});
    expect(server, {'2', '3'});
  });
}

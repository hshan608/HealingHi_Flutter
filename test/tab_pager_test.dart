import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/tab_pager.dart';

void main() {
  late PageController controller;
  late List<int> changed;
  late List<int> settled;
  late List<int> settledByBack;
  late List<String> created;
  late List<String> disposed;

  setUp(() {
    controller = PageController();
    changed = [];
    settled = [];
    settledByBack = [];
    created = [];
    disposed = [];
  });

  tearDown(() => controller.dispose());

  Future<void> pumpPager(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Widget screen(String name, Widget child) => _Screen(
      name: name,
      onCreated: created.add,
      onDisposed: disposed.add,
      child: child,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TabPager(
            controller: controller,
            onTabChanged: changed.add,
            onTabSettled: (index, {required byBack}) =>
                (byBack ? settledByBack : settled).add(index),
            children: [
              screen(
                '홈',
                ListView.builder(
                  itemBuilder: (_, index) =>
                      SizedBox(height: 100, child: Text('명언 $index')),
                ),
              ),
              screen('검색', const Center(child: TextField())),
              screen('보관함', const SizedBox.expand()),
              screen('설정', const SizedBox.expand()),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('좌우로 넘기면 옆 메뉴로 이동하고 벗어난 화면은 버린다', (tester) async {
    await pumpPager(tester);

    await tester.fling(find.byType(PageView), const Offset(-200, 0), 1000);
    await tester.pumpAndSettle();
    expect(controller.page, 1);
    expect(settled, [1]);
    expect(disposed, ['홈']);

    // 입력창 위의 좌우 끌기는 커서 이동에 쓰이므로 입력창 바깥에서 넘긴다.
    await tester.flingFrom(const Offset(100, 700), const Offset(200, 0), 1000);
    await tester.pumpAndSettle();
    expect(controller.page, 0);
    expect(settled, [1, 0]);
    expect(created, ['홈', '검색', '홈']); // 돌아오면 새로 만들어 최신 내용을 불러온다
  });

  testWidgets('첫 메뉴와 마지막 메뉴에서는 바깥쪽으로 넘어가지 않는다', (tester) async {
    await pumpPager(tester);

    await tester.fling(find.byType(PageView), const Offset(200, 0), 1000);
    await tester.pumpAndSettle();
    expect(controller.page, 0);

    controller.jumpToPage(3);
    await tester.pumpAndSettle();
    await tester.fling(find.byType(PageView), const Offset(-200, 0), 1000);
    await tester.pumpAndSettle();
    expect(controller.page, 3);
    expect(settled, [3]);
  });

  testWidgets('절반을 넘겼다가 되돌아오면 이동으로 치지 않는다', (tester) async {
    await pumpPager(tester);

    final gesture = await tester.startGesture(const Offset(350, 400));
    await gesture.moveBy(const Offset(-30, 0));
    await gesture.moveBy(const Offset(-270, 0));
    await tester.pump();
    expect(changed, [1]);
    expect(settled, isEmpty); // 끄는 도중에는 확정하지 않는다

    await gesture.moveBy(const Offset(260, 0));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.page, 0);
    expect(changed, [1, 0]);
    expect(settled, isEmpty);
    expect(disposed, ['검색']);
  });

  testWidgets('넘어가는 도중에 붙잡아도 완전히 멈춘 뒤에 한 번만 확정한다', (tester) async {
    await pumpPager(tester);

    await tester.fling(find.byType(PageView), const Offset(-200, 0), 1000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final gesture = await tester.startGesture(const Offset(200, 400));
    await tester.pump();
    expect(controller.page, isNot(controller.page!.roundToDouble()));
    expect(settled, isEmpty);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.page, 1);
    expect(settled, [1]);
  });

  testWidgets('목록을 위아래로 스크롤해도 메뉴가 바뀌지 않는다', (tester) async {
    await pumpPager(tester);

    await tester.fling(find.byType(ListView), const Offset(-40, -300), 1000);
    await tester.pumpAndSettle();
    expect(find.text('명언 0'), findsNothing);
    expect(controller.page, 0);
    expect(changed, isEmpty);
    expect(settled, isEmpty);
  });

  testWidgets('메뉴를 눌러 이동하면 중간 화면을 만들지 않고 한 번만 확정한다', (tester) async {
    await pumpPager(tester);

    controller.jumpToPage(3);
    await tester.pumpAndSettle();
    expect(created, ['홈', '설정']);
    expect(settled, [3]);

    controller.jumpToPage(3);
    await tester.pumpAndSettle();
    expect(settled, [3]);
  });

  testWidgets('입력 중이던 화면을 벗어나면 키보드를 닫고 화면을 버린다', (tester) async {
    await pumpPager(tester);
    controller.jumpToPage(1);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.flingFrom(const Offset(300, 700), const Offset(-200, 0), 1000);
    await tester.pumpAndSettle();
    expect(settled, [1, 2]);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(disposed, ['홈', '검색']);
  });

  group('뒤로 가기', () {
    late int exitCount;

    // 실제 기기의 뒤로 가기와 같은 경로다. 처리할 화면이 없으면 앱을 닫는다.
    Future<void> pressBack(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    void recordExit(WidgetTester tester) {
      exitCount = 0;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemNavigator.pop') exitCount++;
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
    }

    testWidgets('다른 메뉴에서는 첫 화면으로 가고 첫 화면에서만 앱을 닫는다', (tester) async {
      recordExit(tester);
      await pumpPager(tester);

      for (final index in [1, 2, 3]) {
        controller.jumpToPage(index);
        await tester.pumpAndSettle();
        await pressBack(tester);
        expect(controller.page, 0);
        expect(exitCount, 0);
      }
      expect(settled, [1, 2, 3]);
      expect(settledByBack, [0, 0, 0]); // 뒤로 가기로 온 것은 따로 알린다

      await pressBack(tester);
      expect(exitCount, 1);
    });

    testWidgets('뒤로 가기 다음의 메뉴 이동은 뒤로 가기로 알리지 않는다', (tester) async {
      recordExit(tester);
      await pumpPager(tester);
      controller.jumpToPage(2);
      await tester.pumpAndSettle();
      await pressBack(tester);

      await tester.fling(find.byType(PageView), const Offset(-200, 0), 1000);
      await tester.pumpAndSettle();
      expect(settled, [2, 1]);
      expect(settledByBack, [0]);
    });

    testWidgets('팝업이 떠 있으면 팝업만 닫고 메뉴는 그대로 둔다', (tester) async {
      recordExit(tester);
      await pumpPager(tester);
      controller.jumpToPage(2);
      await tester.pumpAndSettle();

      showDialog<void>(
        context: tester.element(find.byType(PageView)),
        builder: (_) => const AlertDialog(title: Text('팝업')),
      );
      await tester.pumpAndSettle();
      await pressBack(tester);
      expect(find.text('팝업'), findsNothing);
      expect(controller.page, 2);
      expect(settledByBack, isEmpty);
      expect(exitCount, 0);
    });
  });
}

class _Screen extends StatefulWidget {
  const _Screen({
    required this.name,
    required this.onCreated,
    required this.onDisposed,
    required this.child,
  });

  final String name;
  final ValueChanged<String> onCreated;
  final ValueChanged<String> onDisposed;
  final Widget child;

  @override
  State<_Screen> createState() => _ScreenState();
}

class _ScreenState extends State<_Screen> {
  @override
  void initState() {
    super.initState();
    widget.onCreated(widget.name);
  }

  @override
  void dispose() {
    widget.onDisposed(widget.name);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

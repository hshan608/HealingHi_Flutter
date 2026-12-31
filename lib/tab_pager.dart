import 'package:flutter/material.dart';

/// 이동이 끝난 탭을 알린다. [byBack]은 뒤로 가기로 첫 화면에 돌아온 경우다.
typedef TabSettledCallback = void Function(int index, {required bool byBack});

/// 하단 메뉴의 화면들을 좌우 스와이프로 넘기는 페이저.
///
/// 화면은 보일 때 새로 만들고 벗어나면 버린다. 스와이프하는 동안에만 옆 화면이
/// 함께 존재하며, 넘기지 않고 되돌아오면 옆 화면은 바로 버려진다.
///
/// 첫 화면이 아닌 곳에서 뒤로 가기를 하면 앱을 닫지 않고 첫 화면으로 이동한다.
/// 안드로이드는 화면 가장자리에서 시작한 스와이프를 뒤로 가기로 처리하므로, 메뉴를
/// 넘기려다 앱이 닫히는 일을 막는다.
class TabPager extends StatefulWidget {
  const TabPager({
    super.key,
    required this.controller,
    required this.onTabChanged,
    required this.onTabSettled,
    required this.children,
  });

  /// 하단 메뉴를 누르면 [PageController.jumpToPage]로 스와이프와 같은 경로를 탄다.
  final PageController controller;

  /// 화면이 절반 넘게 넘어간 순간 호출된다. 손가락을 떼기 전에도 불리고, 되돌리면
  /// 다시 불리므로 하단 메뉴 강조처럼 가벼운 표시에만 쓴다.
  final ValueChanged<int> onTabChanged;

  /// 다른 화면으로 넘어가 완전히 멈췄을 때 한 번 호출된다. 원래 화면으로 되돌아온
  /// 경우에는 호출하지 않는다. 탭 전환 횟수·튜토리얼처럼 확정된 이동에만 반응해야
  /// 하는 처리에 쓴다.
  final TabSettledCallback onTabSettled;

  final List<Widget> children;

  @override
  State<TabPager> createState() => _TabPagerState();
}

class _TabPagerState extends State<TabPager> {
  late int _currentIndex = widget.controller.initialPage;
  late int _settledIndex = widget.controller.initialPage;
  bool _isHandlingBack = false;

  void _handlePageChanged(int index) {
    // 포커스가 남은 입력창은 화면을 벗어나도 유지되어(EditableText의 keep-alive)
    // 키보드가 계속 떠 있고 화면도 버려지지 않는다.
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _currentIndex = index);
    widget.onTabChanged(index);
  }

  void _handlePop(bool didPop, Object? result) {
    if (didPop) return;
    // jumpToPage는 이동 완료 알림까지 바로 보내므로 그동안만 표시해 둔다.
    _isHandlingBack = true;
    widget.controller.jumpToPage(0);
    _isHandlingBack = false;
  }

  bool _handleScrollEnd(ScrollEndNotification notification) {
    // 화면 안쪽 목록의 스크롤은 무시한다.
    if (notification.depth != 0) return false;

    final page = (notification.metrics as PageMetrics).page!;
    final index = page.round();
    // 넘어가는 도중에 손가락으로 붙잡아 멈춘 상태는 이동이 끝난 것이 아니다.
    if ((page - index).abs() > 0.001 || index == _settledIndex) return false;

    _settledIndex = index;
    widget.onTabSettled(index, byBack: _isHandlingBack);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: _currentIndex == 0,
      onPopInvokedWithResult: _handlePop,
      child: NotificationListener<ScrollEndNotification>(
        onNotification: _handleScrollEnd,
        child: PageView(
          controller: widget.controller,
          onPageChanged: _handlePageChanged,
          children: widget.children,
        ),
      ),
    );
  }
}

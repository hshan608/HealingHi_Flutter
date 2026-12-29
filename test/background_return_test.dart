import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/background_return.dart';

void main() {
  const leave = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  // Flutter는 돌아올 때도 hidden과 inactive를 거쳐 resumed가 된다.
  const comeBack = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  late BackgroundReturn backgroundReturn;
  setUp(() => backgroundReturn = BackgroundReturn());

  int countReturns(
    List<AppLifecycleState> states, {
    bool isAdShowing = false,
  }) => states
      .where(
        (state) => backgroundReturn.didReturn(state, isAdShowing: isAdShowing),
      )
      .length;

  test('다른 앱에 갔다가 돌아오면 한 번만 복귀로 판정한다', () {
    expect(countReturns(leave), 0);
    expect(countReturns(comeBack), 1);
    expect(countReturns([AppLifecycleState.resumed]), 0);
  });

  test('알림창처럼 잠깐 비활성화된 것은 복귀가 아니다', () {
    expect(
      countReturns([AppLifecycleState.inactive, AppLifecycleState.resumed]),
      0,
    );
  });

  test('사진을 고르고 돌아오면 복귀로 판정하지 않는다', () async {
    final picker = Completer<void>();
    final picking = BackgroundReturn.ignoreDuring(() => picker.future);

    // 사진 선택 화면과 자르기 화면이 이어서 열린다.
    expect(countReturns([...leave, ...comeBack, ...leave]), 0);

    // 결과가 먼저 전달되고 생명주기 변화가 나중에 오는 경우도 막아야 한다.
    picker.complete();
    await picking;
    expect(countReturns(comeBack), 0);
  });

  test('사진 선택이 끝난 뒤에는 다시 복귀를 판정한다', () async {
    await BackgroundReturn.ignoreDuring(() async {});
    await expectLater(
      BackgroundReturn.ignoreDuring<void>(() async => throw Exception('취소')),
      throwsException,
    );

    expect(countReturns([...leave, ...comeBack]), 1);
  });

  test('전면 광고가 만든 변화는 광고가 닫힌 뒤에도 복귀로 판정하지 않는다', () {
    expect(countReturns(leave, isAdShowing: true), 0);
    expect(countReturns(comeBack), 0);
  });
}

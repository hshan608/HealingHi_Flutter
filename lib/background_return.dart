import 'package:flutter/widgets.dart';

/// 사용자가 다른 앱에 갔다가 돌아온 것인지 판정한다. 복귀 전면 광고의 표시 조건이다.
///
/// 사진 선택·자르기처럼 앱이 직접 띄운 화면도 Android에서는 별도 액티비티라 앱이
/// 백그라운드로 간 것처럼 보인다. [ignoreDuring]으로 감싼 동안은 복귀로 세지 않는다.
class BackgroundReturn {
  static int _ignoreCount = 0;

  bool _enteredBackground = false;

  /// [action]이 끝날 때까지 백그라운드 진입을 복귀 판정에서 제외한다.
  static Future<T> ignoreDuring<T>(Future<T> Function() action) async {
    _ignoreCount++;
    try {
      return await action();
    } finally {
      _ignoreCount--;
    }
  }

  /// 생명주기 변화를 전달받아, 다른 앱에서 돌아온 순간에만 true를 돌려준다.
  ///
  /// 전면 광고 자체가 만드는 변화는 [isAdShowing]으로 제외한다.
  bool didReturn(AppLifecycleState state, {required bool isAdShowing}) {
    // hidden은 나갈 때뿐 아니라 돌아올 때도 거치므로, 나갈 때만 오는 paused로 판정한다.
    if (state == AppLifecycleState.paused) {
      _enteredBackground = !isAdShowing && _ignoreCount == 0;
      return false;
    }
    if (state != AppLifecycleState.resumed || !_enteredBackground) return false;

    _enteredBackground = false;
    return true;
  }
}

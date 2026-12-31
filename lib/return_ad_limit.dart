import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 다른 앱에서 돌아왔을 때의 전면 광고를 [interval]에 한 번으로 제한한다.
///
/// 탭 전환·스크롤·명언 신청 완료 광고는 이 제한을 받지 않으며 기준 시각도 바꾸지 않는다.
class ReturnAdLimit {
  static const Duration interval = Duration(hours: 1);
  static const String storageKey = 'last_return_ad_shown_at';

  DateTime? _lastShownAt;

  /// 저장된 마지막 표시 시각을 읽는다. 앱을 종료했다 켜도 제한이 이어지게 한다.
  Future<void> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final savedAt = preferences.getInt(storageKey);
      if (savedAt == null) return;
      _lastShownAt = DateTime.fromMillisecondsSinceEpoch(savedAt);
    } catch (e) {
      debugPrint('복귀 광고 표시 시각 조회 오류: $e');
    }
  }

  /// [now]에 복귀 광고를 표시해도 되는지 판정한다.
  bool canShow(DateTime now) {
    final lastShownAt = _lastShownAt;
    if (lastShownAt == null) return true;

    final elapsed = now.difference(lastShownAt);
    // 기기 시계를 과거로 돌리면 음수가 된다. 그대로 두면 광고가 오래 막히므로 허용한다.
    return elapsed.isNegative || elapsed >= interval;
  }

  /// 복귀 광고가 실제로 화면에 표시된 시각을 기록한다.
  Future<void> recordShown(DateTime now) async {
    _lastShownAt = now;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setInt(storageKey, now.millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('복귀 광고 표시 시각 저장 오류: $e');
    }
  }
}

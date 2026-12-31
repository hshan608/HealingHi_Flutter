import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/return_ad_limit.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final shownAt = DateTime(2026, 12, 31, 10);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('복귀 광고가 나온 적이 없으면 표시한다', () async {
    final limit = ReturnAdLimit();
    await limit.load();

    expect(limit.canShow(shownAt), isTrue);
  });

  test('복귀 광고가 나온 뒤 1시간이 지나야 다시 표시한다', () async {
    final limit = ReturnAdLimit();
    await limit.recordShown(shownAt);

    expect(limit.canShow(shownAt.add(const Duration(minutes: 5))), isFalse);
    expect(
      limit.canShow(shownAt.add(const Duration(minutes: 59, seconds: 59))),
      isFalse,
    );
    expect(limit.canShow(shownAt.add(const Duration(hours: 1))), isTrue);
  });

  test('앱을 종료했다 켜도 제한이 이어진다', () async {
    await ReturnAdLimit().recordShown(shownAt);

    final restarted = ReturnAdLimit();
    await restarted.load();

    expect(
      restarted.canShow(shownAt.add(const Duration(minutes: 40))),
      isFalse,
    );
    expect(restarted.canShow(shownAt.add(const Duration(hours: 1))), isTrue);
  });

  test('기기 시계를 과거로 돌려도 광고가 계속 막히지 않는다', () async {
    final limit = ReturnAdLimit();
    await limit.recordShown(shownAt);

    expect(limit.canShow(shownAt.subtract(const Duration(days: 1))), isTrue);
  });
}

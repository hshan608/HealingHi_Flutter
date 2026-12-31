import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/keyword_bubbles.dart';
import 'package:healing_hi/quote_keywords.dart';

void main() {
  const tags = ['인생', '우정', '사랑', '경영', '학업', '유머'];
  const allTags = ['인생', '우정', '개인', '사랑', '경영', '학업', '유머'];

  test('명언이 있는 키워드만 시안 순서로 보여준다', () {
    List<String> tagsOf(List<String?> values) => QuoteKeyword.tagsOf([
      for (final tag in values) {'tag_kr': tag},
    ]);

    expect(tagsOf(['유머', '사랑', '인생', '사랑', ' ', null]), ['인생', '사랑', '유머']);
    expect(tagsOf(['개인', '우정']), ['우정', '개인'], reason: '명언이 등록되면 나타난다');
    expect(tagsOf(['용기', '인생', '가족']), ['인생', '가족', '용기']);
  });

  test('시안에 없는 키워드는 빈자리 수만큼만 버블이 된다', () {
    final bubbles = QuoteKeyword.bubblesFor([...tags, '가', '나', '다', '라']);
    expect(bubbles.map((bubble) => bubble.tag), [...tags, '가', '나', '다']);
  });

  test('좋아요가 많은 키워드일수록 최대 10%까지 커진다', () {
    const likes = {'유머': 4, '학업': 3, '사랑': 1};
    double scaleOf(String tag) => KeywordBubbles.scaleOf(tag, tags, likes);
    expect(scaleOf('유머'), closeTo(1.1, 1e-9));
    expect(scaleOf('학업'), closeTo(1.075, 1e-9));
    expect(scaleOf('사랑'), closeTo(1.025, 1e-9));
    expect(scaleOf('인생'), 1);
    expect(KeywordBubbles.scaleOf('인생', tags, const {}), 1);
  });

  // 모든 버블이 최대로 커진, 가장 빽빽한 경우
  for (final (name, shown) in [('현재 키워드', tags), ('시안 전체', allTags)]) {
    for (final width in [340.0, 363.4, 392.0, 700.0]) {
      test('$name: 폭 $width에서 떠다녀도 겹치거나 벗어나거나 튀지 않는다', () {
        final bubbles = QuoteKeyword.bubblesFor(shown);
        final diameters = [for (final b in bubbles) b.diameter * 1.1];
        final field = BubbleField(bubbles: bubbles, diameters: diameters);
        final size = Size(width, QuoteKeyword.mapSize.height);

        var worstOverlap = 0.0;
        var longestMove = 0.0;
        var furthest = 0.0;
        final still = field.centersAt(size, null);
        List<Offset>? previous;
        for (var frame = 0; frame < 60 * 60; frame++) {
          final centers = field.centersAt(size, frame / 60);
          for (var i = 0; i < centers.length; i++) {
            final radius = diameters[i] / 2;
            expect(centers[i].dx, inInclusiveRange(radius, width - radius));
            expect(
              centers[i].dy,
              inInclusiveRange(radius, size.height - radius),
            );
            furthest = _max(furthest, (centers[i] - still[i]).distance);
            if (previous != null) {
              longestMove = _max(
                longestMove,
                (centers[i] - previous[i]).distance,
              );
            }
            for (var j = i + 1; j < centers.length; j++) {
              final gap =
                  (centers[i] - centers[j]).distance -
                  (diameters[i] + diameters[j]) / 2;
              worstOverlap = _max(worstOverlap, -gap);
            }
          }
          previous = centers;
        }
        expect(worstOverlap, lessThan(1), reason: '버블끼리 겹치지 않는다');
        expect(longestMove, lessThan(1), reason: '한 프레임에 1px 미만으로 움직인다');
        expect(furthest, inInclusiveRange(6, 40), reason: '제자리 주변을 떠다닌다');
      });
    }
  }

  Future<List<String>> pumpBubbles(
    WidgetTester tester, {
    bool disableAnimations = false,
  }) async {
    final selected = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: disableAnimations),
          child: Center(
            child: SizedBox(
              width: 363.4,
              height: 316,
              child: KeywordBubbles(
                tags: tags,
                likes: const {'유머': 4},
                onSelected: selected.add,
              ),
            ),
          ),
        ),
      ),
    );
    return selected;
  }

  testWidgets('움직이는 중에도 보이는 자리를 누르면 선택된다', (tester) async {
    final selected = await pumpBubbles(tester);
    await tester.pump(const Duration(milliseconds: 16));
    final before = tester.getCenter(find.text('#인생'));
    await tester.pump(const Duration(milliseconds: 2500));
    expect(tester.getCenter(find.text('#인생')), isNot(before));

    for (final tag in tags) {
      await tester.tap(find.text('#$tag'));
      await tester.pump(const Duration(milliseconds: 700));
    }
    expect(selected, tags);
  });

  testWidgets('애니메이션을 끈 기기에서는 멈춰 있고 누를 수 있다', (tester) async {
    final selected = await pumpBubbles(tester, disableAnimations: true);
    final before = tester.getCenter(find.text('#인생'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(tester.getCenter(find.text('#인생')), before);
    await tester.tap(find.text('#유머'));
    expect(selected, ['유머']);
  });
}

double _max(double a, double b) => a > b ? a : b;

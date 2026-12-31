import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'quote_keywords.dart';

/// 떠다니는 버블들의 위치 계산.
///
/// 버블마다 제자리 주변을 느리게 돌게 한 뒤, 겹친 만큼 서로 밀어내고 지도 안으로 되돌린다.
/// 이전 위치를 기억하지 않고 시간만으로 위치가 정해지므로, 프레임이 밀려도 튀지 않는다.
class BubbleField {
  const BubbleField({required this.bubbles, required this.diameters});

  final List<QuoteKeyword> bubbles;
  final List<double> diameters;

  static const double _edgeGap = 5; // 지도 가장자리와의 최소 간격
  static const double _bubbleGap = 2; // 버블끼리의 최소 간격
  static const int _separationSteps = 24;

  /// [seconds] 시점의 버블 중심. `null`이면 움직이지 않는 제자리다.
  List<Offset> centersAt(Size size, double? seconds) {
    final centers = [
      for (var i = 0; i < bubbles.length; i++)
        Offset(
              bubbles[i].center.dx * size.width / QuoteKeyword.mapSize.width,
              bubbles[i].center.dy * size.height / QuoteKeyword.mapSize.height,
            ) +
            (seconds == null ? Offset.zero : _drift(i, seconds)),
    ];

    for (var step = 0; step < _separationSteps; step++) {
      for (var i = 0; i < centers.length; i++) {
        for (var j = i + 1; j < centers.length; j++) {
          _separate(centers, i, j);
        }
      }
      for (var i = 0; i < centers.length; i++) {
        centers[i] = _keepInside(centers[i], diameters[i] / 2, size);
      }
    }
    return centers;
  }

  /// 작은 버블일수록 가볍게 더 멀리 움직인다. 주기를 서로 다르게 두어 같이 움직이지 않는다.
  Offset _drift(int index, double seconds) {
    final reach = (15 - diameters[index] / 16).clamp(6.0, 11.0);
    final phase = index * 2.4;
    final horizontalPeriod = 7.0 + index % 3 * 1.3;
    final verticalPeriod = 5.6 + index % 4 * 1.1;
    return Offset(
      reach * math.sin(2 * math.pi * seconds / horizontalPeriod + phase),
      reach * math.cos(2 * math.pi * seconds / verticalPeriod + phase * 1.7),
    );
  }

  void _separate(List<Offset> centers, int i, int j) {
    final radiusI = diameters[i] / 2;
    final radiusJ = diameters[j] / 2;
    final between = centers[j] - centers[i];
    final overlap = radiusI + radiusJ + _bubbleGap - between.distance;
    if (overlap <= 0) return;

    final direction = between.distance == 0
        ? const Offset(1, 0)
        : between / between.distance;
    // 넓이가 큰 버블일수록 덜 밀린다.
    final areaI = radiusI * radiusI;
    final areaJ = radiusJ * radiusJ;
    centers[i] -= direction * (overlap * areaJ / (areaI + areaJ));
    centers[j] += direction * (overlap * areaI / (areaI + areaJ));
  }

  static Offset _keepInside(Offset center, double radius, Size size) {
    double clamp(double value, double extent) {
      final margin = radius + _edgeGap;
      if (extent < margin * 2) return extent / 2;
      return value.clamp(margin, extent - margin);
    }

    return Offset(clamp(center.dx, size.width), clamp(center.dy, size.height));
  }
}

/// 둥둥 떠다니는 키워드 버블 지도(Figma "키워드 버블 지도"). 누르면 [onSelected]를 부른다.
///
/// 좋아요가 많은 키워드일수록 시안 크기에서 최대 [maxGrowth]만큼 커진다. 접근성 설정으로
/// 애니메이션을 끈 기기에서는 제자리에 멈춰 있다.
class KeywordBubbles extends StatefulWidget {
  const KeywordBubbles({
    super.key,
    required this.tags,
    required this.likes,
    required this.onSelected,
  });

  final List<String> tags;

  /// 키워드별 좋아요 수. 없는 키워드는 0으로 본다.
  final Map<String, int> likes;
  final ValueChanged<String> onSelected;

  static const double maxGrowth = 0.1;

  /// 좋아요가 가장 많은 키워드를 기준으로 한 [tag]의 확대 비율(1.0 ~ 1.1)
  @visibleForTesting
  static double scaleOf(String tag, List<String> tags, Map<String, int> likes) {
    final most = tags.fold(0, (most, tag) => math.max(most, likes[tag] ?? 0));
    return most == 0 ? 1 : 1 + maxGrowth * (likes[tag] ?? 0) / most;
  }

  @override
  State<KeywordBubbles> createState() => _KeywordBubblesState();
}

class _KeywordBubblesState extends State<KeywordBubbles>
    with SingleTickerProviderStateMixin {
  final _seconds = ValueNotifier<double?>(null);
  late final Ticker _ticker = createTicker(
    (elapsed) => _seconds.value =
        elapsed.inMicroseconds / Duration.microsecondsPerSecond,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isStill = MediaQuery.disableAnimationsOf(context);
    if (isStill) {
      _ticker.stop();
      _seconds.value = null;
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bubbles = QuoteKeyword.bubblesFor(widget.tags);
    final scales = [
      for (final bubble in bubbles)
        KeywordBubbles.scaleOf(bubble.tag, widget.tags, widget.likes),
    ];

    // Flow는 매 프레임 배치나 빌드 없이 그리는 위치만 바꾸고, 누르는 위치도 함께 따라간다.
    return Flow(
      delegate: _BubbleFlowDelegate(
        field: BubbleField(
          bubbles: bubbles,
          diameters: [
            for (var i = 0; i < bubbles.length; i++)
              bubbles[i].diameter * scales[i],
          ],
        ),
        seconds: _seconds,
      ),
      children: [
        for (var i = 0; i < bubbles.length; i++)
          _Bubble(
            key: ValueKey(bubbles[i].tag),
            keyword: bubbles[i],
            fontSize: bubbles[i].fontSize * scales[i],
            onTap: () => widget.onSelected(bubbles[i].tag),
          ),
      ],
    );
  }
}

class _BubbleFlowDelegate extends FlowDelegate {
  _BubbleFlowDelegate({required this.field, required this.seconds})
    : super(repaint: seconds);

  final BubbleField field;
  final ValueNotifier<double?> seconds;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tight(Size.square(field.diameters[i]));

  @override
  void paintChildren(FlowPaintingContext context) {
    final centers = field.centersAt(context.size, seconds.value);
    for (var i = 0; i < centers.length; i++) {
      final radius = field.diameters[i] / 2;
      context.paintChild(
        i,
        transform: Matrix4.translationValues(
          centers[i].dx - radius,
          centers[i].dy - radius,
          0,
        ),
      );
    }
  }

  @override
  bool shouldRelayout(_BubbleFlowDelegate oldDelegate) =>
      !listEquals(oldDelegate.field.diameters, field.diameters);

  @override
  bool shouldRepaint(_BubbleFlowDelegate oldDelegate) =>
      oldDelegate.field != field;
}

class _Bubble extends StatefulWidget {
  const _Bubble({
    super.key,
    required this.keyword,
    required this.fontSize,
    required this.onTap,
  });

  final QuoteKeyword keyword;
  final double fontSize;
  final VoidCallback onTap;

  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> {
  bool _isPressed = false;

  void _setPressed(bool value) => setState(() => _isPressed = value);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${widget.keyword.tag} 명언 보기',
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        child: AnimatedScale(
          scale: _isPressed ? 0.94 : 1,
          duration: const Duration(milliseconds: 120),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: widget.keyword.color,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '#${widget.keyword.tag}',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: widget.fontSize,
                      fontWeight: FontWeight.w700,
                      color: widget.keyword.textColor,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

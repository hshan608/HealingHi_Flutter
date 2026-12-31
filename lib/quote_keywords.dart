import 'package:flutter/material.dart';

/// 키워드 버블 하나의 모양. 위치와 크기는 Figma 버블 지도([QuoteKeyword.mapSize]) 기준이다.
class QuoteKeyword {
  const QuoteKeyword({
    required this.tag,
    required this.color,
    required this.textColor,
    required this.center,
    required this.diameter,
    required this.fontSize,
  });

  /// `quotes.tag_kr` 값
  final String tag;
  final Color color;
  final Color textColor;
  final Offset center;
  final double diameter;
  final double fontSize;

  static const Size mapSize = Size(392, 316);

  /// Figma Home의 키워드. 목록 화면의 태그 버튼도 이 순서를 따른다.
  static const List<QuoteKeyword> designed = [
    QuoteKeyword(
      tag: '인생',
      color: Color(0xFFF6BEC9),
      textColor: Color(0xFF552B3B),
      center: Offset(105.5, 121.5),
      diameter: 143,
      fontSize: 31,
    ),
    QuoteKeyword(
      tag: '우정',
      color: Color(0xFFFFDBBD),
      textColor: Color(0xFF573820),
      center: Offset(214, 59),
      diameter: 88,
      fontSize: 21,
    ),
    QuoteKeyword(
      tag: '개인',
      color: Color(0xFFFAEDAE),
      textColor: Color(0xFF51411D),
      center: Offset(308, 55),
      diameter: 62,
      fontSize: 16,
    ),
    QuoteKeyword(
      tag: '사랑',
      color: Color(0xFFBFE4C7),
      textColor: Color(0xFF254B34),
      center: Offset(268.5, 150.5),
      diameter: 115,
      fontSize: 27,
    ),
    QuoteKeyword(
      tag: '경영',
      color: Color(0xFFE6D4F4),
      textColor: Color(0xFF49345F),
      center: Offset(52, 244),
      diameter: 64,
      fontSize: 16,
    ),
    QuoteKeyword(
      tag: '학업',
      color: Color(0xFFCCD5F7),
      textColor: Color(0xFF303D68),
      center: Offset(190, 256),
      diameter: 88,
      fontSize: 21,
    ),
    QuoteKeyword(
      tag: '유머',
      color: Color(0xFFCAE7FA),
      textColor: Color(0xFF254359),
      center: Offset(339, 248),
      diameter: 64,
      fontSize: 16,
    ),
  ];

  /// 시안에 없는 키워드가 등록됐을 때 버블을 놓을 빈자리
  static const List<Offset> _spareCenters = [
    Offset(270, 262),
    Offset(358, 150),
    Offset(36, 36),
  ];

  /// [quotes]에 실제로 있는 키워드. 시안 순서를 따르고, 시안에 없는 키워드는 뒤에 붙인다.
  ///
  /// 명언이 없는 키워드는 눌러도 빈 목록이 나오므로 넣지 않는다. 명언이 등록되면 나타난다.
  static List<String> tagsOf(Iterable<Map<String, dynamic>> quotes) {
    final tags = {for (final quote in quotes) ?tagOf(quote)};
    return [
      for (final keyword in designed)
        if (tags.remove(keyword.tag)) keyword.tag,
      ...tags.toList()..sort(),
    ];
  }

  /// 명언의 키워드. 비어 있으면 `null`이다.
  static String? tagOf(Map<String, dynamic> quote) {
    final tag = quote['tag_kr']?.toString().trim() ?? '';
    return tag.isEmpty ? null : tag;
  }

  /// [tags]의 버블 모양. 빈자리보다 많은 시안 밖 키워드는 버블 없이 태그 버튼으로만 보인다.
  static List<QuoteKeyword> bubblesFor(List<String> tags) {
    final spareCenters = _spareCenters.iterator;
    return [
      for (final tag in tags)
        ?designed.where((keyword) => keyword.tag == tag).firstOrNull ??
            (spareCenters.moveNext()
                ? QuoteKeyword(
                    tag: tag,
                    color: const Color(0xFFE4EBE5),
                    textColor: const Color(0xFF414641),
                    center: spareCenters.current,
                    diameter: 62,
                    fontSize: 16,
                  )
                : null),
    ];
  }
}

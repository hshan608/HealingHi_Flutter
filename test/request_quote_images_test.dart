import 'package:flutter_test/flutter_test.dart';
import 'package:healing_hi/request_quote_images.dart';

void main() {
  const quotes = <Map<String, dynamic>>[
    {'id': '10001', 'text_kr': '일반 명언'},
    {'id': 'req_16', 'text_kr': '신청 명언'},
    {'id': 'req_20', 'text_kr': '이미지 없는 신청 명언'},
    {'id': 'req_abc', 'text_kr': '형식이 잘못된 ID'},
    {'id': null, 'text_kr': 'ID 없음'},
  ];

  test('신청 명언만 골라 req_ ID와 이미지 URL을 연결한다', () async {
    List<int>? requestedIds;
    final images = await RequestQuoteImages.load(
      quotes,
      fetch: (ids) async {
        requestedIds = ids;
        return [
          {'request_quote_idx': 16, 'image_url': 'https://example.com/16.jpg'},
          {'request_quote_idx': 20, 'image_url': null},
        ];
      },
    );

    expect(requestedIds, [16, 20]);
    expect(images, {'req_16': 'https://example.com/16.jpg'});
  });

  test('이미지 조회가 실패해도 예외를 던지지 않고 null을 돌려준다', () async {
    final images = await RequestQuoteImages.load(
      quotes,
      fetch: (_) async => throw Exception('42501 permission denied'),
    );

    expect(images, isNull);
  });

  test('신청 명언이 없으면 요청하지 않는다', () async {
    var fetchCount = 0;
    final images = await RequestQuoteImages.load(
      quotes.take(1),
      fetch: (_) async {
        fetchCount++;
        return [];
      },
    );

    expect(fetchCount, 0);
    expect(images, isEmpty);
  });
}

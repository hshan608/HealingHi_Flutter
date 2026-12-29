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

  test('저자별 이미지는 목록에서 먼저 나온 신청의 사진을 쓴다', () {
    final authorImages = RequestQuoteImages.byAuthor(
      const [
        {'id': 'req_17', 'resoner_kr': '도디'},
        {'id': 'req_16', 'resoner_kr': '나르롱'},
        {'id': 'req_12', 'resoner_kr': '나르롱'},
        {'id': 'req_11', 'resoner_kr': '사진 없는 저자'},
        {'id': '10001', 'resoner_kr': '공자'},
        {'id': 'req_10', 'resoner_kr': null},
      ],
      const {
        'req_17': 'https://example.com/17.jpg',
        'req_16': 'https://example.com/16.jpg',
        'req_12': 'https://example.com/12.jpg',
        'req_10': 'https://example.com/10.jpg',
      },
    );

    expect(authorImages, {
      '도디': 'https://example.com/17.jpg',
      '나르롱': 'https://example.com/16.jpg',
    });
  });

  test('신청 명언에 같은 이름의 기존 저자 정보를 채운다', () {
    const gandhi = {
      'id': '10001',
      'resoner_kr': '마하트마 간디',
      'resoner_eng': 'Mahatma Gandhi',
      'imagefile': 'Gandhi',
    };
    const requests = <Map<String, dynamic>>[
      {'id': 'req_1', 'text_kr': '가', 'resoner_kr': '마하트마 간디'},
      {'id': 'req_2', 'text_kr': '나', 'resoner_kr': '마하트마간디 '},
      {'id': 'req_3', 'text_kr': '다', 'resoner_kr': '새 저자'},
      {'id': 'req_4', 'text_kr': '라', 'resoner_kr': null},
    ];

    final filled = RequestQuoteImages.withAuthorInfo(
      [gandhi, ...requests],
      references: [gandhi, ...requests],
    );

    expect(filled[0], gandhi);
    for (final quote in filled.sublist(1, 3)) {
      expect(quote['resoner_eng'], 'Mahatma Gandhi');
      expect(quote['imagefile'], 'Gandhi');
    }
    expect(filled[1]['text_kr'], '가', reason: '다른 필드는 그대로 둔다');
    expect(filled[3], requests[2]);
    expect(filled[4], requests[3]);
  });
}

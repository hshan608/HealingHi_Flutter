import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 신청 명언(`req_<신청 ID>`)의 저자 이미지 URL 일괄 조회. 홈·검색·보관함이 함께 쓴다.
///
/// 이미지는 부가 정보이므로 조회가 실패해도 예외를 던지지 않는다. 예외가 화면의
/// 목록 로드로 전파되면 이미 받은 명언까지 버려져 화면 전체가 비어 보인다.
class RequestQuoteImages {
  RequestQuoteImages._();

  static const String _idPrefix = 'req_';

  /// [quotes] 중 신청 명언의 이미지를 `'req_42' -> image_url` 형태로 돌려준다.
  ///
  /// 신청 명언이 없으면 요청 없이 빈 맵을, 조회에 실패하면 `null`을 돌려준다.
  /// 호출부는 `null`일 때 기존 값을 유지하면 된다.
  static Future<Map<String, String>?> load(
    Iterable<Map<String, dynamic>> quotes, {
    @visibleForTesting
    Future<List<dynamic>> Function(List<int> requestIds) fetch = _fetch,
  }) async {
    final requestIds = quotes
        .map((quote) => quote['id']?.toString())
        .whereType<String>()
        .where((id) => id.startsWith(_idPrefix))
        .map((id) => int.tryParse(id.substring(_idPrefix.length)))
        .whereType<int>()
        .toList();
    if (requestIds.isEmpty) return {};

    try {
      final imageUrls = <String, String>{};
      for (final row in await fetch(requestIds)) {
        final requestId = row['request_quote_idx']?.toString();
        final imageUrl = row['image_url']?.toString();
        if (requestId != null && imageUrl != null) {
          imageUrls['$_idPrefix$requestId'] = imageUrl;
        }
      }
      return imageUrls;
    } catch (error) {
      debugPrint('신청 명언 이미지 조회 실패(목록은 계속 표시): $error');
      return null;
    }
  }

  /// [load] 결과를 저자명(`resoner_kr`) 기준으로 바꾼다. 저자 단위로 표시하는 화면용이다.
  ///
  /// 같은 저자의 신청이 여러 건이면 [quotes]에서 먼저 나오는 이미지를 쓴다.
  static Map<String, String> byAuthor(
    Iterable<Map<String, dynamic>> quotes,
    Map<String, String> imageUrls,
  ) {
    final authorImageUrls = <String, String>{};
    for (final quote in quotes) {
      final author = quote['resoner_kr']?.toString();
      final imageUrl = imageUrls[quote['id']?.toString()];
      if (author != null && imageUrl != null) {
        authorImageUrls.putIfAbsent(author, () => imageUrl);
      }
    }
    return authorImageUrls;
  }

  static Future<List<dynamic>> _fetch(List<int> requestIds) => Supabase
      .instance
      .client
      .from('request_quote_images')
      .select('request_quote_idx, image_url')
      .inFilter('request_quote_idx', requestIds);
}

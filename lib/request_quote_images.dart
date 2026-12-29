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

  /// 신청 명언에 같은 이름의 기존 저자 정보(`resoner_eng`·`imagefile`)를 채워 돌려준다.
  ///
  /// 신청에는 한글 저자명만 저장되어, 그대로는 이미 사진이 있는 저자도 내장 이미지를
  /// 찾지 못한다. 채워 두면 `ResonerImageHelper.resolve()`가 기존 사진을 찾고, 신청
  /// 사진은 기존 사진이 없는 저자에게만 쓰인다. 이름은 공백 차이를 무시하고 비교한다.
  static List<Map<String, dynamic>> withAuthorInfo(
    List<Map<String, dynamic>> quotes, {
    required List<Map<String, dynamic>> references,
  }) {
    String authorKey(Map<String, dynamic> quote) =>
        (quote['resoner_kr']?.toString() ?? '').replaceAll(RegExp(r'\s+'), '');
    bool hasInfo(Map<String, dynamic> quote) =>
        (quote['resoner_eng']?.toString() ?? '').isNotEmpty ||
        (quote['imagefile']?.toString() ?? '').isNotEmpty;

    final authors = <String, Map<String, dynamic>>{};
    for (final quote in references.where(hasInfo)) {
      authors.putIfAbsent(authorKey(quote), () => quote);
    }
    return [
      for (final quote in quotes)
        if (hasInfo(quote) || authors[authorKey(quote)] == null)
          quote
        else
          {
            ...quote,
            'resoner_eng': authors[authorKey(quote)]!['resoner_eng'],
            'imagefile': authors[authorKey(quote)]!['imagefile'],
          },
    ];
  }

  /// 일부 명언만 받는 화면(보관함)에서 [withAuthorInfo]의 `references`로 쓸 기존 저자 정보.
  ///
  /// 신청 명언이 없으면 요청하지 않는다. 실패하면 빈 목록을 돌려줘 신청 사진으로 표시된다.
  static Future<List<Map<String, dynamic>>> loadAuthorReferences(
    Iterable<Map<String, dynamic>> quotes,
  ) async {
    final hasRequest = quotes.any(
      (quote) => quote['id']?.toString().startsWith(_idPrefix) ?? false,
    );
    if (!hasRequest) return [];
    try {
      return await Supabase.instance.client
          .from('quotes')
          .select('resoner_kr, resoner_eng, imagefile')
          .not('resoner_eng', 'is', null);
    } catch (error) {
      debugPrint('기존 저자 정보 조회 실패(목록은 계속 표시): $error');
      return [];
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

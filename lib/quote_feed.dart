import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'quote_popularity.dart';
import 'request_quote_images.dart';
import 'request_quote_requester.dart';

/// 홈과 명언 목록, 검색이 함께 쓰는 명언 전체 목록과 부가 정보(신청 명언, 좋아요 집계).
///
/// 하단 메뉴를 옮길 때마다 화면이 새로 만들어지므로, 받은 목록을 메모리에 두고 다시 쓴다.
/// 당겨서 새로고침하거나 [maxAge]가 지나면 서버에서 다시 받는다.
class QuoteFeed {
  const QuoteFeed._({
    required this.quotes,
    required this.requestImages,
    required this.ownRequestIds,
    required this.requesterNicknames,
    required this.popularity,
  });

  /// 최신 등록순 명언. 신청 명언에는 기존 저자 정보가 채워져 있다.
  /// 여러 화면이 함께 쓰므로 순서를 바꾸려면 복사해서 쓴다.
  final List<Map<String, dynamic>> quotes;

  /// 신청 명언의 부가 정보. 조회에 실패한 항목은 `null`이며, 호출부는 기존 값을 유지한다.
  final Map<String, String>? requestImages;
  final Set<String>? ownRequestIds;
  final Map<String, String>? requesterNicknames;

  /// 전체 사용자의 좋아요 집계. 조회에 실패하면 `null`이다.
  final QuotePopularity? popularity;

  bool get _isComplete =>
      requestImages != null &&
      ownRequestIds != null &&
      requesterNicknames != null &&
      popularity != null;

  /// 이번에 조회하지 못한 부가 정보를 [previous]의 값으로 채운다. 새로고침 중 일부가
  /// 실패해도 화면에 있던 배지와 사진이 사라지지 않는다.
  QuoteFeed fillMissingFrom(QuoteFeed? previous) {
    if (_isComplete || previous == null) return this;
    return QuoteFeed._(
      quotes: quotes,
      requestImages: requestImages ?? previous.requestImages,
      ownRequestIds: ownRequestIds ?? previous.ownRequestIds,
      requesterNicknames: requesterNicknames ?? previous.requesterNicknames,
      popularity: popularity ?? previous.popularity,
    );
  }

  static const Duration maxAge = Duration(minutes: 30);

  /// 진행 중인 요청을 화면끼리 함께 쓰므로, 응답이 없는 요청에 계속 묶이지 않도록 끊는다.
  static const Duration timeout = Duration(seconds: 15);

  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  static QuoteFeed? _cached;
  static DateTime? _cachedAt;
  static Future<QuoteFeed>? _loading;

  /// 저장된 목록이 있으면 그대로, 없으면 서버에서 받아 돌려준다.
  ///
  /// [refresh]가 `true`면 항상 다시 받는다. 명언 조회에 실패하면 예외를 던진다.
  static Future<QuoteFeed> load({bool refresh = false}) async {
    if (!refresh) {
      final cached = _cached;
      if (cached != null && _isFresh) return cached;
      final loading = _loading;
      if (loading != null) return loading;
    }

    final request = _fetch().timeout(timeout);
    _loading = request;
    try {
      final feed = await request;
      // 받는 동안 clear()나 새로고침이 있었다면 이 결과는 저장하지 않는다.
      if (identical(_loading, request)) {
        // 부가 정보가 빠진 목록은 저장하지 않아 다음에 화면을 열 때 다시 받는다.
        _cached = feed._isComplete ? feed : null;
        _cachedAt = now();
      }
      return feed;
    } finally {
      if (identical(_loading, request)) _loading = null;
    }
  }

  /// 저장된 목록을 버린다. 명언이나 신청자 표시가 바뀌는 작업을 한 뒤에 호출한다.
  static void clear() {
    _cached = null;
    _cachedAt = null;
    _loading = null;
  }

  static bool get _isFresh {
    final cachedAt = _cachedAt;
    // 기기 시계를 과거로 돌린 경우에도 오래 묶이지 않도록 차이의 절댓값으로 비교한다.
    return cachedAt != null && now().difference(cachedAt).abs() < maxAge;
  }

  static Future<QuoteFeed> _fetch() async {
    final ownRequestIds = RequestQuoteRequester.loadOwnIds();
    final requesterNicknames = RequestQuoteRequester.loadNicknames();
    final popularity = QuotePopularity.load();
    final rows = await Supabase.instance.client
        .from('quotes')
        .select()
        .order('created_at', ascending: false);

    final loaded = List<Map<String, dynamic>>.from(rows);
    final quotes = RequestQuoteImages.withAuthorInfo(
      loaded,
      references: loaded,
    );
    return QuoteFeed._(
      quotes: List.unmodifiable(quotes),
      requestImages: await RequestQuoteImages.load(quotes),
      ownRequestIds: await ownRequestIds,
      requesterNicknames: await requesterNicknames,
      popularity: await popularity,
    );
  }
}

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 전체 사용자의 좋아요(보관) 집계. 홈의 인기 명언과 키워드 버블 크기에 쓴다.
///
/// 남의 보관 기록은 RLS로 막혀 있어 RPC로만 얻으며, 횟수만 받고 누가 눌렀는지는 알 수 없다.
class QuotePopularity {
  const QuotePopularity({this.popularQuoteId, this.tagLikes = const {}});

  /// 이번 주 인기 명언 ID. 좋아요가 하나도 없으면 `null`이다. 순위 규칙은 서버가 정한다.
  final String? popularQuoteId;

  /// 키워드(`tag_kr`)별 누적 좋아요 수. 좋아요가 없는 키워드는 들어 있지 않다.
  final Map<String, int> tagLikes;

  /// 부가 정보이므로 조회가 실패해도 예외를 던지지 않고 `null`을 돌려준다.
  static Future<QuotePopularity?> load() async {
    try {
      final result =
          await Supabase.instance.client.rpc('get_quote_popularity') as Map;
      final tagLikes = result['tag_likes'] as Map;
      return QuotePopularity(
        popularQuoteId: result['popular_quote_id']?.toString(),
        tagLikes: {
          for (final entry in tagLikes.entries)
            entry.key.toString(): (entry.value as num).toInt(),
        },
      );
    } catch (error) {
      debugPrint('명언 좋아요 집계 조회 실패(목록은 계속 표시): $error');
      return null;
    }
  }
}

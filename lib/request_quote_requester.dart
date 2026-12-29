import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 신청 명언(`req_<신청 ID>`)의 신청자 정보 조회와 카드 표시. 홈·검색·보관함이 함께 쓴다.
///
/// 신청자 정보는 부가 정보이므로 조회가 실패해도 예외를 던지지 않고 `null`을 돌려준다.
/// 호출부는 `null`일 때 기존 값을 유지하고 명언 목록은 그대로 표시한다.
class RequestQuoteRequester {
  RequestQuoteRequester._();

  /// 내가 신청한 명언의 배지·카드 테두리 색
  static const Color ownColor = Color(0xFF538CD2);

  /// 카드에서 내 신청을 나타내는 좌우 테두리. 홈·보관함은 카드 테두리로 쓰므로 두께 4만큼
  /// 좌우 패딩을 줄이고, 검색은 기존 테두리 위에 겹쳐 그린다.
  static const Border ownCardBorder = Border(
    left: BorderSide(color: ownColor, width: 4),
    right: BorderSide(color: ownColor, width: 4),
  );

  /// 홈·보관함 카드의 내 신청 배지 문구. 검색에서는 닉네임을 모를 때만 쓴다.
  static const String ownLabel = '내가 신청한 명언';

  /// 내가 신청한 명언 ID(`req_42`). 승인 대기 중인 신청도 포함한다.
  ///
  /// request_quotes는 RLS로 현재 설치 사용자의 신청만 조회된다.
  static Future<Set<String>?> loadOwnIds() async {
    try {
      final rows = await Supabase.instance.client
          .from('request_quotes')
          .select('id');
      return {for (final row in rows) 'req_${row['id']}'};
    } catch (error) {
      debugPrint('내가 신청한 명언 ID 로드 실패: $error');
      return null;
    }
  }

  /// 게시된 신청 명언의 신청자 닉네임(`'req_42' -> 닉네임`).
  ///
  /// 남의 신청·사용자 행은 RLS로 막혀 있어 RPC로만 얻는다.
  static Future<Map<String, String>?> loadNicknames() async {
    try {
      final rows =
          await Supabase.instance.client.rpc('get_quote_requesters') as List;
      return {
        for (final row in rows)
          row['quote_id'].toString(): row['nickname'].toString(),
      };
    } catch (error) {
      debugPrint('신청자 닉네임 조회 실패(목록은 계속 표시): $error');
      return null;
    }
  }

  /// 카드 상단 `Row`에서 저자 사진 뒤에 펼쳐 넣는 저자명과 [badge].
  ///
  /// 배지가 있으면 저자명은 108을 기본 폭으로 두어 배지 위치를 맞추고, 긴 이름은
  /// 잘리지 않도록 130까지 넓힌다. 배지 문구가 남은 폭에 맞춰 줄어든다.
  static List<Widget> nameWithBadge({
    required Widget name,
    required List<Widget> badge,
  }) {
    if (badge.isEmpty) return [Expanded(child: name)];
    return [
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 108, maxWidth: 130),
        child: name,
      ),
      const SizedBox(width: 15),
      ...badge,
    ];
  }

  /// 카드의 `Row`에 펼쳐 넣는 신청 배지(아이콘 → 15 → 문구). 문구가 남은 폭을 채운다.
  ///
  /// 내 신청은 파란색, 다른 사람의 신청은 회색이다. [label]이 `null`이면(신청 명언이
  /// 아니거나 닉네임을 모르면) 빈 목록을 돌려준다.
  static List<Widget> badge({required bool isOwn, required String? label}) {
    if (label == null) return const [];
    return [
      SvgPicture.asset(
        'assets/icon/figma_requested.svg',
        width: 12.5,
        height: 14.5,
        colorFilter: isOwn
            ? null
            : const ColorFilter.mode(Color(0xFFD2D2D2), BlendMode.srcIn),
      ),
      const SizedBox(width: 15),
      Expanded(
        // 자동 생성 닉네임(최대 12자)은 살짝 줄여 한 줄에 모두 보이고,
        // 직접 지은 더 긴 닉네임(최대 30자)은 125에서 말줄임해 너무 작아지지 않게 한다.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 125),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: isOwn ? ownColor : const Color(0xFFA6A6A6),
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

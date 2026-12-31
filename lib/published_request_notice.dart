import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_popup.dart';
import 'quote_feed.dart';

/// 내 신청 명언이 게시(승인)된 것을 처음 확인했을 때의 안내.
///
/// 홈에서 팝업으로 한 번 알리고, 그 뒤 처음 여는 명언 목록에서만 맨 위에 둔다.
class PublishedRequestNotice {
  PublishedRequestNotice._();

  // 게시 안내 팝업을 이미 보여준 내 신청 명언 ID 목록(SharedPreferences 키)
  static const _seenKey = 'seen_own_request_quote_ids';

  // 메뉴를 옮기면 홈이 새로 만들어지므로, 목록을 열 때까지 메모리에 둔다.
  static Set<String> _pinnedIds = {};

  @visibleForTesting
  static void reset() => _pinnedIds = {};

  /// 게시된 내 신청 명언 중 아직 안내하지 않은 ID를 찾는다.
  ///
  /// 저장값이 없는 첫 실행에는 현재 게시 ID만 저장하고 빈 집합을 돌려준다(기존 사용자 오탐 방지).
  static Future<Set<String>> findNew(QuoteFeed feed) async {
    final ownRequestIds = feed.ownRequestIds;
    if (ownRequestIds == null) return {};
    // 대기 중인 신청은 quotes에 없으므로, 실제 게시된 req_ ID만 대상으로 한다.
    final publishedIds = {
      for (final quote in feed.quotes) quote['id'].toString(),
    }.intersection(ownRequestIds);

    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getStringList(_seenKey);
      if (seen == null) {
        await prefs.setStringList(_seenKey, publishedIds.toList());
        return {};
      }
      return publishedIds.difference(seen.toSet());
    } catch (error) {
      debugPrint('새로 게시된 신청 명언 확인 실패: $error');
      return {};
    }
  }

  /// Figma Apply Update 팝업을 띄우고, 닫으면 확인한 것으로 저장한다.
  static Future<void> show(BuildContext context, Set<String> newIds) async {
    _pinnedIds = {..._pinnedIds, ...newIds};
    try {
      await showAppNoticePopup(
        context,
        icon: SvgPicture.asset(
          'assets/icon/quote_published.svg',
          width: 30,
          height: 30,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
        title: '신청한 명언이 추가 됐어요!',
        message: '신청하신 명언이 힐링 하이에 소개되었어요.\n“모든 명언 둘러보기” 맨 위에서 확인해 보세요.',
        primaryLabel: '확인',
      );
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getStringList(_seenKey) ?? [];
      await prefs.setStringList(_seenKey, {...seen, ...newIds}.toList());
    } catch (error) {
      debugPrint('신청 명언 게시 안내 실패: $error');
    }
  }

  /// 이번에 여는 목록의 맨 위에 둘 ID. 한 번 꺼내면 비워져 다음 목록부터는 섞인다.
  static Set<String> takePinnedIds() {
    final ids = _pinnedIds;
    _pinnedIds = {};
    return ids;
  }
}

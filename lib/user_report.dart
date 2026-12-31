import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_popup.dart';
import 'quote_feed.dart';

/// 신고 사유. [code]는 DB의 `private.user_reports.reason` 허용 값과 같아야 한다.
enum UserReportReason {
  nickname('nickname', '부적절한 닉네임'),
  profileImage('profile_image', '부적절한 프로필 사진'),
  impersonation('impersonation', '사칭 또는 도용'),
  other('other', '기타 부적절한 내용');

  const UserReportReason(this.code, this.label);

  final String code;
  final String label;

  static String labelOf(String code) {
    for (final reason in values) {
      if (reason.code == code) return reason.label;
    }
    return code;
  }
}

enum _UserAction { report, hide, unhide }

/// 공유 랭킹에 보이는 다른 사용자 신고·숨기기.
///
/// 상대는 공개 ID로만 지정한다. 설치 ID는 인증 수단이라 앱이 남의 것을 알 수 없다.
class UserReport {
  UserReport._();

  /// 사용자 메뉴를 띄우고 고른 동작까지 처리한다. 목록을 다시 불러와야 하면 `true`.
  static Future<bool> showMenu(
    BuildContext context, {
    required String publicId,
    required String name,
    required bool isHidden,
  }) async {
    final action = await _showSheet<_UserAction>(
      context,
      title: name,
      options: isHidden
          ? const [(_UserAction.unhide, Icons.visibility_outlined, '숨김 해제')]
          : const [
              (_UserAction.report, Icons.flag_outlined, '신고하기'),
              (_UserAction.hide, Icons.visibility_off_outlined, '이 사용자 숨기기'),
            ],
    );
    if (action == null || !context.mounted) return false;

    if (action == _UserAction.report) {
      final reason = await _showSheet<UserReportReason>(
        context,
        title: '신고 사유를 선택해 주세요',
        options: [
          for (final reason in UserReportReason.values)
            (reason, null, reason.label),
        ],
      );
      if (reason == null || !context.mounted) return false;
      return _report(context, publicId, reason);
    }
    return _setHidden(context, publicId, hidden: action == _UserAction.hide);
  }

  static Future<bool> _report(
    BuildContext context,
    String publicId,
    UserReportReason reason,
  ) async {
    try {
      final reported = await Supabase.instance.client.rpc(
        'report_user',
        params: {'p_public_id': publicId, 'p_reason': reason.code},
      );
      if (reported != true) throw StateError('신고할 사용자를 찾을 수 없습니다.');
      QuoteFeed.clear(); // 숨긴 사용자의 닉네임이 신청 명언 배지에 남지 않게 한다.
      if (!context.mounted) return true;
      await _showNotice(
        context,
        icon: Icons.flag_outlined,
        title: '신고가 접수되었어요',
        message: '확인한 뒤 필요한 조치를 할게요.\n이 사용자의 이름과 사진은 숨겼어요.',
      );
      return true;
    } catch (error) {
      debugPrint('사용자 신고 실패: $error');
      if (!context.mounted) return false;
      final limitExceeded = error.toString().contains('daily report limit');
      await _showNotice(
        context,
        icon: Icons.error_outline,
        title: '신고하지 못했어요',
        message: limitExceeded
            ? '하루에 신고할 수 있는 횟수를 넘었어요.\n내일 다시 시도해 주세요.'
            : '잠시 후 다시 시도해 주세요.',
      );
      return false;
    }
  }

  static Future<bool> _setHidden(
    BuildContext context,
    String publicId, {
    required bool hidden,
  }) async {
    try {
      final changed = await Supabase.instance.client.rpc(
        'set_user_hidden',
        params: {'p_public_id': publicId, 'p_hidden': hidden},
      );
      if (changed != true) throw StateError('사용자를 찾을 수 없습니다.');
      QuoteFeed.clear(); // 신청 명언 배지의 닉네임 표시도 함께 바뀐다.
      return true;
    } catch (error) {
      debugPrint('사용자 숨김 변경 실패: $error');
      if (!context.mounted) return false;
      await _showNotice(
        context,
        icon: Icons.error_outline,
        title: hidden ? '숨기지 못했어요' : '숨김을 해제하지 못했어요',
        message: '잠시 후 다시 시도해 주세요.',
      );
      return false;
    }
  }

  // 랭킹 시트가 화면을 덮고 있어 SnackBar는 가려진다. 결과는 팝업으로 알린다.
  static Future<void> _showNotice(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String message,
  }) {
    return showAppNoticePopup(
      context,
      icon: Icon(icon, size: 30, color: const Color(0xFF81A684)),
      title: title,
      message: message,
    );
  }

  static Future<T?> _showSheet<T>(
    BuildContext context, {
    required String title,
    required List<(T, IconData?, String)> options,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final (value, icon, label) in options)
                ListTile(
                  leading: icon == null ? null : Icon(icon),
                  title: Text(label),
                  onTap: () => Navigator.of(sheetContext).pop(value),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

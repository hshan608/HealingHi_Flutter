import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:like_button/like_button.dart';

import 'card_heart_icon.dart';
import 'saved_quotes.dart';

/// 명언 카드 오른쪽 아래의 하트·공유 버튼 묶음. 홈·검색·보관함이 함께 쓴다.
///
/// 아이콘 크기와 위치는 Figma Action Group(130×32, 하트 23 → 간격 70 → 공유 18 → 19)
/// 그대로이고, 누르는 영역만 버튼마다 [touchSize]로 넓다. 묶음이 32보다 [extraHeight]씩
/// 위아래로 크므로, 카드는 위 간격과 아래 패딩에서 그만큼 빼야 전체 높이가 유지된다.
///
/// 두 버튼이 더 가까운 카드(홈의 인기 명언)는 [spacing]과 [touchWidth]를 함께 줄인다.
/// [touchWidth]가 [spacing]보다 넓으면 누르는 영역이 겹친다.
class CardActions extends StatelessWidget {
  const CardActions({
    super.key,
    required this.heart,
    required this.onShare,
    required this.shareTooltip,
    this.shareKey,
    this.touchWidth = defaultTouchWidth,
    this.spacing = defaultSpacing,
  }) : assert(touchWidth <= spacing);

  static const double defaultTouchWidth = 56;
  static const double defaultSpacing = 23 / 2 + 70 + 18 / 2;
  static const Size touchSize = Size(defaultTouchWidth, 48);
  static const double extraHeight = (48 - 32) / 2;

  final Widget heart;
  final VoidCallback onShare;
  final String shareTooltip;
  final Key? shareKey;

  /// 버튼마다 누르는 영역의 폭
  final double touchWidth;

  /// 하트와 공유 아이콘의 중심 간격
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final buttonSize = Size(touchWidth, touchSize.height);
    return SizedBox(
      width: spacing + touchWidth,
      height: touchSize.height,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          SizedBox.fromSize(size: buttonSize, child: heart),
          IconButton(
            key: shareKey,
            onPressed: onShare,
            padding: EdgeInsets.zero,
            constraints: BoxConstraints.tight(buttonSize),
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: SvgPicture.asset(
              'assets/icon/figma_card_share.svg',
              width: 18,
              height: 20,
            ),
            tooltip: shareTooltip,
          ),
        ],
      ),
    );
  }
}

/// 누르면 명언을 보관하거나 해제하는 하트. 표시는 바로 바뀌고 저장은 뒤에서 한다.
class SavedHeartButton extends StatelessWidget {
  const SavedHeartButton({super.key, required this.quoteId});

  final String? quoteId;

  @override
  Widget build(BuildContext context) {
    final savedQuotes = SavedQuotes.instance;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggle(ScaffoldMessenger.of(context)),
      // LikeButton은 애니메이션 중의 탭을 무시하고 누른 상태를 따로 기억하므로, 탭은 위에서
      // 받고 여기서는 isLiked를 그리는 데만 쓴다.
      child: IgnorePointer(
        child: ListenableBuilder(
          listenable: savedQuotes,
          builder: (context, _) => LikeButton(
            size: 23,
            padding: EdgeInsets.zero,
            likeCountPadding: EdgeInsets.zero,
            // 기본값 1초는 누른 뒤 하트가 늦게 나타난다.
            animationDuration: const Duration(milliseconds: 600),
            isLiked: savedQuotes.contains(quoteId),
            // Figma Like Toggle 활성 색상(#FF8788) 계열로 통일
            circleColor: const CircleColor(
              start: CardHeartIcon.activeColor,
              end: Color(0xFFFF6B6C),
            ),
            bubblesColor: const BubblesColor(
              dotPrimaryColor: CardHeartIcon.activeColor,
              dotSecondaryColor: Color(0xFFFFB3B3),
            ),
            // 해제 시에도 애니메이션이 보이도록 전용 아이콘을 쓴다.
            likeBuilder: (isLiked) => Center(
              child: CardHeartIcon(isLiked: isLiked, identity: quoteId),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggle(ScaffoldMessengerState messenger) async {
    void notify(String message) {
      if (!messenger.mounted) return;
      // 연달아 누르면 안내가 쌓여 늦게까지 이어지므로 마지막 것만 보여준다.
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(message)));
    }

    final quoteId = this.quoteId;
    if (quoteId == null) return notify('명언 ID를 찾을 수 없습니다.');

    final saved = !SavedQuotes.instance.contains(quoteId);
    try {
      await SavedQuotes.instance.setSaved(quoteId, saved);
      notify(saved ? '보관함에 저장되었습니다.' : '보관함에서 삭제되었습니다.');
    } on SavedQuotesUserMissing {
      notify('사용자 정보를 불러오지 못했습니다. 프로필 저장 후 다시 시도해주세요.');
    } catch (error) {
      // 오류 원문에는 요청 주소와 함께 설치 ID(인증 수단)가 들어 있어 화면에 보이지 않는다.
      debugPrint('명언 보관 변경 실패: $error');
      notify('저장하지 못했습니다. 인터넷 연결을 확인하고 다시 시도해주세요.');
    }
  }
}

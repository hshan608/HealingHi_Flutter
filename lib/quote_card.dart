import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'card_actions.dart';
import 'installation_identity.dart';
import 'quote_feed.dart';
import 'quote_share.dart';
import 'request_quote_requester.dart';
import 'resoner_image_helper.dart';
import 'typographic_quotes.dart';

/// [QuoteCard]의 치수와 글자 모양
class QuoteCardStyle {
  const QuoteCardStyle({
    required this.verticalPadding,
    required this.sidePadding,
    required this.avatarSize,
    required this.avatarGap,
    required this.sectionGap,
    required this.nameStyle,
    required this.quoteStyle,
    required this.tagHeight,
    required this.tagPadding,
    required this.tagRadius,
    required this.tagStyle,
    this.actionTouchWidth = CardActions.defaultTouchWidth,
    this.actionSpacing = CardActions.defaultSpacing,
    this.actionOverhang = 0,
  });

  final double verticalPadding;
  final double sidePadding;
  final double avatarSize;
  final double avatarGap;

  /// 저자 → 본문 → 하단 버튼 줄 사이의 간격
  final double sectionGap;
  final TextStyle nameStyle;
  final TextStyle quoteStyle;
  final double tagHeight;
  final double tagPadding;
  final double tagRadius;
  final TextStyle tagStyle;
  final double actionTouchWidth;
  final double actionSpacing;

  /// 공유 버튼의 누르는 영역이 오른쪽 패딩 안으로 들어가는 폭
  final double actionOverhang;

  /// 하트·공유의 누르는 영역이 태그보다 위아래로 큰 만큼. 간격과 패딩에서 뺀다.
  double get _footerExtra => (CardActions.touchSize.height - tagHeight) / 2;

  /// 명언 목록 카드(Figma Main)
  static const list = QuoteCardStyle(
    verticalPadding: 23,
    sidePadding: 16,
    avatarSize: 50,
    avatarGap: 15,
    sectionGap: 18,
    nameStyle: TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w700,
      color: Colors.black,
    ),
    quoteStyle: TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w300,
      color: Color(0xFF414141),
      height: 25 / 18,
      letterSpacing: -0.36,
    ),
    tagHeight: 32,
    tagPadding: 9,
    tagRadius: 18.5,
    tagStyle: TextStyle(
      fontSize: 16,
      color: Color(0xFF9E9E9E),
      fontWeight: FontWeight.w400,
    ),
  );

  /// 홈의 인기 명언 카드(Figma Home). 하트와 공유의 중심 간격은 48.5다.
  static const featured = QuoteCardStyle(
    verticalPadding: 19,
    sidePadding: 20,
    avatarSize: 54,
    avatarGap: 14,
    sectionGap: 16,
    nameStyle: TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w700,
      color: Color(0xFF1A261D),
      height: 30 / 22,
    ),
    quoteStyle: TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w400,
      color: Color(0xFF414641),
      height: 27 / 18,
    ),
    tagHeight: 33,
    tagPadding: 12,
    tagRadius: 16,
    tagStyle: TextStyle(
      fontSize: 14,
      color: Color(0xFF9E9E9E),
      fontWeight: FontWeight.w500,
      height: 19 / 14,
    ),
    actionTouchWidth: 48,
    actionSpacing: 48.5,
    actionOverhang: 10,
  );
}

/// 명언 카드. 홈의 인기 명언과 명언 목록이 함께 쓴다.
///
/// 저자와 본문을 두 번 탭하면 복사하고, 공유에 성공하면 공유 횟수를 올린다.
class QuoteCard extends StatelessWidget {
  const QuoteCard({
    super.key,
    required this.quote,
    required this.feed,
    this.style = QuoteCardStyle.list,
    this.heartKey,
    this.shareKey,
  });

  final Map<String, dynamic> quote;

  /// [quote]가 들어 있는 목록. 신청 명언의 사진과 신청자 표시에 쓴다.
  final QuoteFeed feed;
  final QuoteCardStyle style;
  final Key? heartKey;
  final Key? shareKey;

  String? get _quoteId => (quote['id'] ?? quote['idx'])?.toString();
  String get _author => '${quote['resoner_kr']}';
  String get _content =>
      toTypographicQuotes(quote['text_kr']?.toString() ?? '');
  String? get _imageFile => quote['imagefile']?.toString();
  String? get _authorEng => quote['resoner_eng']?.toString();

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(
      ClipboardData(
        text:
            '“$_content” ─ $_author\n'
            '당신의 하루에 머무는 한마디, 힐링하이\n'
            '(앱 링크)',
      ),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('클립보드에 복사되었습니다!')));
    }
  }

  // 명언 카드를 이미지로 캡처해서 공유 (공용 로직은 quote_share.dart)
  Future<void> _share(BuildContext context) {
    return QuoteShare.shareAsImage(
      context: context,
      author: _author,
      content: _content,
      authorImage: QuoteShare.resolveAuthorImage(
        requestImageUrl: feed.requestImages?[_quoteId],
        imageFile: _imageFile,
        resonerEng: _authorEng,
      ),
      onShared: _incrementShareCount,
    );
  }

  static Future<void> _incrementShareCount() async {
    try {
      await Supabase.instance.client.rpc(
        'increment_share_count',
        params: {'p_device_id': InstallationIdentity.id},
      );
    } catch (error) {
      debugPrint('공유 카운트 업데이트 실패: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final quoteId = _quoteId;
    final tag = quote['tag_kr']?.toString();
    final isOwnRequest = feed.ownRequestIds?.contains(quoteId) ?? false;
    final requestBadge = RequestQuoteRequester.badge(
      isOwn: isOwnRequest,
      label: isOwnRequest
          ? RequestQuoteRequester.ownLabel
          : feed.requesterNicknames?[quoteId],
    );
    // 내 신청 카드는 좌우 테두리 두께만큼 패딩을 줄여 내용 위치를 맞춘다.
    final sidePadding =
        style.sidePadding -
        (isOwnRequest ? RequestQuoteRequester.ownCardBorder.left.width : 0);
    final overhang = EdgeInsets.only(right: style.actionOverhang);

    return Container(
      padding: EdgeInsets.fromLTRB(
        sidePadding,
        style.verticalPadding,
        sidePadding - style.actionOverhang,
        style.verticalPadding - style._footerExtra,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        border: isOwnRequest ? RequestQuoteRequester.ownCardBorder : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 두 번 탭하면 복사한다. 하트·공유 버튼까지 감싸면 버튼을 한 번 눌러도 두 번째
          // 탭을 기다리느라 0.3초 늦게 반응하므로 저자와 본문에만 둔다.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTap: () => _copy(context),
            child: Padding(
              padding: overhang,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _buildAuthorImage(),
                      SizedBox(width: style.avatarGap),
                      // Figma: 이름 → 배지 아이콘 → 배지 텍스트 간격 모두 15
                      ...RequestQuoteRequester.nameWithBadge(
                        name: Text(
                          _author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style.nameStyle,
                        ),
                        badge: requestBadge,
                      ),
                    ],
                  ),
                  SizedBox(height: style.sectionGap),
                  Text(_content, style: style.quoteStyle),
                ],
              ),
            ),
          ),
          SizedBox(height: style.sectionGap - style._footerExtra),
          Row(
            children: [
              if (tag != null && tag.isNotEmpty) _buildTag(tag),
              const Spacer(),
              CardActions(
                heart: SavedHeartButton(key: heartKey, quoteId: quoteId),
                shareKey: shareKey,
                shareTooltip: '이미지로 공유하기',
                onShare: () => _share(context),
                touchWidth: style.actionTouchWidth,
                spacing: style.actionSpacing,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTag(String tag) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: style.tagPadding),
      height: style.tagHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(style.tagRadius),
      ),
      child: Text('# $tag', style: style.tagStyle),
    );
  }

  Widget _buildAuthorImage() {
    final fallback = Icon(
      Icons.person,
      size: style.avatarSize * 0.52,
      color: const Color(0xFFBDBDBD),
    );
    final imagePath = ResonerImageHelper.resolve(_imageFile, _authorEng);
    final requestImageUrl = feed.requestImages?[_quoteId];

    return ClipOval(
      child: Container(
        width: style.avatarSize,
        height: style.avatarSize,
        color: const Color(0xFFF0F0F0),
        // 이미 사진이 있는 저자는 신청 때 올린 사진보다 기존 사진을 우선한다.
        child: imagePath != null
            ? Image.asset(
                imagePath,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => fallback,
              )
            : requestImageUrl != null
            ? Image.network(
                requestImageUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => fallback,
              )
            : fallback,
      ),
    );
  }
}

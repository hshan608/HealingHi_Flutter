import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:like_button/like_button.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'dart:math';
import 'ad_helper.dart';
import 'installation_identity.dart';
import 'quote_share.dart';
import 'request_quote_images.dart';
import 'responsive.dart';
import 'resoner_image_helper.dart';
import 'typographic_quotes.dart';
import 'tutorial.dart';
import 'app_popup.dart';
import 'card_heart_icon.dart';

// Supabase 클라이언트 전역 변수
final supabase = Supabase.instance.client;

/// [pinnedIds]에 해당하는 명언을 맨 앞으로 옮긴다. 나머지 순서는 그대로 유지한다.
@visibleForTesting
List<Map<String, dynamic>> pinQuotesToTop(
  List<Map<String, dynamic>> quotes,
  Set<String> pinnedIds,
) {
  bool isPinned(Map<String, dynamic> quote) =>
      pinnedIds.contains(quote['id']?.toString());
  return [
    ...quotes.where(isPinned),
    ...quotes.where((quote) => !isPinned(quote)),
  ];
}

// 메인 화면
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onInterstitialRequested,
    this.isTutorialActive = false,
  });

  final VoidCallback onInterstitialRequested;

  // 홈 튜토리얼이 표시되는 동안 강조 대상(0번 카드)이 화면에 있도록 목록을 맨 위로 둔다.
  final bool isTutorialActive;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ScrollController _quoteScrollController = ScrollController();
  List<Map<String, dynamic>> _quotes = [];
  bool _isLoading = true;
  String? _deviceId;
  int? _userIdx;
  bool _isSavingLike = false;
  Set<String> _savedQuoteIds = {};
  Map<String, String> _requestQuoteImages = {}; // 'req_42' -> image_url
  Set<String> _ownRequestQuoteIds = {};
  Map<String, String> _requesterNicknames = {}; // 'req_42' -> 신청자 닉네임

  // 게시 안내 팝업을 이미 보여준 내 신청 명언 ID 목록(SharedPreferences 키)
  static const _seenOwnRequestQuoteIdsKey = 'seen_own_request_quote_ids';

  final Set<String> _shownInterstitialKeys = {}; // quote 인덱스와 스크롤 방향별 광고 이력

  @override
  void initState() {
    super.initState();
    ResonerImageHelper.load();
    _loadQuotes();
    _initUserIdentity();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isTutorialActive && !oldWidget.isTutorialActive) {
      _scrollQuotesToTop();
    }
  }

  @override
  void dispose() {
    _quoteScrollController.dispose();
    super.dispose();
  }

  // 튜토리얼 강조 키는 0번 카드에만 붙는다. 튜토리얼 진행 상태를 불러오는 동안 목록을
  // 내렸다면 0번 카드가 해제되어 강조 영역이 버튼이 아닌 기본 좌표에 그려지므로,
  // 튜토리얼이 뜰 때 맨 위로 되돌린다. 빌드 중 스크롤을 피하려고 다음 프레임에 실행한다.
  void _scrollQuotesToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_quoteScrollController.hasClients) return;
      final position = _quoteScrollController.position;
      if (position.pixels != position.minScrollExtent) {
        _quoteScrollController.jumpTo(position.minScrollExtent);
      }
    });
  }

  String _interstitialKey(int quoteIndex, ScrollDirection direction) {
    return '$quoteIndex:${direction.name}';
  }

  // 전면 광고 표시 (quoteIndex와 스크롤 방향 기준 중복 방지)
  void _showInterstitialAd(int quoteIndex, ScrollDirection direction) {
    final interstitialKey = _interstitialKey(quoteIndex, direction);
    if (_shownInterstitialKeys.contains(interstitialKey)) return;

    _shownInterstitialKeys.add(interstitialKey);

    // 광고가 표시되는 시점에 진행 중인 빠른 관성 스크롤을 즉시 멈춘다.
    if (_quoteScrollController.hasClients) {
      _quoteScrollController.jumpTo(_quoteScrollController.offset);
    }

    widget.onInterstitialRequested();
  }

  // Supabase에서 명언 데이터 가져오기 (랜덤 순서)
  Future<void> _loadQuotes() async {
    await ResonerImageHelper.load();
    final requesterNicknamesFuture = _fetchRequesterNicknames();
    try {
      final response = await supabase.from('quotes').select();

      final list = List<Map<String, dynamic>>.from(response);
      list.shuffle(Random());

      // request_quotes는 RLS로 현재 설치 사용자의 신청만 조회된다.
      // 승인된 신청 명언은 quotes 테이블에 req_<id> 형식으로 저장된다.
      final ownRequestQuoteIds = <String>{};
      try {
        final ownRequests = await supabase.from('request_quotes').select('id');
        for (final request in ownRequests as List) {
          final requestId = request['id']?.toString();
          if (requestId != null && requestId.isNotEmpty) {
            ownRequestQuoteIds.add('req_$requestId');
          }
        }
      } catch (error) {
        debugPrint('내가 신청한 명언 ID 로드 실패: $error');
      }

      // 신청 명언 이미지는 부가 정보라, 조회에 실패해도 목록은 그대로 표시한다.
      _requestQuoteImages =
          await RequestQuoteImages.load(list) ?? _requestQuoteImages;
      _requesterNicknames =
          await requesterNicknamesFuture ?? _requesterNicknames;

      // 새로 승인된 내 신청 명언은 처음 확인하는 이번 목록에서만 맨 위에 둔다.
      // 안내 팝업을 닫으면 확인한 것으로 저장되어 다음 로드부터는 무작위 순서에 섞인다.
      final newlyPublishedIds = await _findNewlyPublishedRequests(
        ownRequestQuoteIds,
        list,
      );

      if (!mounted) return;
      setState(() {
        _quotes = pinQuotesToTop(list, newlyPublishedIds);
        _ownRequestQuoteIds = ownRequestQuoteIds;
        _isLoading = false;
      });
      if (newlyPublishedIds.isNotEmpty) {
        _scrollQuotesToTop();
        _notifyNewlyPublishedRequests(newlyPublishedIds);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('데이터를 불러오는데 실패했습니다: $error')));
    }
  }

  // 신청 명언의 신청자 닉네임 조회. 남의 신청·사용자 행은 RLS로 막혀 있어 RPC로만 얻는다.
  // 부가 정보라 실패해도 예외 대신 null을 돌려주고, 호출부는 기존 값을 유지한다.
  Future<Map<String, String>?> _fetchRequesterNicknames() async {
    try {
      final rows = await supabase.rpc('get_quote_requesters') as List;
      return {
        for (final row in rows)
          row['quote_id'].toString(): row['nickname'].toString(),
      };
    } catch (error) {
      debugPrint('신청자 닉네임 조회 실패(목록은 계속 표시): $error');
      return null;
    }
  }

  // 게시(승인)된 내 신청 명언 중 아직 안내하지 않은 ID를 찾는다.
  // 저장값이 없는 첫 실행에는 현재 게시 ID만 저장하고 빈 집합을 돌려준다(기존 사용자 오탐 방지).
  Future<Set<String>> _findNewlyPublishedRequests(
    Set<String> ownRequestQuoteIds,
    List<Map<String, dynamic>> quotes,
  ) async {
    // 대기 중인 신청은 quotes에 없으므로, 실제 게시된 req_ ID만 대상으로 한다.
    final publishedIds = <String>{};
    for (final quote in quotes) {
      final quoteId = quote['id']?.toString();
      if (quoteId != null && ownRequestQuoteIds.contains(quoteId)) {
        publishedIds.add(quoteId);
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getStringList(_seenOwnRequestQuoteIdsKey);
      if (seen == null) {
        await prefs.setStringList(
          _seenOwnRequestQuoteIdsKey,
          publishedIds.toList(),
        );
        return {};
      }
      return publishedIds.difference(seen.toSet());
    } catch (error) {
      debugPrint('새로 게시된 신청 명언 확인 실패: $error');
      return {};
    }
  }

  // Figma Apply Update: 내 신청 명언이 새로 게시(승인)된 것을 처음 확인하면 1회 안내한다.
  Future<void> _notifyNewlyPublishedRequests(
    Set<String> newlyPublishedIds,
  ) async {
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
        message: '신청하신 명언이 힐링 하이에 소개되었어요.\n홈에서 “내가 신청한 명언” 배지로 확인해 보세요.',
        primaryLabel: '확인',
      );
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getStringList(_seenOwnRequestQuoteIdsKey) ?? [];
      await prefs.setStringList(
        _seenOwnRequestQuoteIdsKey,
        {...seen, ...newlyPublishedIds}.toList(),
      );
    } catch (error) {
      debugPrint('신청 명언 게시 안내 실패: $error');
    }
  }

  // 디바이스 ID와 사용자 idx 로드
  Future<void> _initUserIdentity() async {
    try {
      final deviceId = InstallationIdentity.id;
      _deviceId = deviceId;

      final user = await supabase
          .from('users')
          .select('idx')
          .eq('device_id', deviceId)
          .maybeSingle();

      if (user != null && mounted) {
        setState(() {
          _userIdx = _toInt(user['idx']);
        });
        await _loadSavedQuoteIds();
      }
    } catch (e) {
      // 디바이스 정보를 가져오지 못해도 앱 동작에는 영향 없음
      print('사용자 식별자 로드 실패: $e');
    }
  }

  Future<void> _loadSavedQuoteIds() async {
    if (_userIdx == null) return;
    try {
      final userQuotes = await supabase
          .from('users_quotes')
          .select('quotes_id')
          .eq('user_idx', _userIdx!);

      final ids = userQuotes
          .map<String?>((row) => row['quotes_id']?.toString())
          .where((id) => id != null && id.isNotEmpty)
          .cast<String>()
          .toSet();

      if (mounted) {
        setState(() {
          _savedQuoteIds = ids;
        });
      }
    } catch (e) {
      print('저장된 명언 ID 로드 실패: $e');
    }
  }

  Future<void> _toggleUserQuote(String? quoteId) async {
    if (quoteId == null) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('명언 ID를 찾을 수 없습니다.')));
      }
      return;
    }

    if (_isSavingLike) return;
    setState(() {
      _isSavingLike = true;
    });

    try {
      // 사용자 idx가 없으면 다시 시도
      if (_userIdx == null) {
        await _initUserIdentity();
      }

      if (_userIdx == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('사용자 정보를 불러오지 못했습니다. 프로필 저장 후 다시 시도해주세요.'),
            ),
          );
        }
        return;
      }

      final isSaved = _savedQuoteIds.contains(quoteId);

      if (isSaved) {
        // 이미 저장됨 → 삭제
        await supabase
            .from('users_quotes')
            .delete()
            .eq('user_idx', _userIdx!)
            .eq('quotes_id', quoteId);

        if (mounted) {
          setState(() {
            _savedQuoteIds.remove(quoteId);
          });
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('보관함에서 삭제되었습니다.')));
        }
      } else {
        // 저장 안됨 → 추가
        await supabase.from('users_quotes').upsert({
          'user_idx': _userIdx,
          'quotes_id': quoteId,
        }, onConflict: 'user_idx,quotes_id');

        if (mounted) {
          setState(() {
            _savedQuoteIds.add(quoteId);
          });
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('보관함에 저장되었습니다.')));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('저장 중 오류가 발생했습니다: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSavingLike = false;
        });
      }
    }
  }

  String? _extractQuoteId(Map<String, dynamic> quote) {
    final value = quote['id'] ?? quote['idx'];
    if (value == null) return null;
    return value.toString();
  }

  int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }

  // 공유 카운트 증가
  Future<void> _incrementShareCount() async {
    if (_deviceId == null) return;
    try {
      await supabase.rpc(
        'increment_share_count',
        params: {'p_device_id': _deviceId},
      );
    } catch (e) {
      print('공유 카운트 업데이트 실패: $e');
    }
  }

  // 명언 카드를 이미지로 캡처해서 공유 (공용 로직은 quote_share.dart)
  Future<void> _captureAndShareQuoteImage({
    required String author,
    required String content,
    required String? quoteId,
    required String? imageFile,
    required String? resonerEng,
  }) async {
    if (!mounted) return;
    final authorImage = QuoteShare.resolveAuthorImage(
      requestImageUrl: quoteId == null ? null : _requestQuoteImages[quoteId],
      imageFile: imageFile,
      resonerEng: resonerEng,
    );
    await QuoteShare.shareAsImage(
      context: context,
      author: author,
      content: content,
      authorImage: authorImage,
      onShared: _incrementShareCount,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFDDE7DE),
      body: SafeArea(
        bottom: false,
        minimum: const EdgeInsets.only(top: 61),
        child: Column(
          children: [
            const SizedBox(
              height: 43,
              width: double.infinity,
              child: Center(
                child: Text(
                  '오늘의 마음에 머무는 한마디를 만나보세요.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF595959),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 27),
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _quotes.isEmpty
                    ? const Center(
                        child: Text(
                          '명언이 없습니다.\n데이터베이스를 확인해주세요.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadQuotes,
                        child: _buildQuoteListWithAds(),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthorImage({
    required String? quoteId,
    required String? resolvedImagePath,
  }) {
    const fallback = Icon(Icons.person, size: 26, color: Color(0xFFBDBDBD));

    final requestImageUrl = quoteId == null
        ? null
        : _requestQuoteImages[quoteId];

    return ClipOval(
      child: Container(
        width: 50,
        height: 50,
        color: const Color(0xFFF0F0F0),
        child: requestImageUrl != null
            ? Image.network(
                requestImageUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => fallback,
              )
            : resolvedImagePath != null
            ? Image.asset(
                resolvedImagePath,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => fallback,
              )
            : fallback,
      ),
    );
  }

  Widget _buildContentBox(
    String title,
    String content,
    String? quoteId,
    String? tag,
    String? imageFile,
    String? resonerEng,
    bool isTutorialTarget,
  ) {
    final resolvedImagePath =
        quoteId != null && _requestQuoteImages.containsKey(quoteId)
        ? null
        : ResonerImageHelper.resolve(imageFile, resonerEng);
    final isOwnRequest =
        quoteId != null && _ownRequestQuoteIds.contains(quoteId);
    // 내 신청은 파란 배지, 다른 사람의 신청은 닉네임을 넣은 회색 배지로 구분한다.
    final requestBadgeLabel = isOwnRequest
        ? '내가 신청한 명언'
        : _requesterNicknames[quoteId];
    return _AnimatedCardItem(
      child: GestureDetector(
        onDoubleTap: () async {
          await Clipboard.setData(
            ClipboardData(
              text:
                  '“$content” ─ $title\n'
                  '당신의 하루에 머무는 한마디, 힐링하이\n'
                  '(앱 링크)',
            ),
          );
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('클립보드에 복사되었습니다!')));
          }
        },
        child: Container(
          key: isTutorialTarget ? TutorialTargets.homeCard : null,
          margin: const EdgeInsets.only(bottom: 18),
          padding: EdgeInsets.symmetric(
            horizontal: isOwnRequest ? 12 : 16,
            vertical: 23,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(25),
            border: isOwnRequest
                ? const Border(
                    left: BorderSide(color: Color(0xFF538CD2), width: 4),
                    right: BorderSide(color: Color(0xFF538CD2), width: 4),
                  )
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 상단: 프로필 이미지 + 저자명
              Row(
                children: [
                  _buildAuthorImage(
                    quoteId: quoteId,
                    resolvedImagePath: resolvedImagePath,
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  if (requestBadgeLabel != null) ...[
                    // Figma: 이름 → 배지 아이콘 → 배지 텍스트 간격 모두 15
                    const SizedBox(width: 15),
                    SvgPicture.asset(
                      'assets/icon/figma_requested.svg',
                      width: 12.5,
                      height: 14.5,
                      colorFilter: isOwnRequest
                          ? null
                          : const ColorFilter.mode(
                              Color(0xFFD2D2D2),
                              BlendMode.srcIn,
                            ),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      // 자동 생성 닉네임(최대 12자)은 살짝 줄여 한 줄에 모두 보이고,
                      // 직접 지은 더 긴 닉네임(최대 30자)은 150에서 말줄임한다.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 150),
                          child: Text(
                            requestBadgeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: isOwnRequest
                                  ? const Color(0xFF538CD2)
                                  : const Color(0xFFA6A6A6),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 18),
              // 명언 텍스트
              Text(
                content,
                textAlign: TextAlign.left,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w300,
                  color: Color(0xFF414141),
                  height: 25 / 18,
                  letterSpacing: -0.36,
                ),
              ),
              const SizedBox(height: 18),
              // 하단: 태그 + 좋아요/공유 버튼
              Row(
                children: [
                  // 태그
                  if (tag != null && tag.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F5F5),
                        borderRadius: BorderRadius.circular(18.5),
                      ),
                      child: Text(
                        '# $tag',
                        style: const TextStyle(
                          fontSize: 16,
                          color: Color(0xFF9E9E9E),
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  const Spacer(),
                  SizedBox(
                    width: 130,
                    height: 32,
                    child: Row(
                      children: [
                        LikeButton(
                          key: isTutorialTarget
                              ? TutorialTargets.homeLike
                              : null,
                          size: 23,
                          padding: EdgeInsets.zero,
                          likeCountPadding: EdgeInsets.zero,
                          isLiked:
                              quoteId != null &&
                              _savedQuoteIds.contains(quoteId),
                          // Figma Like Toggle 활성 색상(#FF8788) 계열로 통일
                          circleColor: const CircleColor(
                            start: Color(0xFFFF8788),
                            end: Color(0xFFFF6B6C),
                          ),
                          bubblesColor: const BubblesColor(
                            dotPrimaryColor: Color(0xFFFF8788),
                            dotSecondaryColor: Color(0xFFFFB3B3),
                          ),
                          // 해제 시에도 애니메이션이 보이도록 전용 아이콘을 쓴다.
                          likeBuilder: (bool isLiked) {
                            return Center(
                              child: CardHeartIcon(
                                isLiked: isLiked,
                                identity: quoteId,
                              ),
                            );
                          },
                          onTap: (bool isLiked) async {
                            await _toggleUserQuote(quoteId);
                            return !isLiked;
                          },
                        ),
                        const SizedBox(width: 70),
                        IconButton(
                          key: isTutorialTarget
                              ? TutorialTargets.homeShare
                              : null,
                          onPressed: () {
                            _captureAndShareQuoteImage(
                              author: title,
                              content: content,
                              quoteId: quoteId,
                              imageFile: imageFile,
                              resonerEng: resonerEng,
                            );
                          },
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 18,
                            height: 20,
                          ),
                          style: IconButton.styleFrom(
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: SvgPicture.asset(
                            'assets/icon/figma_card_share.svg',
                            width: 18,
                            height: 20,
                          ),
                          tooltip: '이미지로 공유하기',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 5개 카드마다 배너 광고, 30번째 명언마다 전면 광고를 삽입한 리스트
  Widget _buildQuoteListWithAds() {
    const int bannerFrequency = 5; // 명언 5개당 배너 광고 1회
    const int interstitialFrequency = 30; // 명언 30개마다 전면 광고 1회
    final int adCount = _quotes.length ~/ bannerFrequency;
    final int totalItems = _quotes.length + adCount;

    return ListView.builder(
      controller: _quoteScrollController,
      padding: const EdgeInsets.symmetric(vertical: 5),
      itemCount: totalItems,
      itemBuilder: (context, listIndex) {
        // 배너 광고 슬롯 여부
        final bool isBannerAd = (listIndex + 1) % (bannerFrequency + 1) == 0;
        if (isBannerAd) {
          return const _BannerAdWidget();
        }

        final int quoteIndex = listIndex - (listIndex ~/ (bannerFrequency + 1));
        if (quoteIndex >= _quotes.length) return const SizedBox.shrink();

        // 30번째 명언마다 전면 광고 트리거 (29, 59, 89 ... 번째 인덱스)
        final scrollDirection = _quoteScrollController.hasClients
            ? _quoteScrollController.position.userScrollDirection
            : ScrollDirection.idle;
        final interstitialKey = _interstitialKey(quoteIndex, scrollDirection);
        if (quoteIndex > 0 &&
            (quoteIndex + 1) % interstitialFrequency == 0 &&
            scrollDirection != ScrollDirection.idle &&
            !_shownInterstitialKeys.contains(interstitialKey)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showInterstitialAd(quoteIndex, scrollDirection);
          });
        }

        final quote = _quotes[quoteIndex];
        final quoteId = _extractQuoteId(quote);
        return _buildContentBox(
          '${quote['resoner_kr']}',
          toTypographicQuotes(quote['text_kr']?.toString() ?? ''),
          quoteId,
          quote['tag_kr']?.toString(),
          quote['imagefile']?.toString(),
          quote['resoner_eng']?.toString(),
          quoteIndex == 0,
        );
      },
    );
  }
}

class _AnimatedCardItem extends StatefulWidget {
  final Widget child;
  const _AnimatedCardItem({required this.child});

  @override
  State<_AnimatedCardItem> createState() => _AnimatedCardItemState();
}

class _AnimatedCardItemState extends State<_AnimatedCardItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.15),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _slideAnimation,
      child: FadeTransition(opacity: _fadeAnimation, child: widget.child),
    );
  }
}

// 배너 광고 위젯
class _BannerAdWidget extends StatefulWidget {
  const _BannerAdWidget();

  @override
  State<_BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends State<_BannerAdWidget> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    BannerAd(
      adUnitId: AdHelper.bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted) {
            setState(() {
              _bannerAd = ad as BannerAd;
              _isLoaded = true;
            });
          }
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
        },
      ),
    ).load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isLoaded || _bannerAd == null) return const SizedBox.shrink();
    // 광고는 규격 크기(320×50)를 그대로 유지해야 하므로 앱 전체 비율 스케일에서 제외한다.
    return Container(
      margin: const EdgeInsets.only(bottom: 16.0),
      alignment: Alignment.center,
      child: AppScale.unscaled(
        context,
        size: Size(
          _bannerAd!.size.width.toDouble(),
          _bannerAd!.size.height.toDouble(),
        ),
        child: AdWidget(ad: _bannerAd!),
      ),
    );
  }
}

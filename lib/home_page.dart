import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'keyword_bubbles.dart';
import 'published_request_notice.dart';
import 'quote_card.dart';
import 'quote_feed.dart';
import 'quote_keywords.dart';
import 'quote_list_page.dart';
import 'resoner_image_helper.dart';
import 'saved_quotes.dart';
import 'tutorial.dart';

/// 명언 탭. 인기 명언과 키워드 버블을 보여주고(Figma Home), 누르면 명언 목록을 연다.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onInterstitialRequested,
    this.isTutorialActive = false,
  });

  final VoidCallback onInterstitialRequested;

  // 홈 튜토리얼이 표시되는 동안 강조 대상이 화면에 있도록 목록을 닫고 맨 위로 둔다.
  final bool isTutorialActive;

  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ScrollController _scrollController = ScrollController();
  QuoteFeed? _feed;
  bool _isLoading = true;
  bool _isListOpen = false;
  String? _openedTag; // 목록을 열 때 고른 키워드. null이면 전체

  @override
  void initState() {
    super.initState();
    _loadFeed();
    SavedQuotes.instance.preload();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isTutorialActive && !oldWidget.isTutorialActive) {
      _isListOpen = false;
      _scrollToTop();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  // 튜토리얼 진행 상태를 불러오는 동안 화면을 내렸으면 강조 대상이 밖에 있으므로, 튜토리얼이
  // 뜰 때 맨 위로 되돌린다. 빌드 중 스크롤을 피하려고 다음 프레임에 실행한다.
  void _scrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) _scrollController.jumpTo(0);
    });
  }

  // [refresh]면 저장된 목록 대신 서버에서 다시 받는다.
  Future<void> _loadFeed({bool refresh = false}) async {
    await ResonerImageHelper.load();
    try {
      final feed = await QuoteFeed.load(refresh: refresh);
      if (!mounted) return;
      setState(() {
        _feed = feed.fillMissingFrom(_feed);
        _isLoading = false;
      });

      final newlyPublishedIds = await PublishedRequestNotice.findNew(feed);
      if (!mounted || newlyPublishedIds.isEmpty) return;
      await PublishedRequestNotice.show(context, newlyPublishedIds);
    } catch (error) {
      debugPrint('홈 명언 조회 실패: $error');
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('명언을 불러오지 못했습니다. 인터넷 연결을 확인해 주세요.')),
      );
    }
  }

  void _openList({String? tag}) {
    setState(() {
      _openedTag = tag;
      _isListOpen = true;
    });
  }

  void _closeList() {
    setState(() => _isListOpen = false);
    // 목록에서 새로고침했다면 그 결과를 홈에도 반영한다.
    _loadFeed();
  }

  /// 인기 명언. 좋아요가 없거나 집계를 받지 못했으면 날짜마다 바뀌는 명언을 고른다.
  ({Map<String, dynamic> quote, bool isPopular})? _pickFeatured(
    QuoteFeed feed,
  ) {
    if (feed.quotes.isEmpty) return null;
    final popularId = feed.popularity?.popularQuoteId;
    for (final quote in feed.quotes) {
      if (popularId != null && quote['id']?.toString() == popularId) {
        return (quote: quote, isPopular: true);
      }
    }
    final now = HomeScreen.now();
    final day = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(2026)).inDays;
    return (quote: feed.quotes[day % feed.quotes.length], isPopular: false);
  }

  @override
  Widget build(BuildContext context) {
    // 목록이 열려 있을 때의 뒤로 가기는 앱을 닫지 않고 홈으로 돌아온다.
    return PopScope<Object?>(
      canPop: !_isListOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isListOpen) _closeList();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 돌아왔을 때 스크롤 위치가 그대로이도록 홈은 숨기기만 한다.
          Offstage(offstage: _isListOpen, child: _buildOverview()),
          if (_isListOpen)
            QuoteListScreen(
              initialTag: _openedTag,
              onBack: _closeList,
              onInterstitialRequested: widget.onInterstitialRequested,
            ),
        ],
      ),
    );
  }

  Widget _buildOverview() {
    return Scaffold(
      backgroundColor: const Color(0xFFDDE7DE),
      body: SafeArea(
        bottom: false,
        minimum: const EdgeInsets.only(top: 61),
        child: Column(
          children: [
            const SizedBox(
              height: 43,
              child: Center(
                child: Text(
                  '오늘은 어떤 이야기가 필요하신가요?',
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
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: () => _loadFeed(refresh: true),
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
                        child: _buildContent(),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final feed = _feed;
    final featured = feed == null ? null : _pickFeatured(feed);
    if (feed == null || featured == null) {
      return const Padding(
        padding: EdgeInsets.only(top: 200),
        child: Center(
          child: Text(
            '명언을 불러오지 못했습니다.\n화면을 아래로 당겨 다시 시도해 주세요.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionTitle(
          featured.isPopular ? '이번 주 인기 명언' : '오늘의 명언',
          color: const Color(0xFF414141),
        ),
        const SizedBox(height: 13),
        QuoteCard(
          key: TutorialTargets.homeCard,
          quote: featured.quote,
          feed: feed,
          style: QuoteCardStyle.featured,
          heartKey: TutorialTargets.homeLike,
          shareKey: TutorialTargets.homeShare,
        ),
        const SizedBox(height: 28),
        Row(
          children: [
            _buildSectionTitle('키워드별 명언', color: Colors.black),
            const SizedBox(width: 10),
            const Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  '키워드를 선택해 관련 명언을 살펴보세요.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 20 / 13,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF606060),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Column(
          key: TutorialTargets.homeKeywords,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: QuoteKeyword.mapSize.height,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(25),
              ),
              // 목록에 가려진 동안에는 버블만 멈춘다. 홈 전체를 멈추면 방금 누른 버튼의
              // 물결 효과가 끝나지 않아, 다른 메뉴로 옮겨도 홈이 버려지지 않는다.
              child: TickerMode(
                enabled: !_isListOpen,
                child: KeywordBubbles(
                  tags: QuoteKeyword.tagsOf(feed.quotes),
                  likes: feed.popularity?.tagLikes ?? const {},
                  onSelected: (tag) => _openList(tag: tag),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _buildBrowseAllButton(),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title, {required Color color}) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 21,
        height: 29 / 21,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    );
  }

  Widget _buildBrowseAllButton() {
    return Material(
      color: const Color(0xFF81A684),
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: _openList,
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                '모든 명언 둘러보기',
                style: TextStyle(
                  fontSize: 17,
                  height: 24 / 17,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              SvgPicture.asset(
                'assets/icon/figma_arrow_right.svg',
                width: 20,
                height: 20,
                excludeFromSemantics: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

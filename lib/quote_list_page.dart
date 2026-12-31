import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_helper.dart';
import 'published_request_notice.dart';
import 'quote_card.dart';
import 'quote_feed.dart';
import 'quote_keywords.dart';
import 'resoner_image_helper.dart';
import 'responsive.dart';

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

/// 키워드별로 골라 볼 수 있는 명언 목록(Figma Main). 홈에서 연다.
class QuoteListScreen extends StatefulWidget {
  const QuoteListScreen({
    super.key,
    required this.onBack,
    required this.onInterstitialRequested,
    this.initialTag,
  });

  final VoidCallback onBack;
  final VoidCallback onInterstitialRequested;

  /// 처음에 고른 키워드. `null`이면 전체다.
  final String? initialTag;

  @override
  State<QuoteListScreen> createState() => _QuoteListScreenState();
}

class _QuoteListScreenState extends State<QuoteListScreen> {
  final ScrollController _quoteScrollController = ScrollController();
  QuoteFeed? _feed;
  List<Map<String, dynamic>> _quotes = []; // 섞은 순서의 전체 명언
  List<Map<String, dynamic>> _visibleQuotes = []; // 고른 키워드의 명언
  List<String> _tags = [];
  late String? _selectedTag = widget.initialTag;
  bool _isLoading = true;

  final Set<int> _shownInterstitialIndexes = {}; // 전면 광고를 이미 요청한 quote 인덱스

  @override
  void initState() {
    super.initState();
    _loadQuotes();
  }

  @override
  void dispose() {
    _quoteScrollController.dispose();
    super.dispose();
  }

  // 전면 광고 표시 (quoteIndex 기준 중복 방지)
  void _showInterstitialAd(int quoteIndex) {
    if (!_shownInterstitialIndexes.add(quoteIndex)) return;

    // 광고가 표시되는 시점에 진행 중인 빠른 관성 스크롤을 즉시 멈춘다.
    if (_quoteScrollController.hasClients) {
      _quoteScrollController.jumpTo(_quoteScrollController.offset);
    }

    widget.onInterstitialRequested();
  }

  // 명언 데이터 가져오기 (랜덤 순서). [refresh]면 저장된 목록 대신 서버에서 다시 받는다.
  Future<void> _loadQuotes({bool refresh = false}) async {
    await ResonerImageHelper.load();
    try {
      final feed = await QuoteFeed.load(refresh: refresh);
      if (!mounted) return;
      final shuffled = [...feed.quotes]..shuffle(Random());
      setState(() {
        _feed = feed.fillMissingFrom(_feed);
        _quotes = pinQuotesToTop(
          shuffled,
          PublishedRequestNotice.takePinnedIds(),
        );
        _tags = QuoteKeyword.tagsOf(feed.quotes);
        // 고른 키워드의 명언이 모두 사라졌으면 빈 목록 대신 전체를 보여준다.
        if (!_tags.contains(_selectedTag)) _selectedTag = null;
        _visibleQuotes = _filter(_selectedTag);
        _isLoading = false;
      });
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

  List<Map<String, dynamic>> _filter(String? tag) => tag == null
      ? _quotes
      : _quotes.where((quote) => QuoteKeyword.tagOf(quote) == tag).toList();

  void _selectTag(String? tag) {
    if (tag == _selectedTag) return;
    if (_quoteScrollController.hasClients) _quoteScrollController.jumpTo(0);
    setState(() {
      _selectedTag = tag;
      _visibleQuotes = _filter(tag);
    });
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
            _buildHeader(),
            if (_tags.isNotEmpty)
              QuoteTagFilter(
                tags: _tags,
                selectedTag: _selectedTag,
                onSelected: _selectTag,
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
                        onRefresh: () => _loadQuotes(refresh: true),
                        child: _buildQuoteListWithAds(),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return SizedBox(
      height: 43,
      child: Stack(
        children: [
          const Center(
            child: Text(
              '마음에 머무는 한마디를 만나보세요.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF595959),
              ),
            ),
          ),
          // Figma "뒤로 가기": 44×43 터치 영역 안에 28×27 흰 원
          Positioned(
            left: 14,
            top: 0,
            bottom: 0,
            width: 44,
            child: Semantics(
              button: true,
              label: '뒤로 가기',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onBack,
                child: Center(
                  child: Container(
                    width: 28,
                    height: 27,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: SvgPicture.asset(
                      'assets/icon/figma_back.svg',
                      width: 22,
                      height: 22,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 5개 카드마다 배너 광고, 50번째 명언마다 전면 광고를 삽입한 리스트
  Widget _buildQuoteListWithAds() {
    const int bannerFrequency = 5; // 명언 5개당 배너 광고 1회
    const int interstitialFrequency = 50; // 명언 50개마다 전면 광고 1회
    final quotes = _visibleQuotes;
    final int adCount = quotes.length ~/ bannerFrequency;
    final int totalItems = quotes.length + adCount;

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
        if (quoteIndex >= quotes.length) return const SizedBox.shrink();

        // 50번째 명언마다 전면 광고 트리거 (49, 99, 149 ... 번째 인덱스)
        // 목록을 아래로 내릴 때(reverse)만 표시하고, 위로 올릴 때는 표시하지 않는다.
        final isScrollingDown =
            _quoteScrollController.hasClients &&
            _quoteScrollController.position.userScrollDirection ==
                ScrollDirection.reverse;
        if (isScrollingDown &&
            (quoteIndex + 1) % interstitialFrequency == 0 &&
            !_shownInterstitialIndexes.contains(quoteIndex)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _showInterstitialAd(quoteIndex);
          });
        }

        final quote = quotes[quoteIndex];
        // 키워드를 바꾸면 같은 자리에 다른 명언이 오므로 카드 상태를 명언별로 나눈다.
        return _AnimatedCardItem(
          key: ValueKey(quote['id']),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: QuoteCard(quote: quote, feed: _feed!),
          ),
        );
      },
    );
  }
}

/// 키워드 태그 버튼(Figma "키워드 목록"). 한 줄에 네 개씩 같은 폭으로 놓는다.
class QuoteTagFilter extends StatelessWidget {
  const QuoteTagFilter({
    super.key,
    required this.tags,
    required this.selectedTag,
    required this.onSelected,
  });

  final List<String> tags;
  final String? selectedTag;

  /// `null`은 전체다.
  final ValueChanged<String?> onSelected;

  static const int _columns = 4;

  // 버튼 높이는 36, 줄 간격은 8이다. 누르기 쉽도록 간격까지 누르는 영역에 넣는다.
  static const double _buttonHeight = 36;
  static const double _rowGap = 8;

  @override
  Widget build(BuildContext context) {
    final options = <String?>[null, ...tags];
    return Padding(
      // Figma: 위 10 → 버튼 → 아래 11. 누르는 영역이 위아래로 넓어진 만큼 뺀다.
      padding: const EdgeInsets.fromLTRB(
        27,
        10 - _rowGap / 2,
        27,
        11 - _rowGap / 2,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var start = 0; start < options.length; start += _columns)
            Row(
              children: [
                for (var column = 0; column < _columns; column++) ...[
                  if (column > 0) const SizedBox(width: 8),
                  // 마지막 줄이 네 개보다 적으면 남은 칸을 비워 버튼 폭을 맞춘다.
                  Expanded(
                    child: start + column < options.length
                        ? _buildButton(options[start + column])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildButton(String? tag) {
    final isSelected = tag == selectedTag;
    return Semantics(
      button: true,
      selected: isSelected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelected(tag),
        child: Container(
          height: _buttonHeight,
          margin: const EdgeInsets.symmetric(vertical: _rowGap / 2),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF81A684)
                : const Color(0xFFEDF3ED),
            borderRadius: BorderRadius.circular(18),
            border: isSelected
                ? null
                : Border.all(color: const Color(0xFFC9D8CA)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              tag == null ? '전체' : '#$tag',
              maxLines: 1,
              style: TextStyle(
                fontSize: 14,
                height: 20 / 14,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? Colors.white : const Color(0xFF265735),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnimatedCardItem extends StatefulWidget {
  final Widget child;
  const _AnimatedCardItem({super.key, required this.child});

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
    _loadBannerAd();
  }

  Future<void> _loadBannerAd() async {
    if (!await AdHelper.ensureInitialized() || !mounted) return;

    // 불러오는 중에 화면을 벗어나도 dispose()에서 해제되도록 요청 전에 보관한다.
    final bannerAd = _bannerAd = BannerAd(
      adUnitId: AdHelper.bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _isLoaded = true);
        },
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    );
    await bannerAd.load();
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

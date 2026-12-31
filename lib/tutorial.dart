import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'installation_identity.dart';
import 'nickname_generator.dart';

enum TutorialSection {
  home('home_v2'),
  search('search_v1'),
  bookmarks('bookmarks_v1'),
  profile('profile_v2');

  const TutorialSection(this.storageKey);

  final String storageKey;
}

class TutorialTargets {
  TutorialTargets._();

  static final homeCard = GlobalKey(debugLabel: 'tutorial_home_card');
  static final homeLike = GlobalKey(debugLabel: 'tutorial_home_like');
  static final homeShare = GlobalKey(debugLabel: 'tutorial_home_share');
  // 키워드 버블 지도와 "모든 명언 둘러보기" 버튼
  static final homeKeywords = GlobalKey(debugLabel: 'tutorial_home_keywords');
  static final searchTabs = GlobalKey(debugLabel: 'tutorial_search_tabs');
  static final searchField = GlobalKey(debugLabel: 'tutorial_search_field');
  // 보관함 탭 전체. 탭 강조 영역이 탭 밖(본문 쪽·홈 인디케이터 쪽)으로 번지지 않도록 경계로 쓴다.
  static final bookmarkTab = GlobalKey(debugLabel: 'tutorial_bookmark_tab');
  // 보관함 탭의 아이콘·라벨 묶음. 탭 강조 영역의 가로 범위를 이 크기에 맞춘다.
  static final bookmarkTabContent = GlobalKey(
    debugLabel: 'tutorial_bookmark_tab_content',
  );
  static final bookmarkLike = GlobalKey(debugLabel: 'tutorial_bookmark_like');
  static final profileTitle = GlobalKey(debugLabel: 'tutorial_profile_title');
  static final profileImage = GlobalKey(debugLabel: 'tutorial_profile_image');
  static final profileName = GlobalKey(debugLabel: 'tutorial_profile_name');
  static final profileShareLevel = GlobalKey(
    debugLabel: 'tutorial_profile_share_level',
  );
  static final profileAchievement = GlobalKey(
    debugLabel: 'tutorial_profile_achievement',
  );
  // 공유 등급 제목 옆 도움말 아이콘. 탭하면 공유 랭킹 시트가 열린다.
  static final profileLeaderboard = GlobalKey(
    debugLabel: 'tutorial_profile_leaderboard',
  );
}

class TutorialProgressStore {
  TutorialProgressStore(this._client);

  final SupabaseClient _client;
  String? _deviceId;

  Future<Map<String, bool>> load() async {
    _deviceId = await _readDeviceId();
    if (_deviceId == null) return <String, bool>{};

    try {
      final user = await _client
          .from('users')
          .select('tutorial_progress')
          .eq('device_id', _deviceId!)
          .maybeSingle();
      return _asProgress(user?['tutorial_progress']);
    } catch (error) {
      debugPrint('튜토리얼 진행 상태를 불러오지 못했습니다: $error');
      return <String, bool>{};
    }
  }

  Future<void> save(Map<String, bool> progress) async {
    final deviceId = _deviceId ?? await _readDeviceId();
    if (deviceId == null) return;
    _deviceId = deviceId;

    final payload = <String, dynamic>{
      'device_id': deviceId,
      'tutorial_progress': progress,
    };

    try {
      final existingUser = await _client
          .from('users')
          .select('idx')
          .eq('device_id', deviceId)
          .maybeSingle();

      if (existingUser == null) {
        payload.addAll(<String, dynamic>{
          'user_id': generateNickname(deviceId),
          'language': 'kor',
        });
        await _client.from('users').upsert(payload, onConflict: 'device_id');
      } else {
        await _client
            .from('users')
            .update(<String, dynamic>{'tutorial_progress': progress})
            .eq('device_id', deviceId);
      }
    } catch (error) {
      debugPrint('튜토리얼 진행 상태를 저장하지 못했습니다: $error');
      rethrow;
    }
  }

  Map<String, bool> _asProgress(dynamic value) {
    if (value is! Map) return <String, bool>{};
    return value.map<String, bool>(
      (dynamic key, dynamic item) =>
          MapEntry<String, bool>(key.toString(), item == true),
    );
  }

  Future<String?> _readDeviceId() async {
    return InstallationIdentity.id;
  }
}

class TutorialOverlay extends StatefulWidget {
  const TutorialOverlay({
    super.key,
    required this.section,
    required this.stepIndex,
    required this.onNext,
    required this.onSkip,
  });

  final TutorialSection section;
  final int stepIndex;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  State<TutorialOverlay> createState() => _TutorialOverlayState();
}

class _TutorialOverlayState extends State<TutorialOverlay> {
  final GlobalKey _overlayKey = GlobalKey(debugLabel: 'tutorial_overlay');
  Timer? _targetRefreshTimer;
  Rect? _measuredTarget;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollStepIntoView();
      _refreshTarget();
    });
    _targetRefreshTimer = Timer.periodic(
      const Duration(milliseconds: 120),
      (_) => _refreshTarget(),
    );
  }

  @override
  void didUpdateWidget(TutorialOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section ||
        oldWidget.stepIndex != widget.stepIndex) {
      _measuredTarget = null;
      _refreshTarget();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollStepIntoView(),
      );
    }
  }

  /// 강조 대상 아래쪽이 스크롤 영역 밖(하단 메뉴 밑)에 있으면 여백 16을 두고 보이게 올린다.
  /// 오버레이가 120ms마다 위치를 다시 재므로 스크롤 중에도 강조 영역이 따라간다.
  void _scrollStepIntoView() {
    if (!mounted) return;
    final steps = _stepsFor(widget.section);
    final step = steps[widget.stepIndex.clamp(0, steps.length - 1)];
    final targetContext = step.scrollIntoViewKey?.currentContext;
    if (targetContext == null) return;
    final scrollable = Scrollable.maybeOf(targetContext);
    final targetBox = targetContext.findRenderObject() as RenderBox?;
    final viewportBox = scrollable?.context.findRenderObject() as RenderBox?;
    if (scrollable == null ||
        targetBox == null ||
        viewportBox == null ||
        !targetBox.hasSize ||
        !viewportBox.hasSize) {
      return;
    }
    // 같은 스케일 트리 안의 상대 좌표라 AppScale 배율의 영향을 받지 않는다.
    final targetBottom = targetBox
        .localToGlobal(Offset(0, targetBox.size.height), ancestor: viewportBox)
        .dy;
    final overflow = targetBottom + 16 - viewportBox.size.height;
    if (overflow <= 0) return;
    final position = scrollable.position;
    position.animateTo(
      (position.pixels + overflow).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _targetRefreshTimer?.cancel();
    super.dispose();
  }

  void _refreshTarget() {
    if (!mounted) return;
    final steps = _stepsFor(widget.section);
    final safeStepIndex = widget.stepIndex.clamp(0, steps.length - 1);
    final measured = _measureTarget(steps[safeStepIndex]);
    if (measured == null || measured == _measuredTarget) return;
    setState(() => _measuredTarget = measured);
  }

  Rect? _measureTarget(_TutorialStep step) {
    final overlayBox =
        _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    if (overlayBox == null || !overlayBox.hasSize) return null;

    Rect? combined;
    for (final targetKey in step.targetKeys) {
      final targetBox =
          targetKey.currentContext?.findRenderObject() as RenderBox?;
      if (targetBox == null || !targetBox.hasSize || !targetBox.attached) {
        continue;
      }
      final globalTopLeft = targetBox.localToGlobal(Offset.zero);
      final localTopLeft = overlayBox.globalToLocal(globalTopLeft);
      final rect = localTopLeft & targetBox.size;
      combined = combined == null ? rect : combined.expandToInclude(rect);
    }

    if (combined == null) return null;
    final fixedSize = step.fixedTargetSize;
    var padded = fixedSize != null
        ? Rect.fromCenter(
            center: combined.center,
            width: fixedSize.width,
            height: fixedSize.height,
          )
        : combined.inflate(step.targetPadding);
    // 경계 위젯이 지정된 단계는 패딩까지 포함한 강조 영역을 그 위젯 사각형 안으로 제한한다.
    final bounds = _measureBounds(step.boundsKey, overlayBox);
    if (bounds != null) {
      padded = padded.intersect(step.boundsInsets.deflateRect(bounds));
    }
    final clipped = padded.intersect(Offset.zero & overlayBox.size);
    return clipped.isEmpty ? null : clipped;
  }

  Rect? _measureBounds(GlobalKey? boundsKey, RenderBox overlayBox) {
    if (boundsKey == null) return null;
    final boundsBox =
        boundsKey.currentContext?.findRenderObject() as RenderBox?;
    if (boundsBox == null || !boundsBox.hasSize || !boundsBox.attached) {
      return null;
    }
    final localTopLeft = overlayBox.globalToLocal(
      boundsBox.localToGlobal(Offset.zero),
    );
    return localTopLeft & boundsBox.size;
  }

  @override
  Widget build(BuildContext context) {
    final steps = _stepsFor(widget.section);
    final safeStepIndex = widget.stepIndex.clamp(0, steps.length - 1);
    final step = steps[safeStepIndex];
    final isLast = safeStepIndex == steps.length - 1;

    return Positioned.fill(
      child: Material(
        color: Colors.transparent,
        child: SizedBox.expand(
          key: _overlayKey,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              final safeTop = MediaQuery.paddingOf(context).top;
              final target =
                  _measuredTarget ?? step.fallbackTarget(size, safeTop);
              final calloutWidth = (size.width - 48).clamp(0.0, 420.0);
              final calloutTop = step.calloutTop(size, safeTop, target);

              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _SpotlightPainter(target)),
                  ),
                  Positioned.fromRect(
                    rect: target,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.9),
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 24,
                    top: calloutTop,
                    width: calloutWidth,
                    child: _TutorialCallout(
                      number: safeStepIndex + 1,
                      title: step.title,
                      description: step.description,
                      stepIndex: safeStepIndex,
                      stepCount: steps.length,
                      buttonLabel: isLast ? '확인' : '다음',
                      onPressed: widget.onNext,
                    ),
                  ),
                  // 건너뛰기는 항상 최상위에 둔다. 프로필 화면처럼 상단 문구가 버튼
                  // 아래까지 이어지는 경우 반투명 배경이면 글자가 비쳐 문구가 버튼
                  // 위에 있는 것처럼 보이므로, 아래가 비치지 않는 불투명 배경을 쓴다.
                  Positioned(
                    top: safeTop + 10,
                    right: 14,
                    child: TextButton(
                      key: const ValueKey('tutorial_skip_button'),
                      onPressed: widget.onSkip,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: const Color(0xFF292929),
                        shape: const StadiumBorder(),
                      ),
                      child: const Text('건너뛰기'),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TutorialCallout extends StatelessWidget {
  const _TutorialCallout({
    required this.number,
    required this.title,
    required this.description,
    required this.stepIndex,
    required this.stepCount,
    required this.buttonLabel,
    required this.onPressed,
  });

  final int number;
  final String title;
  final String description;
  final int stepIndex;
  final int stepCount;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFF81A684),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$number',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xFF292929),
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      description,
                      style: const TextStyle(
                        color: Color(0xFF626262),
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              ...List<Widget>.generate(
                stepCount,
                (index) => AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: index == stepIndex ? 18 : 6,
                  height: 6,
                  margin: const EdgeInsets.only(right: 5),
                  decoration: BoxDecoration(
                    color: index == stepIndex
                        ? const Color(0xFF81A684)
                        : const Color(0xFFD6D6D6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const Spacer(),
              FilledButton(
                onPressed: onPressed,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF81A684),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(76, 40),
                ),
                child: Text(buttonLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter(this.target);

  final Rect target;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Colors.black.withValues(alpha: 0.56),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(target, const Radius.circular(18)),
      Paint()..blendMode = BlendMode.clear,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpotlightPainter oldDelegate) =>
      oldDelegate.target != target;
}

class _TutorialStep {
  const _TutorialStep({
    required this.title,
    required this.description,
    required this.targetKeys,
    required this.fallbackTarget,
    required this.calloutTop,
    this.targetPadding = 0,
    this.fixedTargetSize,
    this.boundsKey,
    this.boundsInsets = EdgeInsets.zero,
    this.scrollIntoViewKey,
  });

  final String title;
  final String description;
  final List<GlobalKey> targetKeys;
  final Rect Function(Size size, double safeTop) fallbackTarget;
  final double Function(Size size, double safeTop, Rect target) calloutTop;
  final double targetPadding;

  /// 강조 영역을 측정 사각형의 중심 기준 이 크기로 고정한다. 지정하면 [targetPadding]은
  /// 쓰지 않는다. 위젯 자체 크기가 달라도(홈 하트 `LikeButton`은 빈 카운트 영역 때문에
  /// 23×32로 측정된다) 버튼마다 같은 영역이 그려진다.
  final Size? fixedTargetSize;

  /// 강조 영역(패딩 포함)을 이 위젯의 사각형 안으로 제한한다. 없으면 제한하지 않는다.
  final GlobalKey? boundsKey;

  /// [boundsKey] 사각형을 이만큼 안쪽으로 줄여 경계로 쓴다.
  /// 강조 테두리가 경계선에 딱 붙으면 경계 밖으로 번져 보이므로 여백을 둔다.
  final EdgeInsets boundsInsets;

  /// 단계가 시작될 때 이 위젯의 아래쪽이 스크롤 영역 안에 들어오도록 스크롤한다.
  /// 대상이 하단 메뉴 밑으로 잘리는 단계에 쓴다. 없으면 스크롤하지 않는다.
  final GlobalKey? scrollIntoViewKey;
}

/// 카드 하트·공유 버튼 강조 영역 공통 크기.
/// 홈 하트(측정 23×32)·공유(18×20)와 보관함 하트(23×19)처럼 위젯 크기가 달라도
/// 화면과 관계없이 버튼 중심 기준 같은 크기로 강조되도록 고정한다.
const Size _cardActionTargetSize = Size(44, 44);

/// 명언 카드의 하트·공유 버튼 단계. 홈과 보관함이 같은 강조 영역·안내 위치를
/// 갖도록 버튼 단계는 모두 이 함수로 만든다. [fallbackTopLeft]는 측정 전 기본 위치다.
_TutorialStep _cardActionStep({
  required String title,
  required String description,
  required GlobalKey targetKey,
  required Offset Function(Size size, double safeTop) fallbackTopLeft,
}) {
  return _TutorialStep(
    title: title,
    description: description,
    targetKeys: <GlobalKey>[targetKey],
    fallbackTarget: (size, safeTop) =>
        fallbackTopLeft(size, safeTop) & _cardActionTargetSize,
    fixedTargetSize: _cardActionTargetSize,
    calloutTop: (size, safeTop, target) =>
        _fitCalloutTop(target.bottom + 20, size, safeTop),
  );
}

List<_TutorialStep> _stepsFor(TutorialSection section) {
  switch (section) {
    case TutorialSection.home:
      // 홈 레이아웃(home_page.dart): SafeArea 최소 상단 61 → 헤더 43 → 간격 22
      // → 제목 29 → 간격 13 → 인기 명언 카드 211.
      double featuredTop(double safeTop) =>
          (safeTop > 61 ? safeTop : 61) + 43 + 22 + 29 + 13;
      return <_TutorialStep>[
        _TutorialStep(
          title: '당신의 하루에 머무는 한마디',
          description: '많은 분들이 마음에 담은 명언을 먼저 만나보세요.',
          targetKeys: <GlobalKey>[TutorialTargets.homeCard],
          fallbackTarget: (size, safeTop) =>
              Rect.fromLTWH(24, featuredTop(safeTop), size.width - 48, 211),
          calloutTop: (size, safeTop, target) =>
              _fitCalloutTop(target.bottom + 16, size, safeTop),
        ),
        _cardActionStep(
          title: '마음에 남는 명언을 보관해요.',
          description: '하트를 누르면 언제든 다시 꺼내 볼 수 있어요.',
          targetKey: TutorialTargets.homeLike,
          fallbackTopLeft: (size, safeTop) =>
              Offset(size.width - 128.5, featuredTop(safeTop) + 153.5),
        ),
        _cardActionStep(
          title: '좋은 명언을 함께 나눠요.',
          description: '공유 버튼을 눌러 소중한 사람에게 문장을 전해보세요.',
          targetKey: TutorialTargets.homeShare,
          fallbackTopLeft: (size, safeTop) =>
              Offset(size.width - 80, featuredTop(safeTop) + 153.5),
        ),
        _TutorialStep(
          title: '마음에 닿는 키워드를 골라보세요.',
          description: '키워드별로 보거나 모든 명언을 둘러볼 수 있어요.',
          targetKeys: <GlobalKey>[TutorialTargets.homeKeywords],
          fallbackTarget: (size, safeTop) => Rect.fromLTWH(
            24,
            featuredTop(safeTop) + 211 + 28 + 29 + 12,
            size.width - 48,
            380,
          ),
          targetPadding: 4,
          // 인기 명언이 길면 버튼이 하단 메뉴 밑으로 잘리므로 끝까지 보이게 스크롤한다.
          scrollIntoViewKey: TutorialTargets.homeKeywords,
          // 강조 영역이 화면 아래쪽을 채우므로 안내는 위쪽에 띄운다.
          calloutTop: (size, safeTop, target) =>
              _fitCalloutTop(target.top - 190, size, safeTop),
        ),
      ];
    case TutorialSection.search:
      // 검색 화면 레이아웃(search_page.dart): SafeArea 최소 상단 61 → 헤더 43
      // → 간격 29 → 입력 바 63(좌우 25) → 간격 29 → 탭 50.
      double searchBarTop(double safeTop) =>
          (safeTop > 61 ? safeTop : 61) + 43 + 29;
      return <_TutorialStep>[
        _TutorialStep(
          title: '원하는 명언을 찾아보세요.',
          description: '저자 이름과 명언 내용 중 원하는 기준으로 검색할 수 있어요.',
          targetKeys: <GlobalKey>[TutorialTargets.searchTabs],
          fallbackTarget: (size, safeTop) =>
              Rect.fromLTWH(0, searchBarTop(safeTop) + 63 + 29, size.width, 50),
          calloutTop: (size, safeTop, target) =>
              _fitCalloutTop(target.bottom + 20, size, safeTop),
        ),
        _TutorialStep(
          title: '원하는 기준으로 검색해 보세요.',
          description: '저자나 본문을 선택하고 찾고 싶은 내용을 입력해 주세요.',
          // 입력 바(아이콘 포함 흰 박스) 전체를 강조한다.
          targetKeys: <GlobalKey>[TutorialTargets.searchField],
          fallbackTarget: (size, safeTop) =>
              Rect.fromLTWH(25, searchBarTop(safeTop), size.width - 50, 63),
          targetPadding: 4,
          calloutTop: (size, safeTop, target) =>
              _fitCalloutTop(target.bottom + 20, size, safeTop),
        ),
      ];
    case TutorialSection.bookmarks:
      return <_TutorialStep>[
        _TutorialStep(
          title: '보관한 명언을 다시 만나보세요.',
          description: '마음에 담아둔 명언을 보관함에서 언제든 다시 볼 수 있어요.',
          // 탭 폭 전체가 아니라 아이콘·라벨 묶음에서 좌우 12만 띄워 강조한다.
          targetKeys: <GlobalKey>[TutorialTargets.bookmarkTabContent],
          fallbackTarget: (size, safeTop) =>
              Rect.fromLTWH(size.width * 0.625 - 30, size.height - 70, 60, 62),
          targetPadding: 12,
          // 위아래 패딩이 탭 사각형 밖으로 나가면 탭 경계에서 자른다. 아래쪽은 탭 끝
          // (홈 인디케이터 위)에서 멈추고, 위쪽은 바 상단에서 4 안쪽으로 제한해
          // 강조 테두리가 본문과의 경계선에 붙지 않게 한다.
          boundsKey: TutorialTargets.bookmarkTab,
          boundsInsets: const EdgeInsets.only(top: 4),
          calloutTop: (size, safeTop, target) =>
              _fitCalloutTop(target.top - 190, size, safeTop),
        ),
        _cardActionStep(
          title: '원할 때 보관을 해제할 수 있어요.',
          description: '하트를 다시 누르면 해당 명언이 보관함에서 제외돼요.',
          targetKey: TutorialTargets.bookmarkLike,
          fallbackTopLeft: (size, safeTop) =>
              Offset(size.width - 145, safeTop + 232),
        ),
      ];
    case TutorialSection.profile:
      return <_TutorialStep>[
        _TutorialStep(
          title: '프로필을 설정해 보세요.',
          description: '공유 횟수 조건을 달성하면 나만의 프로필을 설정할 수 있어요.',
          targetKeys: <GlobalKey>[
            TutorialTargets.profileTitle,
            TutorialTargets.profileImage,
            TutorialTargets.profileName,
          ],
          fallbackTarget: (size, safeTop) =>
              Rect.fromLTWH(20, safeTop + 48, size.width - 40, 285),
          targetPadding: 4,
          calloutTop: (size, safeTop, target) =>
              _fitCalloutTop(target.bottom + 16, size, safeTop),
        ),
        _TutorialStep(
          title: '나의 공유 활동을 확인해요.',
          description: '내가 공유한 횟수와 다음 등급까지의 진행 상황을 확인할 수 있어요.',
          targetKeys: <GlobalKey>[
            TutorialTargets.profileShareLevel,
            TutorialTargets.profileAchievement,
          ],
          fallbackTarget: (size, safeTop) =>
              Rect.fromLTWH(20, safeTop + 500, size.width - 40, 263),
          targetPadding: 4,
          // 공유 달성도가 하단 메뉴 밑으로 잘리지 않도록 끝까지 보이게 스크롤한다.
          scrollIntoViewKey: TutorialTargets.profileAchievement,
          // 강조 영역이 화면 아래쪽에 있어 아래에 두면 영역과 겹치므로,
          // 영역 위쪽(화면 중앙부)에 안내를 띄운다.
          calloutTop: (size, safeTop, target) =>
              _fitCalloutTop(target.top - 190, size, safeTop),
        ),
        _TutorialStep(
          title: '함께 나누는 사람들을 만나보세요.',
          description: '다른 사람들의 공유 활동을 확인하고, 함께 더 많은 명언을 나눠보세요.',
          targetKeys: <GlobalKey>[TutorialTargets.profileLeaderboard],
          // 아이콘이 "공유 등급" 제목 바로 옆에 붙는다(좌측 26 + 제목 폭 약 77 + 간격 4).
          fallbackTarget: (size, safeTop) =>
              Rect.fromLTWH(107, safeTop + 345, 20, 20),
          targetPadding: 10,
          calloutTop: (size, safeTop, target) =>
              _fitCalloutTop(target.bottom + 20, size, safeTop),
        ),
      ];
  }
}

double _fitCalloutTop(double desired, Size size, double safeTop) {
  final minimum = safeTop + 70;
  final maximum = size.height - 210;
  if (maximum <= minimum) return safeTop + 4;
  return desired.clamp(minimum, maximum);
}

# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## 프로젝트 개요

힐링하이(HealingHi)는 명언을 탐색·보관·공유하는 Flutter 앱이다. 백엔드는 Supabase이며 **일반 사용자는 로그인 절차가 없다**(관리자만 계정으로 로그인한다). 대신 설치 단위로 생성한 UUID 하나가 사용자 식별자·인증 수단·RLS 판정 기준을 모두 겸한다. 이 구조가 코드 전반의 제약을 결정하므로 아래 "설치 식별" 절을 먼저 읽어야 한다.

## 개발 명령

### 최초 설정

```bash
flutter pub get

# .env 파일은 gitignore 대상이며, 없으면 앱이 초기화 단계에서 실패한다.
cp .env.development.example .env.development
cp .env.production.example .env.production
# SUPABASE_URL, SUPABASE_ANON_KEY, APP_STORE_ID를 실제 값으로 채운다.
# AdMob ID는 development는 Google 테스트 ID가 기본값으로 들어 있다.

dart run flutter_launcher_icons   # 아이콘 재생성(선택)
```

### 실행 / 빌드

`FLUTTER_ENV` dart-define으로 `.env.<환경>` 파일을 선택한다. 생략하면 `development`다.

```bash
flutter run                                              # = development
flutter run --dart-define=FLUTTER_ENV=production
flutter build appbundle --dart-define=FLUTTER_ENV=production
flutter build apk --release --dart-define=FLUTTER_ENV=production
```

### 테스트 / 코드 품질

```bash
flutter test
flutter test test/widget_test.dart
flutter test test/widget_test.dart --plain-name '홈 튜토리얼이 단계 정보와 이동 버튼을 표시한다'
flutter analyze
dart format lib/            # `flutter format`은 제거된 명령이다
```

### Git 작업 정책

브랜치나 워크트리를 만들지 않고 **main에서 바로 작업하고 커밋한다.** 커밋할 때마다 `origin/main`에 푸시한다. 작업 폴더에 이번 작업과 무관한 변경이 있으면 커밋에 섞지 않고 그대로 둔다.

## 아키텍처

### 파일 구성

`lib/`는 화면 단위로 분리되어 있다(과거의 단일 파일 구조가 아니다).

| 파일 | 역할 |
|------|------|
| `main.dart` | 부트스트랩, `MainScreen`(하단 탭 4개), 전면 광고 소유, `WidgetDataManager` |
| `tab_pager.dart` | `TabPager` — 하단 탭 화면을 좌우 스와이프로 넘기는 페이저(아래 "탭 이동" 절) |
| `home_page.dart` | `HomeScreen` — 명언 탭의 첫 화면. 이번 주 인기 명언, 키워드 버블, "모든 명언 둘러보기"(아래 "명언 탭" 절) |
| `quote_list_page.dart` | `QuoteListScreen` — 홈에서 여는 명언 목록. 키워드 태그 버튼(`QuoteTagFilter`), 배너·전면 광고 |
| `quote_card.dart` | `QuoteCard` — 홈의 인기 명언과 명언 목록이 함께 쓰는 카드(두 번 탭 복사, 이미지 공유, 신청 배지). 치수는 `QuoteCardStyle.featured`(홈)·`list`(목록) |
| `quote_keywords.dart` | `QuoteKeyword` — 키워드별 버블 색·위치·크기와 표시 순서. `tagsOf()`는 **명언이 실제로 있는 키워드만** 돌려준다 |
| `keyword_bubbles.dart` | `KeywordBubbles` — 떠다니는 키워드 버블. 위치는 `BubbleField.centersAt()`이 시간만으로 계산한다. `disableAnimations`면 멈춘다 |
| `quote_popularity.dart` | `QuotePopularity.load()` — 전체 사용자의 좋아요 집계(인기 명언 ID, 키워드별 횟수). 실패 시 `null`. `QuoteFeed`가 함께 받아 보관한다 |
| `published_request_notice.dart` | `PublishedRequestNotice` — 내 신청 명언이 게시됐을 때의 홈 팝업과, 처음 여는 목록에서의 맨 위 고정 |
| `search_page.dart` | `SearchScreen` — 저자/본문 탭 검색(주제별 보기는 명언 목록의 태그 버튼이 맡는다) |
| `like_page.dart` | `BookmarkScreen` — 보관함 |
| `setting_page.dart` | `MyPageScreen` — 프로필, 언어, 알림, 공유 등급, 랭킹, 명언 신청 |
| `admin_page.dart` | `AdminPage` — 관리자 로그인, 명언 신청 승인/거절(탭 1) |
| `admin_reports_view.dart` | `AdminReportsView` — 관리자 화면의 사용자 신고 처리(탭 2). 닉네임 초기화·사진 삭제·처리 완료 |
| `admin_auth.dart` | `AdminAuth` — 관리자 로그인·로그아웃, 재로그인이 필요한 오류 판정 |
| `user_report.dart` | `UserReport.showMenu()` — 공유 랭킹의 다른 사용자 신고·숨기기 메뉴 |
| `legal_page.dart` | `LegalPage` — 개인정보처리방침·이용약관 화면. `TermsConsent.ensureAccepted()` — 닉네임·사진·명언 신청 전 약관 동의 |
| `tutorial.dart` | 튜토리얼 오버레이·진행 상태 저장 |
| `notification_service.dart` | 매일 명언 로컬 알림 |
| `installation_identity.dart` | 설치 UUID 발급·보관, 이미지 경로용 공개 ID(`publicId`) 계산 |
| `resoner_image_helper.dart` | 저자 이미지 자산 해석 |
| `quote_share.dart` | 명언 카드 이미지 캡처·공유 공용 로직(`QuoteShare`, `QuoteShareCard`). 홈·보관함이 함께 사용 |
| `quote_feed.dart` | `QuoteFeed.load()` — 명언 전체와 부가 정보(신청 명언의 이미지·내 신청·닉네임, 좋아요 집계)를 메모리에 30분 보관. 홈·명언 목록·검색이 함께 사용. 새로고침 중 일부 조회가 실패하면 `fillMissingFrom()`으로 이전 값을 채운다(아래 "앱 시작과 명언 재사용" 절) |
| `request_quote_images.dart` | `RequestQuoteImages.load()` — 신청 명언(`req_`) 저자 이미지 URL 일괄 조회. 홈·검색·보관함이 함께 사용. 조회 실패 시 예외 대신 `null`을 돌려줘 명언 목록은 그대로 표시된다. 화면에서 `request_quote_images`를 직접 조회하지 않는다. `byAuthor()`는 저자 단위 화면(검색의 저자 목록·팝업)용이며, 내장 저자 이미지가 없을 때만 쓴다. `withAuthorInfo()`는 신청 명언에 같은 이름의 기존 저자 정보(`resoner_eng`·`imagefile`)를 채워 기존 사진을 찾게 한다 |
| `request_quote_requester.dart` | `RequestQuoteRequester` — 신청 명언의 신청자 조회(`loadOwnIds()`·`loadNicknames()`, 실패 시 `null`)와 카드 배지(`badge()`)·내 신청 색과 테두리(`ownColor`·`ownCardBorder`). 홈·검색·보관함이 함께 사용 |
| `app_popup.dart` | Figma 400×241 공용 안내 팝업(`AppNoticePopup`, `showAppNoticePopup`). 신청 완료·리뷰 확인·신청 승인 알림에 사용 |
| `ad_helper.dart`, `nickname_generator.dart` | AdMob 초기화(`AdHelper.ensureInitialized()`)와 유닛 ID, 결정적 닉네임 생성 |
| `background_return.dart` | `BackgroundReturn` — 다른 앱에서 돌아왔는지 판정(복귀 전면 광고 조건). 사진 선택처럼 앱이 직접 여는 외부 화면은 `ignoreDuring()`으로 감싸 제외한다 |
| `return_ad_limit.dart` | `ReturnAdLimit` — 복귀 전면 광고를 1시간에 한 번으로 제한. 마지막 표시 시각을 SharedPreferences에 저장한다 |
| `card_actions.dart` | `CardActions` — 명언 카드의 하트·공유 버튼 묶음. 홈·검색·보관함이 함께 사용. 두 버튼이 더 가까운 홈 인기 명언 카드는 `spacing`·`touchWidth`를 줄여 쓴다. 아이콘은 Figma 크기·위치 그대로이고 누르는 영역만 56×48이다. 묶음이 Figma 높이(32)보다 위아래로 8씩 크므로 카드의 간격·패딩에서 `CardActions.extraHeight`를 뺀다. `SavedHeartButton` — 홈·검색의 하트 |
| `saved_quotes.dart` | `SavedQuotes.instance` — 보관한 명언 ID(메모리). 하트를 누르면 **화면에 먼저 반영하고 서버 저장은 뒤에서** 하며, 실패하면 되돌린다. 화면에서 `users_quotes`를 직접 조회·수정하지 않는다. 테스트에서는 `setUp(SavedQuotes.reset)`으로 비운다 |
| `card_heart_icon.dart` | `CardHeartIcon` — 홈·검색 카드 하트 아이콘. `LikeButton`은 보관 시에만 효과를 그리므로 해제(활성→비활성) 애니메이션을 여기서 재생한다. `likeBuilder` 안에서 쓰고 `identity`에 명언 ID를 넘긴다 |
| `rank_medal.dart` | `AnimatedRankMedal` — 공유 랭킹 1~3위 메달(`assets/{n}_rank.png`) 흔들림 애니메이션. `disableAnimations`면 정지 이미지. `RankSparkle` — 내 순위가 1~3위(공유 1회 이상)일 때 설정 탭 프로필 사진 중심에 겹치는 반짝이(`assets/{n}_rank_mist.gif` 위에 `{n}_rank_star.webp`, Figma `mist_{n}`·`star_{n}` GIF). star 원본 GIF의 검정 테두리를 반투명으로 바꾼 애니메이션 WebP라, 시안 GIF를 다시 받으면 같은 처리를 해야 한다. mist도 시안 GIF(250×220)가 확대 시 계단 현상으로 깨져, 같은 궤적·색·28프레임으로 1000×880에 다시 그린 GIF다. star도 같은 이유로 24프레임 그대로 750×660에 다시 그렸다(시안 파일로 덮어쓰면 다시 깨진다). `disableAnimations`면 그리지 않는다. 순위는 `get_share_leaderboard` RPC로만 알 수 있다 |
| `image_mime.dart` | 업로드 이미지 확장자 → 표준 MIME 변환(`ImageMime`). Storage 업로드의 `contentType`은 반드시 이걸로 만든다 |
| `responsive.dart` | `AppScale` — 앱 루트 비율 스케일(아래 "반응형 스케일" 절) |

상태 관리는 `StatefulWidget` + `setState()`뿐이며 외부 라이브러리를 쓰지 않는다.

### 탭 이동 — 메뉴 탭과 스와이프가 같은 경로를 탄다

하단 메뉴를 누르면 `PageController.jumpToPage()`로 즉시 이동하고, 좌우 스와이프는 `TabPager`의 `PageView`가 처리한다. 둘 다 `TabPager`의 콜백으로 모인다(`test/tab_pager_test.dart`가 동작을 고정한다).

- `onTabChanged`는 화면이 절반 넘게 넘어간 순간 불리고 되돌리면 다시 불린다. 하단 메뉴 강조(`_currentIndex`)에만 쓴다.
- `onTabSettled`는 다른 탭으로 넘어가 완전히 멈췄을 때 한 번만 불린다. **탭 전환 횟수(전면 광고)와 튜토리얼(`_settledIndex`)은 여기에만 연결한다.** `onTabChanged`에 연결하면 끄는 도중에 광고나 튜토리얼이 뜬다.
- 첫 화면(명언)이 아닌 탭에서 뒤로 가기를 하면 앱을 닫지 않고 명언 탭으로 이동한다(`TabPager`의 `PopScope`). 안드로이드가 화면 가장자리에서 시작한 스와이프를 뒤로 가기로 처리하기 때문이다. 이때 `onTabSettled`는 `byBack: true`로 불리며, **앱을 닫으려던 사용자에게 전면 광고가 뜨지 않도록 전환 횟수에 넣지 않는다.**
- 화면은 들어올 때 새로 만들고 벗어나면 버린다. 보관함·공유 횟수·좋아요 상태를 최신으로 유지하는 방식이므로 `AutomaticKeepAliveClientMixin`을 붙이지 않는다.
- 살짝 끌었다가 놓아도 옆 화면이 만들어졌다가 바로 버려진다. **탭 화면의 비동기 처리에서는 `await` 뒤 `setState` 전에 반드시 `mounted`를 확인한다.**
- 탭 화면에 좌우로 끄는 위젯을 넣으면 그 위에서는 스와이프로 탭이 넘어가지 않는다. 입력창 위에서 끌 때도 커서 이동이 우선이다.

### 명언 탭 — 홈과 명언 목록

명언 탭은 `HomeScreen` 하나이고, 버블이나 "모든 명언 둘러보기"를 누르면 그 위에 `QuoteListScreen`을 겹쳐 연다(라우트 이동이 아니라 `_isListOpen` 상태다). `test/home_page_test.dart`가 동작을 고정한다.

- 목록이 열려 있는 동안의 뒤로 가기는 홈으로 돌아온다. `HomeScreen`의 `PopScope`가 처리하며, 이때 `TabPager`의 `PopScope`도 함께 불리지만 이미 첫 탭이라 아무 일도 하지 않는다.
- 다른 메뉴에 다녀오면 항상 홈부터 보인다. 홈은 가려진 동안 `Offstage`로 남아 있고, **움직임은 `KeywordBubbles`만 `TickerMode`로 멈춘다.** 홈 전체를 멈추면 방금 누른 버튼의 물결 효과가 끝나지 않아 `InkWell`이 화면을 붙잡고(keep-alive), 다른 메뉴로 옮겨도 홈이 버려지지 않는다.
- 인기 명언의 순위(최근 7일 좋아요 → 누적 → 가장 최근)는 `get_quote_popularity`가 정한다. 좋아요가 하나도 없거나 집계에 실패하면 제목을 "오늘의 명언"으로 바꾸고 날짜마다 다른 명언을 보여준다.
- 버블은 좋아요가 가장 많은 키워드가 시안 크기의 110%가 된다(`KeywordBubbles.maxGrowth`). 시안의 `개인`은 명언이 없어 숨겨져 있고, `tag_kr`이 `개인`인 명언이 등록되면 버블과 태그 버튼이 자동으로 나타난다.
- 홈에는 버블이 계속 움직이므로 테스트에서 `pumpAndSettle()`을 쓰면 끝나지 않는다. `pump(Duration)`을 쓴다.

### 반응형 스케일 — 화면 코드는 고정 px, 확대·축소는 루트에서 한 번

화면 코드는 Figma(440×956) px 값을 그대로 쓰고, 검수는 Pixel 9 에뮬레이터(411.4dp 폭)에서 했다. `MaterialApp.builder`에 걸린 `AppScale`(`responsive.dart`)이 **기기 짧은 변 ÷ 411.4** 배율로 전체 트리를 `Transform.scale`하고, `MediaQuery`의 size / padding / viewInsets를 같은 배율로 나눠 덮어쓴다. 그래서:

- 새 화면을 만들 때도 `.w` / `.sp` 같은 변환 없이 **에뮬레이터 기준 px를 그대로 적는다.** 기준 기기에서는 배율이 정확히 1.0이라 변환이 생략된다.
- 배율은 0.7~1.4로 제한된다. 구형 소형 폰·태블릿에서 남는 공간은 기존 `Expanded` 등 유연 레이아웃이 채운다.
- **실제 px 크기가 고정돼야 하는 위젯은 `AppScale.unscaled()`로 감싼다.** 현재 명언 목록의 배너 광고(`_BannerAdWidget`)가 유일한 예다. 광고를 새로 넣을 때도 같은 처리를 해야 AdMob 규격 크기가 유지된다.
- `RepaintBoundary.toImage`(공유 카드 캡처)와 튜토리얼의 `localToGlobal` → `globalToLocal` 측정은 스케일 안팎을 왕복하므로 영향을 받지 않는다. 단, `localToGlobal` 결과를 화면 픽셀로 직접 쓰는 코드를 새로 넣으면 배율만큼 어긋난다.
- 기준 기기를 바꾸려면 `AppScale.referenceWidth` 한 곳만 고친다. `test/responsive_test.dart`가 배율·인셋·히트 테스트·기준 기기 1.0 동작을 고정한다.

### 앱 시작과 명언 재사용

- **`runApp()` 앞에는 첫 화면에 꼭 필요한 것만 둔다**(`.env` → 설치 ID → `Supabase.initialize`). 네트워크를 기다리는 작업을 앞에 넣으면 통신이 나쁠 때 빈 화면에서 멈춘다. 위젯 데이터와 알림 갱신은 `_updateAfterFirstFrame()`에서 첫 화면 뒤에 실행한다.
- AdMob은 첫 광고를 불러올 때 `AdHelper.ensureInitialized()`가 초기화한다. 광고를 새로 넣을 때도 `load()` 전에 이 함수를 기다리고 `false`(미지원 플랫폼)면 불러오지 않는다.
- 하단 메뉴를 옮기면 화면이 버려졌다가 새로 만들어진다. 홈·명언 목록·검색은 `QuoteFeed`에 보관된 목록을 다시 쓰고, 당겨서 새로고침하거나 30분이 지나면 서버에서 다시 받는다. 부가 정보 조회가 하나라도 실패한 목록은 보관하지 않는다.
- **명언 목록이나 신청자 닉네임 표시를 바꾸는 작업을 추가하면 성공 후 `QuoteFeed.clear()`를 호출한다.** 현재 명언 승인, 닉네임 초기화 등 관리자 처리, 사용자 신고·숨기기가 호출한다.
- 테스트에서 `HomeScreen`·`SearchScreen`을 띄울 때는 `setUp(QuoteFeed.clear)`로 앞 테스트의 목록을 비운다.

### 설치 식별 — 모든 데이터 접근의 전제

1. `InstallationIdentity.initialize()`가 `flutter_secure_storage`에서 UUID v4를 읽거나 새로 발급한다.
2. `Supabase.initialize(headers: {'x-installation-id': InstallationIdentity.id})`로 모든 요청에 헤더를 붙인다.
3. DB의 `public.request_installation_id()`가 이 헤더를 읽고, **거의 모든 RLS 정책과 SECURITY DEFINER 함수가 이 값을 기준으로 판정한다.**

파생되는 규칙:

- `users.device_id`, `device_shares.device_id`, `request_quotes.device_id` 컬럼에 들어가는 값은 하드웨어 ID가 아니라 이 **설치 UUID**다. 컬럼명이 `device_id`인 것은 과거 스키마의 잔재다.
- `Supabase.instance.client` 이외의 클라이언트를 새로 만들면 헤더가 빠져 모든 읽기·쓰기가 조용히 빈 결과를 내거나 실패한다.
- **설치 ID(`InstallationIdentity.id`)는 인증 수단이므로 이미지 URL·RPC 결과 등 남이 볼 수 있는 곳에 넣지 않는다.** 공개되는 곳에는 단방향 해시인 `InstallationIdentity.publicId`를 쓴다. DB의 `public.request_public_id()`와 계산식이 같아야 하며(`test/installation_identity_test.dart`가 값을 고정한다), 한쪽만 바꾸면 모든 이미지 업로드가 RLS로 거부된다.
- secure storage 키는 `healing_hi_installation_id_v2`다. v1 ID는 공개 이미지 URL에 노출된 적이 있어 정식 출시 전에 폐기했다. 출시 후 키를 바꾸면 모든 사용자가 데이터를 잃는다.
- 구버전 하드웨어 ID 기반 행을 새 UUID로 옮기던 `claim_legacy_installation` RPC는 **2026-10-01 UTC 이후 항상 false를 반환**해(마이그레이션 `202607280002`) 앱에서 호출과 `device_info_plus`를 제거했다. 함수는 DB에 남아 있다.
- 앱 재설치로 secure storage가 비워지면 새 사용자가 된다. 이전 보관함·공유 카운트는 복구 경로가 없다.

### RLS와 RPC 경계

`supabase/migrations/202607280002_harden_public_access.sql`이 접근 모델의 기준 문서다. 테이블 권한이 좁게 잠겨 있어, **테이블에 직접 쿼리하면 되는 작업과 RPC를 반드시 거쳐야 하는 작업이 나뉜다.**

| 테이블 | anon 권한 |
|--------|-----------|
| `quotes` | select만 (전체 공개) |
| `users` | 자기 행 select/insert/update |
| `users_quotes` | 자기 행 select/insert/update/delete |
| `device_shares` | 자기 행 select만 실질적 사용 (증가는 RPC) |
| `request_quotes` | 자기 신청의 `select (id, device_id)`만(`device_id`는 `request_quote_images` 정책의 하위 쿼리가 요구한다. 빼면 이미지 조회가 42501로 실패해 홈·검색이 통째로 비어 보인다). **INSERT 정책이 삭제되어 직접 insert 불가** |
| `request_quote_images` | 자기 신청 또는 이미 게시된 신청의 이미지 |

RPC를 거쳐야 하는 작업:

| RPC | 이유 |
|-----|------|
| `increment_share_count(p_device_id)` | `device_shares` 원자적 증가. 인자가 헤더의 설치 ID와 다르면 예외 |
| `submit_quote_request(text, resoner, tag)` | 30회 공유 조건 검사와 카운터 30회 차감을 한 트랜잭션에서 수행. **직접 insert는 정책상 차단됨** |
| `get_share_leaderboard()` | RLS 때문에 남의 `users` 행을 읽을 수 없어 랭킹은 함수로만 조회. 상대는 `public_id`로만 알려 주고, 숨긴 사용자는 순위를 유지한 채 이름·사진만 가린다 |
| `report_user(p_public_id, p_reason)` / `set_user_hidden(p_public_id, p_hidden)` | 신고·숨기기. 저장 테이블(`private.user_reports`, `private.hidden_users`)은 앱에서 직접 접근할 수 없다. 신고하면 자동으로 숨겨지고, 하루 20건까지 가능하다 |
| `get_quote_requesters()` | 게시된 신청 명언의 신청자 닉네임. 남의 `request_quotes`·`users` 행을 읽을 수 없어 함수로만 조회한다. `device_id`는 인증 수단이므로 결과에 넣지 않는다 |
| `get_quote_popularity()` | 전체 사용자의 좋아요(보관) 집계. 남의 `users_quotes` 행을 읽을 수 없어 함수로만 얻는다. 인기 명언 ID와 키워드별 횟수만 돌려주고 사용자·시각은 넣지 않는다 |
| `is_nickname_available(p_user_id)` | 중복 확인도 남의 행 조회가 필요 |
| `is_admin` / `admin_get_pending_quotes` / `admin_approve_quote` / `admin_reject_quote` / `admin_get_user_reports` / `admin_reset_nickname` / `admin_remove_profile_image` / `admin_resolve_user_reports` | 관리자 기능 전체. `authenticated`만 실행할 수 있고, 함수 안에서 `private.admins` 등록 여부를 다시 확인한다. `private` 스키마는 anon·authenticated에서 접근 불가 |

관리자 권한은 설치 ID가 아니라 **Supabase Auth 계정**으로 판정한다(마이그레이션 `20261229234500`). 기기를 바꾸거나 재설치해도 같은 계정으로 로그인하면 된다. 계정이 있어도 `private.admins`에 없으면 42501로 거절되므로, 공개 회원가입으로 만든 계정은 관리자가 될 수 없다.

- 관리자 추가: Supabase Dashboard → Authentication → Users에서 계정을 만든 뒤(Auto Confirm) SQL Editor에서 `insert into private.admins (user_id) select id from auth.users where email = '...';`
- 관리자 해제: `private.admins`에서 해당 행을 지운다. 이미 로그인된 기기도 다음 요청부터 거절된다.
- 세션은 기기에 저장되어 앱을 다시 켜도 유지된다. 로그인 중에는 관리자의 **모든 요청이 `authenticated` 역할**로 나가므로, RLS 정책과 GRANT를 추가할 때 `anon`에만 주면 관리자 기기에서만 화면이 비어 보인다.
- `public` 스키마에 새로 만든 함수는 기본 권한으로 `anon`에도 EXECUTE가 부여된다. 관리자 함수를 추가할 때는 `revoke all ... from public, anon`까지 해야 한다.

Storage는 `avatars` 버킷 하나를 쓰고 경로 규칙이 정책에 하드코딩되어 있다 — `profiles/{공개ID}.{ext}`, `quote_requests/{공개ID}/{신청ID}.{ext}`. `users.profile_image_url`도 자기 공개 ID 경로만 저장할 수 있다. 경로 형식을 바꾸면 RLS가 업로드를 거부한다. 버킷의 `allowed_mime_types`는 표준 MIME(`image/jpeg` 등)만 허용하므로 `contentType`을 `'image/$ext'`로 조합하면 `.jpg` 파일이 415로 거절된다. `ImageMime.fromExtension()`을 써야 한다.

### 신고·약관·개인정보처리방침

Google Play의 사용자 제작 콘텐츠 정책 때문에 둔 기능이다(마이그레이션 `20261230120000`).

- **다른 사용자에게 보이는 내용을 새로 받는 기능을 추가하면** 입력 전에 `TermsConsent.ensureAccepted()`를 호출하고, 보이는 곳에서 신고할 수 있어야 한다.
- 방침과 약관의 원본은 `docs/privacy-policy.md`, `docs/terms-of-service.md`다. 앱 번들에도 같은 파일이 들어가므로 따로 복사본을 만들지 않는다. `LegalPage`는 `#`·`##`·`-`만 해석하므로 표·굵은 글씨·링크 문법을 쓰면 기호가 그대로 보인다.
- **수집하는 정보나 외부 SDK가 바뀌면 방침과 Play Console의 데이터 보안 설문을 함께 고친다.**
- 신고가 들어와도 알림은 없다. 관리자가 관리자 화면의 "사용자 신고" 탭을 직접 확인해야 한다.
- 신고된 사진은 앱이 Storage API로 파일을 먼저 지우고 DB 연결을 끊는다. SQL로는 Storage 파일을 지울 수 없다.

### 마이그레이션 운영

`supabase/migrations/`에 SQL이 있으나 **로컬 `supabase db push` 이력이 없다.** 최신 파일 첫 줄의 주석(`-- Applied to Healing-HI via the Supabase Management API.`)대로, 실제 적용은 Supabase Management API(MCP 서버 `supabase`)를 통해 이뤄지고 파일은 기록용으로 커밋한다. 스키마를 바꿀 때는 마이그레이션 파일 추가와 원격 적용을 모두 해야 하며, 둘 중 하나만 하면 저장소와 실제 DB가 어긋난다.

MCP 서버는 세션마다 인증이 필요하다. 인증 전에는 DB 스키마를 조회할 수 없으므로, 스키마 확인은 `supabase/migrations/`를 읽어서 한다.

파일명 규칙이 두 가지 섞여 있다(`202607280001_` 형식과 `20260804140242_` 형식). 새 파일은 Supabase CLI 표준인 14자리 타임스탬프를 쓴다.

### 공유 카운트가 기능 게이트

`device_shares`에 카운터가 **두 개** 있고 역할이 다르다.

- `share_count` — 누적. 절대 줄지 않는다. 공유 등급과 랭킹의 근거.
- `quote_request_share_count` — 명언 신청용. 신청이 성공하면 서버에서 30만 차감되고 남은 횟수는 다음 신청에 이어진다(마이그레이션 `20261230001500`).

게이트 조건:

| 기능 | 조건 | 위치 |
|------|------|------|
| 닉네임 변경 | `share_count >= 1` | `setting_page.dart` |
| 프로필 사진 설정 | `share_count >= 10` | `_pickAndUploadImage()` |
| 명언 신청 | `quote_request_share_count >= 30` | `submit_quote_request()`에서 서버 검증 |

등급 구간은 `_shareLevel`과 `_nextShareTier`에 중복 정의되어 있다(1 / 50 / 200 / 400 → 입문 / 중급 / 고수 / 챔피언, 함께 고쳐야 한다). 설정 탭의 "공유 달성도" 막대는 등급이 아니라 `quote_request_share_count / 30`(명언 신청 조건)을 표시한다.

카운트 증가는 **공유가 실제 성공했을 때만** 한다 — `Share.shareXFiles()`의 `ShareResultStatus.success`를 확인한 뒤 `increment_share_count`를 호출한다. 클립보드 폴백 경로에서는 증가시키지 않는다.

### 신청 명언의 ID 규약

`quotes.id`는 **정수가 아니라 text**다. 관리자가 신청을 승인하면 `admin_approve_quote`가 `quotes`에 `id = 'req_' || request_quotes.id` 형태로 행을 넣는다. 그래서:

- 명언 ID는 코드 전반에서 `String`으로 다룬다. `_extractQuoteId()`가 `id ?? idx`를 문자열로 변환하는 이유다.
- 명언 목록을 받을 때 `req_` 접두어를 가진 명언을 골라 `request_quote_images`에서 저자 이미지를 별도 조회한다. **이미 사진이 있는 저자면 신청 때 올린 사진보다 기존 사진을 우선한다**(홈·검색·보관함·공유 이미지 공통, `test/request_author_image_test.dart`). 신청 행에는 한글 저자명만 있으므로 목록을 받은 뒤 반드시 `RequestQuoteImages.withAuthorInfo()`를 거쳐야 한다.
- 자신이 신청해 게시된 명언은 카드에 파란 테두리와 "내가 신청한 명언" 배지가 붙는다(`_ownRequestQuoteIds`). 다른 사람이 신청한 명언은 테두리 없이 회색 배지에 신청자 닉네임이 붙는다(`_requesterNicknames`). 홈·명언 목록·보관함 카드, 검색의 본문 결과 카드와 저자 팝업 카드에 표시한다. 검색은 흰 배경에서 카드 경계가 사라지지 않도록 기존 초록 테두리 위에 홈과 같은 파란 좌우 테두리를 겹쳐 그린다(`_ownRequestOverlay`). 닉네임 조회가 실패하면 배지만 빠지고 목록은 그대로 표시된다.
- 새로 승인된 내 신청 명언은 홈에서 팝업으로 한 번 알리고, **그 뒤 처음 여는 명언 목록에서만** 맨 위에 고정된다(`PublishedRequestNotice`, `pinQuotesToTop`). 팝업을 닫으면 SharedPreferences `seen_own_request_quote_ids`에 확인한 것으로 저장된다. 고정할 ID는 메모리에만 있어 목록을 열기 전에 앱을 종료하면 고정되지 않는다. `test/home_quote_order_test.dart`가 이 동작을 고정한다.

### 카드 버튼 반응 속도

- **하트·공유 버튼을 `onDoubleTap`이 있는 `GestureDetector` 안에 넣지 않는다.** 한 번 눌러도 두 번째 탭을 기다리느라 0.3초 늦게 반응한다. 홈과 명언 목록의 두 번 탭 복사는 저자·본문에만 걸려 있다.
- 공유 이미지는 카드에 들어가는 이미지를 `precacheImage`로 먼저 불러온 뒤 다음 프레임에 바로 캡처한다. `QuoteShareCard`에 이미지를 추가하면 미리 불러오는 목록에도 넣어야 빈 칸으로 캡처되지 않는다(`test/quote_share_test.dart`).

### 광고

전면 광고 인스턴스는 `_MainScreenState`가 **단독으로** 소유하고, 자식 화면에는 `onInterstitialRequested` 콜백만 내려준다. 화면 안에서 `InterstitialAd`를 새로 만들면 중복 표시와 누수가 생긴다.

트리거: 탭 전환 10회마다(뒤로 가기로 명언 탭에 온 것은 제외) · 명언 목록에서 아래로 명언 50개 스크롤마다(위로 올릴 때는 없음) · 다른 앱에서 복귀 시(1시간에 한 번) · 명언 신청 완료 시. 배너는 명언 목록의 5개 카드마다 삽입된다. 홈 첫 화면에는 광고가 없다.

"다른 앱에서 복귀"는 `BackgroundReturn.didReturn()`이 판정한다. 전면 광고 자체가 만드는 변화(`_isInterstitialShowing`)와 사진 선택·자르기 화면(`ignoreDuring()`)은 제외한다. Flutter는 돌아올 때도 `hidden`을 거치므로 `paused`로만 판정해야 한다.

복귀 광고는 `ReturnAdLimit`이 1시간에 한 번으로 제한한다. 기준은 복귀 광고가 **실제로 표시된 시각**(`onAdShowedFullScreenContent`)이고, SharedPreferences `last_return_ad_shown_at`에 저장해 앱을 종료했다 켜도 이어진다. 탭 전환·스크롤·명언 신청 광고는 이 제한을 받지 않고 기준 시각도 바꾸지 않는다.

광고 유닛 ID는 `.env`에서 오지만 **Android 앱 ID는 `android/app/src/main/AndroidManifest.xml`에 하드코딩**되어 있다.

### 튜토리얼

- 진행 상태는 `users.tutorial_progress`(jsonb)에 `TutorialSection.storageKey`(`home_v2` 등) 단위로 저장된다. 내용을 개편하면 키 버전을 올려 다시 노출시킨다.
- 강조 영역은 `TutorialTargets`의 `GlobalKey`로 실제 위젯 위치를 측정해 그린다. 대상 위젯을 옮기거나 키를 떼면 하드코딩된 `fallbackTarget` 사각형으로 떨어진다.
- 카드 버튼 단계(홈 하트·공유, 보관함 하트)는 `_cardActionStep()`으로만 만든다. `fixedTargetSize`로 강조 영역을 버튼 중심 기준 44×44로 고정해, 실제 누르는 영역(56×48)과 관계없이 같은 영역이 그려진다.
- 홈의 강조 키는 인기 명언 카드와 키워드 영역에, 보관함의 강조 키는 0번 카드에 붙는다. 대상이 화면에 없으면 `fallbackTarget` 고정 좌표에 그려져 어긋나므로, 홈은 `HomeScreen.isTutorialActive`가 켜질 때 열려 있던 명언 목록을 닫고 맨 위로 되돌리며 보관함은 예시 카드를 맨 위에 넣는다.
- 단계에 `boundsKey`를 주면 패딩까지 포함한 강조 영역이 그 위젯 사각형 안으로 잘린다. `boundsInsets`로 경계를 안쪽으로 더 줄일 수 있다. 보관함 탭 단계는 강조 대상이 탭 전체가 아니라 아이콘·라벨 묶음(`TutorialTargets.bookmarkTabContent`, 좌우 패딩 12)이라 가로로 아이콘 범위만 강조한다. 경계는 탭 전체(`TutorialTargets.bookmarkTab`)이고 위쪽을 4 줄여, 강조 테두리가 바 상단 경계선에 붙어 본문 쪽으로 번져 보이지 않게 하고 아래쪽은 홈 인디케이터 위에서 멈춘다.
- **단계 수가 두 곳에 중복 정의되어 있다** — `main.dart`의 `_tutorialStepCount()`와 `tutorial.dart`의 `_stepsFor()`. 단계를 추가·삭제할 때 둘을 함께 고쳐야 하며, 어긋나면 마지막 단계가 잘리거나 진행이 멈춘다.

### 저자 이미지

`assets/resoner/`에 182개 PNG가 있다. `ResonerImageHelper`가 `AssetManifest.loadFromAssetBundle()`로 자산 목록을 읽어 파일명 인덱스를 만들고(최신 Flutter는 `AssetManifest.json`을 생성하지 않는다), `resolve(imageFile, resonerEng)`로 경로를 얻는다. 해석 순서는 영문명 정확 일치 → `imagefile` 필드 → 부분 일치이며, **같은 저자가 화면마다 다른 이미지로 보이지 않도록 영문명 기준 대표 이미지를 우선한다**(`test/widget_test.dart`의 Saint-Exupéry / Sun Tzu 케이스가 이 동작을 고정한다).

### 알림

`NotificationService`는 싱글톤이다. 반복 알림 대신 **7일치를 `zonedSchedule`로 미리 등록**하고 `DateTimeComponents.dayOfWeekAndTime`로 주 단위 반복시킨다. 활성 상태와 시각은 `SharedPreferences`(로컬 전용, DB에 없음)에 저장하고, 앱 시작 시 `refreshIfEnabled()`가 명언을 새로 뽑아 재등록한다. Android 알림 아이콘은 mipmap이 아닌 drawable에서 찾으므로 `ic_launcher_foreground`를 쓴다.

### 홈 화면 위젯 (Android)

`WidgetDataManager`가 최신 명언 30개를 JSON으로 `HomeWidget.saveWidgetData('quote_data')`에 넣고, Kotlin `QuoteWidgetProvider`가 `HomeWidgetPreferences` SharedPreferences에서 읽어 무작위로 하나를 표시한다. 위젯 탭은 앱 실행이 아니라 새로고침이다(데이터가 없을 때만 앱을 연다). `text_kr` / `resoner_kr` 키 이름이 Dart와 Kotlin 양쪽에 하드코딩되어 있다.

### 관리자 화면 진입

설정 탭의 "프로필 설정" 제목을 **5회 연속 탭**하면 `AdminPage`로 이동한다(`_adminTapCount`). UI에 별도 진입점이 없다.

## 알려진 제약과 주의사항

- `final supabase = Supabase.instance.client;`가 `main.dart`, `search_page.dart`, `like_page.dart`, `setting_page.dart`, `admin_page.dart`에 각각 top-level로 선언되어 있다. 새 화면을 만들 때도 이 패턴을 따르거나, 공용 모듈로 정리하려면 전부 함께 바꿔야 한다.
- `users.language`(`kor`/`eng`)는 저장·표시만 되고 **실제 화면은 항상 `text_kr` / `resoner_kr`을 렌더링한다.** `text_eng` / `tag_eng` 컬럼은 현재 어디서도 표시에 쓰이지 않으며, `resoner_eng`는 저자 이미지 매칭 전용이다. 다국어를 실제로 붙이려면 표시 계층 전체를 손봐야 한다.
- `QuoteFeed`는 `quotes` 전체를 `select()`로 받고 명언 목록은 클라이언트에서 `shuffle()`한다. 데이터가 늘어나면 이 경로가 먼저 문제가 된다.
- 로그 출력이 `print()`와 `debugPrint()`로 섞여 있다. `analysis_options.yaml`은 `flutter_lints` 기본값이라 `avoid_print`가 켜져 있지 않다.
- `.env.development`와 `.env.production`은 `pubspec.yaml`의 assets에 등재되어 **앱 번들에 포함된다.** 서버에서만 알아야 하는 비밀은 여기에 두면 안 된다.
- `.github/workflows/supabase-keep-alive.yml`이 주 2회 `quotes`를 조회해 무료 플랜 프로젝트의 휴면을 막는다. `SUPABASE_URL` / `SUPABASE_KEY` 리포지토리 시크릿에 의존한다.
- `AGENTS.md`는 이 문서의 사본이다(현재 낡은 상태). 아키텍처를 바꿀 때 함께 갱신하지 않으면 다른 에이전트가 잘못된 전제로 작업한다.

## 플랫폼 참고

- Android: `minSdkVersion 21`. 알림·부팅 권한과 `UCropActivity`가 매니페스트에 선언되어 있다.
- iOS: 알림 권한을 초기화 시점이 아니라 사용자가 켤 때 요청한다(`requestAlertPermission: false`).
- Windows / Linux / macOS: 빌드는 되지만 AdMob(`AdHelper`가 `UnsupportedError`)과 로컬 알림(`isSupported == false`)이 동작하지 않는다.
- Web: secure storage 동작이 다르다. 실사용 대상이 아니다.

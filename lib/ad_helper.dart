import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// AdMob 초기화와 광고 유닛 ID 관리
///
/// 환경별 ID는 .env.development / .env.production 파일에서 관리됩니다.
/// 실행 시 --dart-define=FLUTTER_ENV=development|production 으로 환경을 선택하세요.
///
/// 예시:
///   개발: flutter run --dart-define=FLUTTER_ENV=development
///   배포: flutter build apk --dart-define=FLUTTER_ENV=production
class AdHelper {
  static Future<bool>? _initialization;

  /// 광고를 불러오기 전에 호출한다. AdMob을 한 번만 초기화하고, 광고를 지원하는
  /// 플랫폼인지 돌려준다. 첫 화면이 늦어지지 않도록 첫 화면이 나온 뒤에 초기화한다.
  static Future<bool> ensureInitialized() => _initialization ??= _initialize();

  static Future<bool> _initialize() async {
    if (!Platform.isAndroid && !Platform.isIOS) return false;

    await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
    try {
      await MobileAds.instance.initialize();
    } catch (error) {
      debugPrint('AdMob 초기화 실패: $error');
    }
    return true;
  }

  static String get bannerAdUnitId {
    if (Platform.isAndroid) {
      return dotenv.env['ADMOB_ANDROID_BANNER_ID'] ?? '';
    } else if (Platform.isIOS) {
      return dotenv.env['ADMOB_IOS_BANNER_ID'] ?? '';
    }
    throw UnsupportedError('지원하지 않는 플랫폼입니다.');
  }

  static String get interstitialAdUnitId {
    if (Platform.isAndroid) {
      return dotenv.env['ADMOB_ANDROID_INTERSTITIAL_ID'] ?? '';
    } else if (Platform.isIOS) {
      return dotenv.env['ADMOB_IOS_INTERSTITIAL_ID'] ?? '';
    }
    throw UnsupportedError('지원하지 않는 플랫폼입니다.');
  }
}

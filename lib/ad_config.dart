import 'package:flutter/foundation.dart';

/// AdMob identifiers. Debug builds always use Google's sample test units.
///
/// Before uploading to the stores, replace the release values with the
/// app ID and ad units from https://apps.admob.com
abstract final class AdConfig {
  static const androidAppId = 'ca-app-pub-3940256099942544~3347511713';
  static const iosAppId = 'ca-app-pub-3940256099942544~1458002511';

  static bool get useTestAds => kDebugMode;

  static String banner({required bool android}) {
    if (useTestAds) {
      return android
          ? 'ca-app-pub-3940256099942544/6300978111'
          : 'ca-app-pub-3940256099942544/2934735716';
    }
    return android
        ? 'ca-app-pub-3940256099942544/6300978111'
        : 'ca-app-pub-3940256099942544/2934735716';
  }

  static String interstitial({required bool android}) {
    if (useTestAds) {
      return android
          ? 'ca-app-pub-3940256099942544/1033173712'
          : 'ca-app-pub-3940256099942544/4411468910';
    }
    return android
        ? 'ca-app-pub-3940256099942544/1033173712'
        : 'ca-app-pub-3940256099942544/4411468910';
  }

  static String rewarded({required bool android}) {
    if (useTestAds) {
      return android
          ? 'ca-app-pub-3940256099942544/5224354917'
          : 'ca-app-pub-3940256099942544/1712485313';
    }
    return android
        ? 'ca-app-pub-3940256099942544/5224354917'
        : 'ca-app-pub-3940256099942544/1712485313';
  }
}

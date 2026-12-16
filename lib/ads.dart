import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import 'ad_config.dart';
import 'app_colors.dart';

abstract final class AdPlacements {
  static bool get supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static String get bannerUnitId =>
      AdConfig.banner(android: Platform.isAndroid);

  static String get interstitialUnitId =>
      AdConfig.interstitial(android: Platform.isAndroid);

  static String get rewardedUnitId =>
      AdConfig.rewarded(android: Platform.isAndroid);

  static Future<void> start() async {
    if (!supported) return;
    try {
      await MobileAds.instance.initialize();
      await InterstitialAds.prepare();
      await RewardedAds.prepare();
    } catch (_) {}
  }
}

class InterstitialAds {
  static InterstitialAd? _ready;
  static bool _loading = false;
  static bool _showing = false;

  static Future<void> prepare() async {
    if (!AdPlacements.supported || _ready != null || _loading) return;
    _loading = true;
    try {
      await InterstitialAd.load(
        adUnitId: AdPlacements.interstitialUnitId,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _ready = ad;
            _loading = false;
          },
          onAdFailedToLoad: (error) {
            _ready = null;
            _loading = false;
          },
        ),
      );
    } catch (_) {
      _loading = false;
    }
  }

  /// Full-screen ad at a natural screen change (opening the camera).
  static Future<void> show() async {
    if (!AdPlacements.supported || _showing) return;
    final ad = _ready;
    if (ad == null) {
      unawaited(prepare());
      return;
    }
    _showing = true;
    _ready = null;
    unawaited(prepare());
    final done = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _showing = false;
        if (!done.isCompleted) done.complete();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _showing = false;
        if (!done.isCompleted) done.complete();
      },
    );
    try {
      await ad.show();
      await done.future.timeout(const Duration(minutes: 2), onTimeout: () {});
    } catch (_) {
      _showing = false;
      ad.dispose();
    }
  }
}

class RewardedAds {
  static RewardedAd? _ready;
  static bool _loading = false;
  static bool _showing = false;

  static Future<void> prepare() async {
    if (!AdPlacements.supported || _ready != null || _loading) return;
    _loading = true;
    try {
      await RewardedAd.load(
        adUnitId: AdPlacements.rewardedUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            _ready = ad;
            _loading = false;
          },
          onAdFailedToLoad: (error) {
            _ready = null;
            _loading = false;
          },
        ),
      );
    } catch (_) {
      _loading = false;
    }
  }

  /// User-started video. Returns true only if the reward was earned.
  static Future<bool> show() async {
    if (!AdPlacements.supported || _showing) return false;
    var ad = _ready;
    if (ad == null) {
      await prepare();
      ad = _ready;
    }
    if (ad == null) return false;
    _showing = true;
    _ready = null;
    var earned = false;
    final done = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _showing = false;
        unawaited(prepare());
        if (!done.isCompleted) done.complete();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _showing = false;
        unawaited(prepare());
        if (!done.isCompleted) done.complete();
      },
    );
    try {
      await ad.show(
        onUserEarnedReward: (ad, reward) {
          earned = true;
        },
      );
      await done.future.timeout(const Duration(minutes: 2), onTimeout: () {});
    } catch (_) {
      _showing = false;
      ad.dispose();
      unawaited(prepare());
    }
    return earned;
  }
}

class HomeBannerAd extends StatefulWidget {
  const HomeBannerAd({super.key});

  @override
  State<HomeBannerAd> createState() => _HomeBannerAdState();
}

class _HomeBannerAdState extends State<HomeBannerAd> {
  BannerAd? _ad;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    if (!AdPlacements.supported) return;
    final ad = BannerAd(
      size: AdSize.banner,
      adUnitId: AdPlacements.bannerUnitId,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) return;
          setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          _ad = null;
          if (!mounted) return;
          setState(() => _loaded = false);
        },
      ),
    );
    _ad = ad;
    ad.load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return ColoredBox(
      color: AppColors.card,
      child: SafeArea(
        top: false,
        child: Center(
          child: SizedBox(
            width: ad.size.width.toDouble(),
            height: ad.size.height.toDouble(),
            child: AdWidget(ad: ad),
          ),
        ),
      ),
    );
  }
}

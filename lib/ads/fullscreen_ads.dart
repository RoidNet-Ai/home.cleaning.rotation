import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../upgrade/pro_store.dart';
import 'ad_config.dart';
import 'ads_init.dart';

enum RewardedOutcome { earned, dismissed, failed, unavailable }

/// Full-screen ads with preload + exponential backoff (2s -> 64s) and strict
/// caps. Pro removes everything. Nothing shows over paywall/purchase: callers
/// only invoke interstitial after a finished session, app-open on resume.
abstract final class FullScreenAds {
  static DateTime _lastFullScreenClosed = DateTime.fromMillisecondsSinceEpoch(0);
  static bool _showing = false;

  static bool get _blocked =>
      kIsWeb || !AdConfig.isConfigured || ProStore.instance.pro || _showing;

  static AdRequest get _request =>
      AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized);

  static void _closed(String kind) {
    _showing = false;
    _lastFullScreenClosed = DateTime.now();
    debugPrint('${AdsInit.logTag}: $kind closed');
  }

  // ---------------- rewarded (preload, opt-in only) ----------------
  static RewardedAd? _rewarded;
  static bool _rewardedLoading = false;
  static int _rewardedRetry = 2;
  static final ValueNotifier<bool> rewardedReady = ValueNotifier<bool>(false);

  static Future<void> preloadRewarded() async {
    if (_blocked || _rewarded != null || _rewardedLoading) return;
    if (!await AdsInit.whenReady()) {
      Future<void>.delayed(const Duration(seconds: 5), preloadRewarded);
      return;
    }
    if (_blocked || _rewarded != null || _rewardedLoading) return;
    _rewardedLoading = true;
    await RewardedAd.load(
      adUnitId: AdConfig.rewardedUnitId,
      request: _request,
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewarded = ad;
          _rewardedLoading = false;
          _rewardedRetry = 2;
          rewardedReady.value = true;
          debugPrint(
            '${AdsInit.logTag}: rewarded loaded '
            '${ad.responseInfo?.loadedAdapterResponseInfo?.adSourceName}',
          );
        },
        onAdFailedToLoad: (error) {
          _rewardedLoading = false;
          rewardedReady.value = false;
          debugPrint(
            '${AdsInit.logTag}: rewarded failed ${error.code} ${error.message} retry=${_rewardedRetry}s',
          );
          final wait = _rewardedRetry;
          _rewardedRetry = wait >= 64 ? 64 : wait * 2;
          Future<void>.delayed(Duration(seconds: wait), preloadRewarded);
        },
      ),
    );
  }

  static Future<RewardedOutcome> showRewarded() async {
    if (kIsWeb || !AdConfig.isConfigured) return RewardedOutcome.unavailable;
    if (!await AdsInit.whenReady()) return RewardedOutcome.unavailable;
    if (_rewarded == null) {
      await preloadRewarded();
      // Give a cold load a short, bounded chance instead of hanging.
      for (var i = 0; i < 20 && _rewarded == null && _rewardedLoading; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    final ad = _rewarded;
    if (ad == null) return RewardedOutcome.failed;
    _rewarded = null;
    rewardedReady.value = false;
    var earned = false;
    final done = Completer<void>();
    _showing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) =>
          debugPrint('${AdsInit.logTag}: rewarded shown'),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _closed('rewarded');
        if (!done.isCompleted) done.complete();
        unawaited(preloadRewarded());
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('${AdsInit.logTag}: rewarded show failed ${error.message}');
        ad.dispose();
        _closed('rewarded');
        if (!done.isCompleted) done.complete();
        unawaited(preloadRewarded());
      },
    );
    try {
      await ad.show(onUserEarnedReward: (_, _) => earned = true);
    } catch (e) {
      debugPrint('${AdsInit.logTag}: rewarded show threw $e');
      _showing = false;
      return RewardedOutcome.failed;
    }
    await done.future.timeout(const Duration(minutes: 3), onTimeout: () {});
    debugPrint('${AdsInit.logTag}: rewarded earned=$earned');
    return earned ? RewardedOutcome.earned : RewardedOutcome.dismissed;
  }

  // ---------------- interstitial (after a session, capped) ----------------
  static InterstitialAd? _interstitial;
  static bool _interLoading = false;
  static int _interRetry = 2;
  static const _interLastKey = 'ads.inter.last';
  static const _interDayKey = 'ads.inter.day';
  static const _interCountKey = 'ads.inter.count';

  static Future<bool> _interAllowed() async {
    final prefs = SharedPreferencesAsync();
    final now = DateTime.now();
    final last = await prefs.getInt(_interLastKey) ?? 0;
    if (now.millisecondsSinceEpoch - last < 180 * 1000) return false;
    final day = '${now.year}-${now.month}-${now.day}';
    final count =
        (await prefs.getString(_interDayKey)) == day
            ? (await prefs.getInt(_interCountKey) ?? 0)
            : 0;
    return count < 3;
  }

  static Future<void> preloadInterstitial() async {
    if (_blocked || _interstitial != null || _interLoading) return;
    if (!await AdsInit.whenReady()) {
      Future<void>.delayed(const Duration(seconds: 5), preloadInterstitial);
      return;
    }
    if (_blocked || _interstitial != null || _interLoading) return;
    if (!await _interAllowed()) return;
    _interLoading = true;
    await InterstitialAd.load(
      adUnitId: AdConfig.interstitialUnitId,
      request: _request,
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial = ad;
          _interLoading = false;
          _interRetry = 2;
          debugPrint(
            '${AdsInit.logTag}: interstitial loaded '
            '${ad.responseInfo?.loadedAdapterResponseInfo?.adSourceName}',
          );
        },
        onAdFailedToLoad: (error) {
          _interLoading = false;
          debugPrint(
            '${AdsInit.logTag}: interstitial failed ${error.code} ${error.message} retry=${_interRetry}s',
          );
          final wait = _interRetry;
          _interRetry = wait >= 64 ? 64 : wait * 2;
          Future<void>.delayed(Duration(seconds: wait), preloadInterstitial);
        },
      ),
    );
  }

  /// Only after a finished day/session. At most once per 3 minutes, 3/day,
  /// and never right after another full-screen ad.
  static Future<void> maybeShowInterstitial() async {
    // No SDK key means no interstitial can ever load. Return at once instead of
    // walking a consent path that has already ended: that wait is what froze
    // the finish button on the celebration screen.
    if (!AdConfig.isConfigured || AdsInit.state == AdsState.unconfigured) return;
    if (_blocked) return;
    if (DateTime.now().difference(_lastFullScreenClosed).inSeconds < 30) {
      return;
    }
    // A caller may be finishing a session; a stuck platform read must not
    // become a stuck screen.
    final allowed = await _interAllowed()
        .timeout(const Duration(seconds: 1), onTimeout: () => false);
    if (!allowed) return;
    final ad = _interstitial;
    if (ad == null) {
      unawaited(preloadInterstitial());
      return;
    }
    _interstitial = null;
    final prefs = SharedPreferencesAsync();
    final now = DateTime.now();
    final day = '${now.year}-${now.month}-${now.day}';
    final count =
        (await prefs.getString(_interDayKey)) == day
            ? (await prefs.getInt(_interCountKey) ?? 0)
            : 0;
    await prefs.setInt(_interLastKey, now.millisecondsSinceEpoch);
    await prefs.setString(_interDayKey, day);
    await prefs.setInt(_interCountKey, count + 1);
    _showing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) =>
          debugPrint('${AdsInit.logTag}: interstitial shown'),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _closed('interstitial');
        unawaited(preloadInterstitial());
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint(
          '${AdsInit.logTag}: interstitial show failed ${error.message}',
        );
        ad.dispose();
        _closed('interstitial');
        unawaited(preloadInterstitial());
      },
    );
    await ad.show();
  }

  // ---------------- app open (warm resume, capped) ----------------
  static AppOpenAd? _appOpen;
  static DateTime? _appOpenLoadedAt;
  static bool _aoLoading = false;
  static int _aoRetry = 2;
  static DateTime? _pausedAt;
  static bool _firstResume = true;

  static Future<void> preloadAppOpen() async {
    if (_blocked || _appOpen != null || _aoLoading) return;
    if (!await AdsInit.whenReady()) {
      Future<void>.delayed(const Duration(seconds: 5), preloadAppOpen);
      return;
    }
    if (_blocked || _appOpen != null || _aoLoading) return;
    _aoLoading = true;
    await AppOpenAd.load(
      adUnitId: AdConfig.appOpenUnitId,
      request: _request,
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _appOpen = ad;
          _appOpenLoadedAt = DateTime.now();
          _aoLoading = false;
          _aoRetry = 2;
          debugPrint(
            '${AdsInit.logTag}: appopen loaded '
            '${ad.responseInfo?.loadedAdapterResponseInfo?.adSourceName}',
          );
        },
        onAdFailedToLoad: (error) {
          _aoLoading = false;
          debugPrint(
            '${AdsInit.logTag}: appopen failed ${error.code} ${error.message} retry=${_aoRetry}s',
          );
          final wait = _aoRetry;
          _aoRetry = wait >= 64 ? 64 : wait * 2;
          Future<void>.delayed(Duration(seconds: wait), preloadAppOpen);
        },
      ),
    );
  }

  static void onPaused() {
    _pausedAt = DateTime.now();
    unawaited(preloadAppOpen());
  }

  /// Warm start only: never on first launch/onboarding, never after a short
  /// background peek, never right after another full-screen ad, 4h expiry.
  static Future<void> onResumed({required bool onboardingDone}) async {
    if (_firstResume) {
      _firstResume = false;
      unawaited(preloadAppOpen());
      return;
    }
    if (_blocked || !onboardingDone) return;
    final paused = _pausedAt;
    if (paused == null ||
        DateTime.now().difference(paused).inSeconds < 30) {
      return;
    }
    if (DateTime.now().difference(_lastFullScreenClosed).inSeconds < 60) {
      return;
    }
    final ad = _appOpen;
    final loadedAt = _appOpenLoadedAt;
    if (ad == null || loadedAt == null) {
      unawaited(preloadAppOpen());
      return;
    }
    _appOpen = null;
    _appOpenLoadedAt = null;
    if (DateTime.now().difference(loadedAt).inHours >= 4) {
      ad.dispose();
      unawaited(preloadAppOpen());
      return;
    }
    _showing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) =>
          debugPrint('${AdsInit.logTag}: appopen shown'),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _closed('appopen');
        unawaited(preloadAppOpen());
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('${AdsInit.logTag}: appopen show failed ${error.message}');
        ad.dispose();
        _closed('appopen');
        unawaited(preloadAppOpen());
      },
    );
    await ad.show();
  }

  static void preloadAll() {
    unawaited(preloadRewarded());
    unawaited(preloadInterstitial());
    unawaited(preloadAppOpen());
  }
}

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';
import 'ads_init.dart';

enum RewardedOutcome { earned, dismissed, failed, unavailable }

/// Loads and shows one rewarded ad. The reward is only reported when the
/// SDK says the user earned it; dismissal and load failure are distinct
/// outcomes so the UI never blames the user or the network wrongly.
abstract final class RewardedAdService {
  static Future<RewardedOutcome> show() async {
    if (kIsWeb || !AdConfig.isConfigured) return RewardedOutcome.unavailable;
    await AdsInit.whenReady();
    if (!AdsInit.adsReady.value) return RewardedOutcome.unavailable;
    RewardedAd? ad;
    try {
      ad = await _load();
    } catch (e) {
      debugPrint('${AdsInit.logTag}: rewarded load failed $e');
      return RewardedOutcome.failed;
    }
    if (ad == null) return RewardedOutcome.failed;
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) => ad.dispose(),
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('${AdsInit.logTag}: rewarded show failed ${error.message}');
        ad.dispose();
      },
    );
    try {
      await ad.show(
        onUserEarnedReward: (_, _) => earned = true,
      );
    } catch (e) {
      debugPrint('${AdsInit.logTag}: rewarded show threw $e');
      return RewardedOutcome.failed;
    }
    debugPrint('${AdsInit.logTag}: rewarded earned=$earned');
    return earned ? RewardedOutcome.earned : RewardedOutcome.dismissed;
  }

  static Future<RewardedAd?> _load() async {
    RewardedAd? loaded;
    Object? failure;
    await RewardedAd.load(
      adUnitId: AdConfig.rewardedUnitId,
      request: AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => loaded = ad,
        onAdFailedToLoad: (error) => failure = error,
      ),
    );
    if (failure != null) {
      debugPrint('${AdsInit.logTag}: rewarded failed $failure');
      return null;
    }
    return loaded;
  }
}

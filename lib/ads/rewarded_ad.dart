// Kept as a shim: rewarded now lives in fullscreen_ads.dart with preload.
export 'fullscreen_ads.dart' show RewardedOutcome;

import 'fullscreen_ads.dart';

abstract final class RewardedAdService {
  static Future<RewardedOutcome> show() => FullScreenAds.showRewarded();
}

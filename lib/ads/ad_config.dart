import 'package:flutter/foundation.dart';

/// The AdMob identifiers this app is wired to, read from its own record on
/// account pub-1953373847953177.
///
/// They are committed here rather than passed in at build time. The fleet's
/// silent failure was a build that fell back to Google's test publisher: it
/// looked wired, served nothing and earned nothing. There is no fallback here.
/// [isConfigured] is the one thing the rest of the app reads, and an id that is
/// missing, malformed or Google's test publisher turns ads off.
class AdConfig {
  AdConfig._();

  /// Google's test publisher. Nothing in this app may point at it.
  static const String testPublisher = 'ca-app-pub-3940256099942544';

  /// The app records: home.cleaning.rotation, Android ca-app-pub-1953373847953177~4763136739
  /// and iOS ca-app-pub-1953373847953177~3941009655.
  static const String androidAppId = 'ca-app-pub-1953373847953177~4763136739';
  static const String iosAppId = 'ca-app-pub-1953373847953177~3941009655';

  /// The five usual units of each record, live-verified in AdMob
  /// 2026-12-15 (run 49543406652). All five formats are wired and shown:
  /// banner above the bottom bar, native labelled in the rooms list,
  /// interstitial after a finished session, app-open on warm resume and
  /// rewarded as the visible unlock entry. Pro removes all of them.
  static const String androidBannerUnitId =
      'ca-app-pub-1953373847953177/2442601864';
  static const String iosBannerUnitId =
      'ca-app-pub-1953373847953177/2627927986';
  static const String androidInterstitialUnitId =
      'ca-app-pub-1953373847953177/3011071366';
  static const String iosInterstitialUnitId =
      'ca-app-pub-1953373847953177/8319238367';
  static const String androidRewardedUnitId =
      'ca-app-pub-1953373847953177/9576479715';
  static const String iosRewardedUnitId =
      'ca-app-pub-1953373847953177/6379470734';
  static const String androidNativeUnitId =
      'ca-app-pub-1953373847953177/9770427547';
  static const String iosNativeUnitId =
      'ca-app-pub-1953373847953177/5693075026';
  static const String androidAppOpenUnitId =
      'ca-app-pub-1953373847953177/7611168064';
  static const String iosAppOpenUnitId =
      'ca-app-pub-1953373847953177/7688682970';

  /// Ads are non-personalised on iOS, always: no tracking permission is asked
  /// for and no advertising identifier is used, so the app needs no prompt and
  /// no tracking declaration.
  static bool nonPersonalized = true;

  /// Capture builds only: the store set is photographed on a device, and a
  /// live ad is not part of the app a buyer is looking at. The screenshot job
  /// passes --dart-define=CAPTURE_MODE=true; every other build leaves ads on.
  static const bool captureMode =
      bool.fromEnvironment('CAPTURE_MODE') && !kReleaseMode;

  static bool get isIos => defaultTargetPlatform == TargetPlatform.iOS;

  static String get appId => isIos ? iosAppId : androidAppId;

  /// Proof builds (ADMOB_PROOF=true) serve Google's public test units so the
  /// Ads serve check can prove the ad path end to end: SDK ready, request made,
  /// creative drawn. A release build cannot take this path - both values are
  /// compile-time constants - so this is not an unused branch, it is compiled out.
  static const bool proofMode =
      bool.fromEnvironment('ADMOB_PROOF') && !kReleaseMode;

  static const String _proofBannerAndroid =
      'ca-app-pub-3940256099942544/6300978111';
  static const String _proofBannerIos =
      'ca-app-pub-3940256099942544/2934735716';

  static String get bannerUnitId => proofMode
      ? (isIos ? _proofBannerIos : _proofBannerAndroid)
      : (isIos ? iosBannerUnitId : androidBannerUnitId);

  static String get rewardedUnitId =>
      isIos ? iosRewardedUnitId : androidRewardedUnitId;

  static String get interstitialUnitId =>
      isIos ? iosInterstitialUnitId : androidInterstitialUnitId;

  static String get appOpenUnitId =>
      isIos ? iosAppOpenUnitId : androidAppOpenUnitId;

  static String get nativeUnitId =>
      isIos ? iosNativeUnitId : androidNativeUnitId;

  /// True only when every identifier this app uses is a real one.
  static bool get isConfigured =>
      !captureMode &&
      isReal(androidAppId) &&
      isReal(iosAppId) &&
      isReal(androidBannerUnitId) &&
      isReal(iosBannerUnitId) &&
      isReal(androidRewardedUnitId) &&
      isReal(iosRewardedUnitId) &&
      isReal(androidInterstitialUnitId) &&
      isReal(iosInterstitialUnitId) &&
      isReal(androidNativeUnitId) &&
      isReal(iosNativeUnitId) &&
      isReal(androidAppOpenUnitId) &&
      isReal(iosAppOpenUnitId);

  static final RegExp _shape = RegExp(r'^ca-app-pub-\d{16}[~/]\d+$');

  /// A real AdMob id: the publisher and unit shape, and not the test publisher.
  static bool isReal(String id) =>
      _shape.hasMatch(id) && (proofMode || !id.startsWith(testPublisher));
}

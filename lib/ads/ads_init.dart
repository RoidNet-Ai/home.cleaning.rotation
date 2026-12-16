import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';

enum AdsState { unconfigured, consentFailed, consentDenied, initFailed, ready }

/// Consent, then the ads SDK. [whenReady] ALWAYS completes (true = ads may
/// load, false = terminal failure) and times out, so no banner/rewarded can
/// hang forever waiting on a consent path that already ended — the 1.0 bug.
class AdsInit {
  AdsInit._();

  static final ValueNotifier<bool> adsReady = ValueNotifier<bool>(false);
  static Completer<bool> _done = Completer<bool>();

  static Future<bool> whenReady({
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (adsReady.value) return true;
    // Unconfigured is terminal, not pending: with no SDK key nothing will ever
    // become ready, so waiting the full timeout for it is how a route change
    // ends up hostage to an ad that cannot exist. Answer now.
    if (state == AdsState.unconfigured) return false;
    try {
      return await _done.future.timeout(timeout);
    } on TimeoutException {
      debugPrint('$logTag: whenReady timeout state=${state.name}');
      return adsReady.value;
    }
  }

  static AdsState state = AdsState.unconfigured;
  static String? error;
  static const String logTag = 'AdsInit';

  static String get logLine =>
      error == null ? '$logTag: ${state.name}' : '$logTag: ${state.name} $error';

  static void _finish(AdsState s) {
    state = s;
    adsReady.value = s == AdsState.ready;
    if (!_done.isCompleted) _done.complete(adsReady.value);
    debugPrint(logLine);
  }

  static Future<AdsState> start({
    Future<bool> Function()? askConsent,
    Future<bool> Function()? canRequestAds,
    Future<void> Function()? initialize,
    bool? configured,
  }) async {
    if (_done.isCompleted) _done = Completer<bool>();
    adsReady.value = false;
    error = null;
    if (kIsWeb || !(configured ?? AdConfig.isConfigured)) {
      _finish(AdsState.unconfigured);
      return state;
    }
    AdConfig.nonPersonalized = defaultTargetPlatform == TargetPlatform.iOS;
    final check =
        canRequestAds ?? () => ConsentInformation.instance.canRequestAds();
    var allowed = false;
    try {
      allowed = await (askConsent ?? _askConsent)()
          .timeout(const Duration(seconds: 30));
    } catch (e) {
      error = '$e';
      debugPrint('$logTag: consent update failed $error');
      try {
        allowed = await check();
      } catch (_) {
        allowed = false;
      }
      if (!allowed) {
        _finish(AdsState.consentFailed);
        return state;
      }
    }
    if (!allowed) {
      _finish(AdsState.consentDenied);
      return state;
    }
    debugPrint('$logTag: canRequestAds=$allowed');
    try {
      // Age/content targeting before initialize (ads.md section 6): general
      // adult household audience, not child-directed, PG ceiling.
      if (initialize == null) {
        await MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(maxAdContentRating: MaxAdContentRating.pg),
        );
      }
      await (initialize ?? MobileAds.instance.initialize)()
          .timeout(const Duration(seconds: 30));
    } catch (e) {
      error = '$e';
      _finish(AdsState.initFailed);
      return state;
    }
    _finish(AdsState.ready);
    return state;
  }

  static Future<bool> _askConsent() async {
    await _updateConsentInfo(retries: 1);
    await ConsentForm.loadAndShowConsentFormIfRequired((FormError? e) {
      if (e != null) debugPrint('$logTag: consent form ${e.message}');
    });
    return ConsentInformation.instance.canRequestAds();
  }

  static Future<void> _updateConsentInfo({required int retries}) async {
    final done = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () {
        if (!done.isCompleted) done.complete();
      },
      (FormError e) {
        if (!done.isCompleted) {
          done.completeError(StateError('consent ${e.errorCode}: ${e.message}'));
        }
      },
    );
    try {
      await done.future.timeout(const Duration(seconds: 15));
    } catch (_) {
      if (retries <= 0) rethrow;
      await Future<void>.delayed(const Duration(seconds: 3));
      await _updateConsentInfo(retries: retries - 1);
    }
  }

  /// Settings privacy-options entry (UMP): visible only when required.
  static Future<bool> privacyOptionsRequired() async {
    try {
      final status = await ConsentInformation.instance
          .getPrivacyOptionsRequirementStatus();
      return status == PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      return false;
    }
  }

  static Future<void> showPrivacyOptions() async {
    final done = Completer<void>();
    ConsentForm.showPrivacyOptionsForm((FormError? e) {
      if (e != null) debugPrint('$logTag: privacy options ${e.message}');
      if (!done.isCompleted) done.complete();
    });
    await done.future.timeout(
      const Duration(seconds: 60),
      onTimeout: () {},
    );
    // Consent may have changed; re-run the gate so ads follow the new choice.
    await start();
  }

  static void openAdInspector() {
    MobileAds.instance.openAdInspector((error) {
      if (error != null) debugPrint('$logTag: ad inspector ${error.message}');
    });
  }
}

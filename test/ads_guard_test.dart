import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/ads/ads_init.dart';
import 'package:home_cleaning_rotation/ads/fullscreen_ads.dart';

/// Navigation must never wait on an ad.
///
/// The finish-day button awaited the interstitial before it popped, and on a
/// device with no ad SDK key the app sat on the celebration screen doing
/// nothing. These hold the two halves of the fix: an unconfigured ads stack
/// answers at once instead of waiting out a timeout, and a call that cannot
/// show an ad returns immediately.
void main() {
  test('whenReady answers at once before anything has started', () async {
    // The state that froze the finish button: nothing has started yet, so the
    // ads stack is unconfigured. Waiting out a timeout there is waiting for
    // something that is never coming.
    expect(AdsInit.state, AdsState.unconfigured);
    final clock = Stopwatch()..start();
    // A short timeout so the old behaviour fails fast rather than hanging the
    // suite for the production twenty seconds.
    final ready = await AdsInit.whenReady(timeout: const Duration(seconds: 5));
    clock.stop();
    expect(ready, isFalse);
    expect(
      clock.elapsedMilliseconds,
      lessThan(200),
      reason: 'unconfigured ads are terminal, so this must not wait: took '
          '${clock.elapsedMilliseconds}ms',
    );
  });

  test('the interstitial call returns at once when it cannot show', () async {
    final clock = Stopwatch()..start();
    await FullScreenAds.maybeShowInterstitial();
    clock.stop();
    expect(
      clock.elapsedMilliseconds,
      lessThan(200),
      reason: 'a call that cannot show an ad must not hold the caller: took '
          '${clock.elapsedMilliseconds}ms',
    );
  });
}

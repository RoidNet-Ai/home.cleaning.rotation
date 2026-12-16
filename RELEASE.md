# Release readiness

What a green CI job proves here, and what it does not. The distinction is the
point: a green job means the branches below marked proven actually ran. It does
not mean every branch of every guard has ever executed.

This app was rebuilt for 1.1.0+4 (ads, paywall, new flows) and the test suite
was replaced at the same time. The guards below were re-added after that rebuild
as tests only, without changing app behaviour. Nothing in the rebuilt app has
been through the Android QA workflow yet, so the only runner proof here is for
the version before the rebuild.

## Proven by a real run

- The suite and the screens: run 49753011957 on 68843ac. `flutter analyze`
  clean, 21 tests passing on a runner (the five guards included), the walk
  passing on a device, the frame check passing with 8 app frames all at or over
  the size floor and 70 whole-display frames of which 65 differ from the launch
  frame, and both Gradle caches restoring or saving.
- The walk itself: it starts on a fresh install, walks the four onboarding
  steps, and photographs each screen, the first task the app opens by itself,
  the celebration, and home after the finish button.

## The defect the walk found

The finish-day button awaited the interstitial before it popped, so on a device
with no ad SDK key the celebration screen sat there and the tap did nothing.
Fixed in 7e1900c: navigation never waits on an ad, unconfigured ads answer at
once, and a stuck platform read gives up after a second. test/ads_guard_test.dart
holds both halves of that shut.

## Only covered by a unit test, never run for real

- The walk's retry after a refused artifact mirror (a 429 from
  repo.maven.apache.org). The retry has only ever executed against a stub, in
  test/walk_retry_test.dart.
- The walk's other branch: it ran and failed its own tests, so it is not
  retried.
- The frame check's four failure branches: a flat frame under the size floor,
  frames stuck on the splash screen, no app frames at all, and a single
  whole-display frame.
- The frame-check step's `if: always()` path, that is, what it does when the
  walk itself failed and left partial frames.
- The failure branches of the font-source, icon-name and glyph-coverage guards.
  All three were watched failing locally - the glyph one by planting a character
  no shipped face carries (U+4E00) - but none has failed on a runner.

## Not proven by anything visual

- The English icon name. No frame we capture shows the launcher, so the name
  under the icon rests on the Android and iOS resource files and on
  test/app_name_test.dart holding them to the same words, not on a screenshot.

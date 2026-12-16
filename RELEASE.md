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

- The pre-rebuild app (commit 70391ad, run 49236312190): `flutter analyze`
  clean, 84 tests passing, the walk passing on a device, the frame check
  passing with its two counts, and the Gradle cache restoring from its key.
- The workflow wiring itself: the walk runs through tools/walk_emulator.sh and
  the frames are checked by tools/check_frames.sh, both on every dispatch.

## Not yet proven for the rebuilt app

- The suite: 19 tests across 7 files, run locally only. The next dispatched run
  is the first that can prove it on a runner.
- The screens: no frame of the rebuilt app has been photographed by the walk.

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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/l10n/app_localizations.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'wait.dart';

/// Runs on a real Android emulator and captures what the app actually draws.
///
/// The rebuild replaced this walk with a boot smoke test that took no
/// screenshots, so a green emulator job proved the app started and nothing
/// about its screens. This walks the path a new person walks - the four
/// onboarding steps, then straight into the first task - and photographs each
/// screen on the way, which is what the frame check needs in order to mean
/// anything.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // convertFlutterSurfaceToImage keeps the previous frame on the surface until
  // the next one is painted, so a shot taken straight after pumpAndSettle shows
  // the screen we just left. Pump again before every grab.
  Future<void> capture(WidgetTester t, String name) async {
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    await binding.takeScreenshot(name);
  }

  testWidgets('walk onboarding to the first task', (t) async {
    await binding.convertFlutterSurfaceToImage();
    t.binding.platformDispatcher.localeTestValue = const Locale('ar');
    addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);

    await t.pumpWidget(const ProviderScope(child: CleaningApp()));
    await t.pumpAndSettle();

    // Every wait below reads its text from the app's own string table, never
    // from a copy typed here: a renamed label then fails at compile time, not
    // twenty seconds into a run.
    final context = t.element(find.byType(Scaffold).first);
    final l = AppLocalizations.of(context)!;

    expect(find.text(l.onbRooms), findsWidgets,
        reason: 'a fresh install has to start on the first onboarding step');
    await capture(t, 'cleaning-onboarding-rooms-ar');

    await t.tap(find.text(l.next));
    await until(t, find.text(l.onbMinutes));
    await capture(t, 'cleaning-onboarding-minutes-ar');

    await t.tap(find.text(l.next));
    await until(t, find.text(l.onbFamily));
    await capture(t, 'cleaning-onboarding-family-ar');

    await t.tap(find.text(l.next));
    await until(t, find.text(l.onbReminder));
    await capture(t, 'cleaning-onboarding-reminder-ar');

    // No reminder is picked: choosing one raises the system permission dialog,
    // which is not the app and cannot be tapped from here.
    await t.tap(find.text(l.letsGo));
    await until(t, find.text(l.taskDone), timeout: const Duration(seconds: 40));
    await capture(t, 'cleaning-first-task-ar');

    await t.tap(find.text(l.taskDone));
    await until(t, find.text(l.nextTask));
    await capture(t, 'cleaning-task-done-ar');

    // Finishing the day should land back on home. On the first device run it
    // did not, and a 40 second wait could not say whether the button was dead,
    // whether the app went back to onboarding underneath, or whether it simply
    // needed longer. Give it eight seconds, photograph whatever is on screen,
    // and fail with which of those three it actually was.
    await t.tap(find.text(l.finishDay));
    await t.pump(const Duration(seconds: 8));
    await capture(t, 'cleaning-after-finish-ar');
    if (find.text(l.homeTitle).evaluate().isEmpty) {
      final stillCelebrating = find.text(l.nextTask).evaluate().isNotEmpty;
      final backOnOnboarding = find.text(l.onbReminder).evaluate().isNotEmpty;
      fail(
        'after tapping "${l.finishDay}" the app did not reach home: '
        'celebration still on screen=$stillCelebrating, '
        'onboarding still on screen=$backOnOnboarding',
      );
    }
    await capture(t, 'cleaning-home-ar');
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Runs on a real Android emulator and captures what the app actually draws.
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

  // Waits for the screen a tap was supposed to reach, instead of assuming
  // pumpAndSettle covered it. The finish tap writes through a platform channel,
  // and a settle can return while that write is still in flight, which makes the
  // next expectation race the navigation.
  Future<void> until(WidgetTester t, Finder finder) async {
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 200));
      if (finder.evaluate().isNotEmpty) return;
    }
    fail('never appeared: $finder');
  }

  testWidgets('walk the cleaning flow and capture the real screens', (t) async {
    await binding.convertFlutterSurfaceToImage();
    t.binding.platformDispatcher.localeTestValue = const Locale('ar');
    addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);

    await t.pumpWidget(const ProviderScope(child: CleaningApp()));
    await t.pumpAndSettle();
    expect(find.text('كم عندك من وقت للتنظيف؟'), findsWidgets);
    await capture(t, 'cleaning-home-ar');

    await t.tap(find.text('١٠ دقائق'));
    await t.pumpAndSettle();
    expect(find.text('لأي غرض تنظّف اليوم؟'), findsWidgets);
    await capture(t, 'cleaning-choose-ar');

    await t.tap(find.byTooltip('الإعدادات'));
    await t.pumpAndSettle();
    expect(find.text('الإعدادات'), findsWidgets);
    await capture(t, 'cleaning-settings-ar');

    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('لأي غرض تنظّف اليوم؟'), findsWidgets);

    await t.tap(find.text('التنظيف الدوري'));
    await t.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsWidgets);
    await capture(t, 'cleaning-plan-ar');

    await t.tap(find.byType(CheckboxListTile).first);
    await t.pumpAndSettle();
    await capture(t, 'cleaning-plan-checked-ar');
    await t.tap(find.byType(CheckboxListTile).at(1));
    await until(t, find.textContaining('أنجزت'));

    await t.tap(find.text('إنهاء تنظيف اليوم'));
    await until(t, find.text('انتهيت لليوم'));
    expect(find.text('انتهيت لليوم'), findsWidgets);
    expect(find.byType(TodaySummary), findsOneWidget);
    await capture(t, 'cleaning-done-ar');

    // Back on the home screen after a finished session: the room that was just
    // cleaned now carries today's date instead of "not cleaned yet", which is
    // the whole point of the last-done line. The first home frame is taken
    // before anything has been done and can only ever show the empty case.
    // The completion screen has no back arrow: it has its own button home,
    // which is the route a person actually takes.
    await t.tap(find.text('العودة إلى البداية'));
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(find.text('كم عندك من وقت للتنظيف؟'), findsWidgets);
    // A room just cleaned sinks to the bottom of the rotation order, so its row
    // is below the fold: scroll to the line that says اليوم rather than assuming
    // it is on the first screen.
    await t.dragUntilVisible(
      find.text('اليوم').first,
      find.byType(Scrollable).first,
      const Offset(0, -220),
    );
    await t.pumpAndSettle();
    expect(find.text('اليوم'), findsWidgets);
    await capture(t, 'cleaning-home-after-ar');

    // The week's line sits under a ten-room list, so it is only on screen when
    // the list is scrolled to its end. Photograph that, or the claim that the
    // line exists is untested on a device.
    // The week line takes its number from weekWindowDays, so the isolate marks
    // sit between the words; match on the word that is always there.
    await t.dragUntilVisible(
      find.textContaining('في آخر').first,
      find.byType(Scrollable).first,
      const Offset(0, -220),
    );
    await t.pumpAndSettle();
    await capture(t, 'cleaning-home-week-ar');

    // Put the first room off and photograph the row saying so: the deferral is
    // a state a person has to be able to see, not only one the store records.
    await t.dragUntilVisible(
      find.widgetWithText(TextButton, 'ليس اليوم').first,
      find.byType(Scrollable).first,
      const Offset(0, 200),
    );
    await t.tap(find.widgetWithText(TextButton, 'ليس اليوم').first);
    await t.pumpAndSettle(const Duration(seconds: 2));
    await t.dragUntilVisible(
      find.text('مؤجّلة إلى الغد').first,
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );
    await t.pumpAndSettle();
    expect(find.text('مؤجّلة إلى الغد'), findsWidgets);
    await capture(t, 'cleaning-home-deferred-ar');
  });
}

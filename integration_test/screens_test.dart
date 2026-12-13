import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/l10n/app_localizations.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'wait.dart';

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

  testWidgets('walk the cleaning flow and capture the real screens', (t) async {
    await binding.convertFlutterSurfaceToImage();
    t.binding.platformDispatcher.localeTestValue = const Locale('ar');
    addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);

    await t.pumpWidget(const ProviderScope(child: CleaningApp()));
    await t.pumpAndSettle();
    // Every wait below reads its text from the app's own string table, never
    // from a copy typed here. Three device runs died on a literal that had
    // drifted from what the screen says; a lookup cannot drift, and a missing
    // entry fails at compile time instead of twenty seconds into a run.
    final context = t.element(find.byType(Scaffold).first);
    final l = AppLocalizations.of(context)!;
    final tenMinutes = minutesLabel(context, 10);
    final lastTaskToday = l.lastCleaned(context.num(0), 0);
    final weekLine = l.inLastWeek('').split(' ').take(2).join(' ');
    final progressLabel = l.progress('', '').split(':').first;
    expect(find.text(l.homeTitle), findsWidgets);
    await capture(t, 'cleaning-home-ar');

    await t.tap(find.text(tenMinutes));
    await until(t, find.text(l.focusQuestion));
    await capture(t, 'cleaning-choose-ar');

    await t.tap(find.byTooltip('الإعدادات'));
    await until(t, find.text(l.settings));
    await capture(t, 'cleaning-settings-ar');

    await t.tap(find.byType(BackButton));
    await until(t, find.text(l.focusQuestion));

    await t.tap(find.text(l.rotation));
    await until(t, find.byType(CheckboxListTile));
    await capture(t, 'cleaning-plan-ar');

    await t.tap(find.byType(CheckboxListTile).first);
    await t.pumpAndSettle();
    await capture(t, 'cleaning-plan-checked-ar');
    await t.tap(find.byType(CheckboxListTile).at(1));
    // Ticking is local state, so a settle is enough here; only the finish tap
    // crosses a platform channel and needs the wait below.
    await t.pumpAndSettle();

    await t.tap(find.text(l.finish));
    await until(t, find.text(l.completeTitle));
    expect(find.text(l.completeTitle), findsWidgets);
    expect(find.byType(TodaySummary), findsOneWidget);
    await capture(t, 'cleaning-done-ar');

    // Back on the home screen after a finished session: the room that was just
    // cleaned now carries today's date instead of "not cleaned yet", which is
    // the whole point of the last-done line. The first home frame is taken
    // before anything has been done and can only ever show the empty case.
    // The completion screen has no back arrow: it has its own button home,
    // which is the route a person actually takes.
    await t.tap(find.text(l.backHome));
    await until(t, find.text(l.homeTitle));
    // A room just cleaned sinks to the bottom of the rotation order, so its row
    // is below the fold: scroll to the line that says اليوم rather than assuming
    // it is on the first screen.
    await scrollUntilFound(t, find.text(lastTaskToday), step: const Offset(0, -220));
    expect(find.text(lastTaskToday), findsWidgets);
    await capture(t, 'cleaning-home-after-ar');

    // The week's line sits under a ten-room list, so it is only on screen when
    // the list is scrolled to its end. Photograph that, or the claim that the
    // line exists is untested on a device.
    // The week line takes its number from weekWindowDays, so the isolate marks
    // sit between the words; match on the word that is always there.
    await scrollUntilFound(
      t,
      find.textContaining(weekLine),
      step: const Offset(0, -220),
    );
    await capture(t, 'cleaning-home-week-ar');

    // Put the first room off and photograph the row saying so: the deferral is
    // a state a person has to be able to see, not only one the store records.
    await scrollUntilFound(
      t,
      find.widgetWithText(TextButton, l.deferRoom),
      step: const Offset(0, 200),
    );
    // The control is the last line of a card, so a scroll can stop with it
    // clipped at the top edge of the viewport. A tap on a clipped control lands
    // outside the list and nothing happens, which reads as a missing state
    // further down: bring it fully on screen first.
    await t.ensureVisible(
      find.widgetWithText(TextButton, l.deferRoom).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(TextButton, l.deferRoom).first);
    await t.pumpAndSettle(const Duration(seconds: 2));
    // The status line that changes sits above the control that was just tapped,
    // so the card's new state can be off the top of the screen while the
    // control is under the finger. Look up first, then down, and say so if
    // neither finds it: a scroll in one direction only was the failure.
    final deferred = find.text(l.deferredToday);
    // If the search below fails, the log should say which card was tapped and
    // what was actually on screen, so the next failure is a fact rather than a
    // geometry argument.
    final cards = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('home-room-'),
    );
    String tappedCard = '(unknown)';
    final tappedAncestor = find.ancestor(
      of: find.widgetWithText(TextButton, l.deferRoom).first,
      matching: cards,
    );
    if (tappedAncestor.evaluate().isNotEmpty) {
      tappedCard =
          (tappedAncestor.evaluate().first.widget.key! as ValueKey<String>)
              .value;
    }
    for (var i = 0; i < 12 && deferred.evaluate().isEmpty; i++) {
      await t.drag(find.byType(Scrollable).first, const Offset(0, 220));
      await t.pumpAndSettle();
    }
    for (var i = 0; i < 24 && deferred.evaluate().isEmpty; i++) {
      await t.drag(find.byType(Scrollable).first, const Offset(0, -220));
      await t.pumpAndSettle();
    }
    expect(
      deferred,
      findsWidgets,
      reason:
          'the deferred row was not found scrolling up or down; tapped card '
          '$tappedCard, cards in the tree at that moment: '
          '${cards.evaluate().map((e) => (e.widget.key! as ValueKey<String>).value).join(', ')}',
    );

    // The checklist rows answer two questions, how far it got and when it last
    // moved, and the second half only exists once something has been ticked.
    // This is the only screen that shows it, so the walk ticks one checklist
    // task and comes back for the frame, rather than trusting a widget test
    // about a date.
    await scrollUntilFound(t, find.text(tenMinutes), step: const Offset(0, 300));
    await t.tap(find.text(tenMinutes));
    await until(t, find.text(l.focusQuestion));
    await t.tap(find.text(l.packs));
    await until(t, find.textContaining(progressLabel));
    await capture(t, 'cleaning-packs-before-ar');

    await t.tap(find.byType(ListTile).first);
    await until(t, find.text(l.continuePack));
    await t.tap(find.text(l.continuePack));
    await until(t, find.byType(CheckboxListTile));
    await t.tap(find.byType(CheckboxListTile).first);
    await t.pumpAndSettle();
    await t.tap(find.text(l.finish));
    // A checklist session ends on its own screen: أنهيت هذه الجولة, not the
    // routine day's انتهيت لليوم. Waiting for the wrong one is a 20 second
    // timeout and a red run.
    await until(t, find.text(l.packComplete));
    await t.tap(find.text(l.backHome));
    await until(t, find.text(l.homeTitle));

    await t.tap(find.text(tenMinutes));
    await until(t, find.text(l.focusQuestion));
    await t.tap(find.text(l.packs));
    await until(t, find.textContaining(lastTaskToday));
    expect(find.textContaining(lastTaskToday), findsWidgets);
    await capture(t, 'cleaning-packs-ar');
    await capture(t, 'cleaning-home-deferred-ar');
  });
}

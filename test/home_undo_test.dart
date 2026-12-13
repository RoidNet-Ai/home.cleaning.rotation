import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/l10n/app_localizations.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'render_harness.dart';

/// Finishing a room is one tap and takes the whole room off the list. The done
/// screen offers the take-back once, but the wrong tap is usually noticed on
/// the list a moment later, after the done screen has been left behind, so the
/// same take-back is offered there while the session can still be undone.
void main() {
  setUpAll(loadAppFonts);
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('a session can be taken back from the list, not only from the '
      'screen that congratulated you', (t) async {
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    final kitchen = rooms.firstWhere((r) => r.id == 'kitchen');
    final container = ProviderContainer(
      overrides: [
        catalogProvider.overrideWith((ref) async => rooms),
        prefsProvider.overrideWithValue(SharedPreferencesAsync()),
        clockProvider.overrideWithValue(DateTime.now),
      ],
    );
    addTearDown(container.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ar'),
          theme: buildTheme(Brightness.light, arabic: true),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Home(),
        ),
      ),
    );
    for (var i = 0; i < 60; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await t.pump(const Duration(milliseconds: 30));
      if (find.byType(BudgetButtons).evaluate().isNotEmpty) break;
    }
    // Nothing has been finished yet, so there is nothing to take back and no
    // control to offer.
    expect(find.text('أخطأت؟ تراجع عن هذه الجلسة'), findsNothing);

    // Finish one task of the kitchen the way the plan screen does.
    final plan = Plan(kitchen, [kitchen.tasks.first]);
    await container
        .read(rotationProvider.notifier)
        .finish(plan, {kitchen.tasks.first.id});
    await t.pump();
    await t.pump();
    expect(container.read(rotationProvider).requireValue.undo, isNotNull);
    final undo = find.text('أخطأت؟ تراجع عن هذه الجلسة');
    // The control is the last thing on the list, so it is not built until the
    // list is walked to its end.
    await t.scrollUntilVisible(
      undo,
      240,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await t.pumpAndSettle();
    expect(undo, findsOneWidget);
    await t.tap(undo);
    for (var i = 0; i < 40; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await t.pump(const Duration(milliseconds: 25));
      if (container.read(rotationProvider).requireValue.undo == null) break;
    }
    final data = container.read(rotationProvider).requireValue;
    expect(data.undo, isNull);
    expect(data.last[kitchen.tasks.first.id], isNull);
    // The control goes with the record: a take-back that is offered with
    // nothing left to take back is a lie on the screen.
    await t.pump();
    expect(find.text('أخطأت؟ تراجع عن هذه الجلسة'), findsNothing);
  });
}

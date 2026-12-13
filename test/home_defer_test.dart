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

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('a room can be put off from the home row and brought back', (
    t,
  ) async {
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    final routine = rooms.firstWhere((r) => r.routine);
    final container = ProviderContainer(
      overrides: [
        catalogProvider.overrideWith((ref) async => rooms),
        prefsProvider.overrideWithValue(SharedPreferencesAsync()),
      ],
    );
    addTearDown(container.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ar'),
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
    expect(find.text(routine.ar), findsWidgets);
    final deferButtons = find.widgetWithText(TextButton, 'أجّلها إلى الغد');
    expect(deferButtons, findsWidgets);
    // One control per room that has something due, and no more.
    expect(deferButtons, findsWidgets);
    expect(
      find.descendant(
        of: find.byKey(ValueKey('home-room-${routine.id}')),
        matching: find.widgetWithText(TextButton, 'أجّلها إلى الغد'),
      ),
      findsOneWidget,
    );
    await t.tap(deferButtons.first);
    for (var i = 0; i < 40; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await t.pump(const Duration(milliseconds: 25));
      if (find.text('مؤجّلة إلى الغد').evaluate().isNotEmpty) break;
    }
    // A deferred room drops out of the rotation order and lands at the end of
    // the list, so its row is below the fold: scroll to it rather than assuming
    // it is on the first screen.
    await t.dragUntilVisible(
      find.text('مؤجّلة إلى الغد'),
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );
    await t.pumpAndSettle();
    expect(find.text('مؤجّلة إلى الغد'), findsOneWidget);
    expect(
      container.read(rotationProvider).value?.deferred.keys,
      contains(routine.id),
    );

    await t.tap(find.widgetWithText(TextButton, 'إرجاع').first);
    for (var i = 0; i < 40; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await t.pump(const Duration(milliseconds: 25));
      if (find.text('مؤجّلة إلى الغد').evaluate().isEmpty) break;
    }
    expect(find.text('مؤجّلة إلى الغد'), findsNothing);
  });

  testWidgets('a room with nothing due does not offer to put it off', (
    t,
  ) async {
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    final routine = rooms.firstWhere((r) => r.routine);
    final today = dayNumber(DateTime.now());
    final prefs = SharedPreferencesAsync();
    // Everything in this room was done today, so there is nothing to defer.
    await prefs.setString(
      RotationStore.storageKey,
      RotationData(
        last: {for (final chore in routine.tasks) chore.id: today},
      ).encode(),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith((ref) async => rooms),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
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
    expect(
      find.descendant(
        of: find.byKey(ValueKey('home-room-${routine.id}')),
        matching: find.widgetWithText(TextButton, 'أجّلها إلى الغد'),
      ),
      findsNothing,
      reason: 'a button that can only do nothing is worse than no button',
    );
  });

}

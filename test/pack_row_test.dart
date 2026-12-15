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

/// A checklist row answers two questions: how far it got, and when it last
/// moved. The second one is the same "when was this" a person asks of a saved
/// document, and a row that only counts ticks makes them open the checklist to
/// find out whether they touched it today or a month ago.
void main() {
  setUpAll(loadAppFonts);
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('a ticked checklist says when it last moved; an untouched one '
      'says only its progress', (t) async {
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    final packs = rooms.where((r) => !r.routine).toList();
    final ticked = packs.first;
    final untouched = packs[1];
    final today = dayNumber(DateTime.now());
    await SharedPreferencesAsync().setString(
      RotationStore.storageKey,
      RotationData(
        packs: {
          ticked.id: {ticked.tasks.first.id},
        },
        packLast: {ticked.tasks.first.id: today},
      ).encode(),
    );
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
          home: const PacksPage(minutes: 10),
        ),
      ),
    );
    for (var i = 0; i < 60; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await t.pump(const Duration(milliseconds: 30));
      if (find.textContaining('المهام المنجزة').evaluate().isNotEmpty) break;
    }
    final tickedRow = find.ancestor(
      of: find.text(ticked.ar),
      matching: find.byType(ListTile),
    );
    expect(tickedRow, findsOneWidget);
    expect(
      find.descendant(
        of: tickedRow,
        matching: find.textContaining('آخر مهمة اليوم'),
      ),
      findsOneWidget,
      reason: 'the ticked checklist does not say when it last moved',
    );
    final untouchedRow = find.ancestor(
      of: find.text(untouched.ar),
      matching: find.byType(ListTile),
    );
    expect(untouchedRow, findsOneWidget);
    expect(
      find.descendant(of: untouchedRow, matching: find.textContaining('آخر')),
      findsNothing,
      reason: 'a checklist with no ticks has no when to give',
    );
    expect(
      find.descendant(
        of: untouchedRow,
        matching: find.textContaining('المهام المنجزة'),
      ),
      findsOneWidget,
    );
  });
}

import 'dart:convert';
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

/// A home card shows two things under the room's name: when it was last done,
/// and a control that puts it off. On a room done today the status reads اليوم
/// and the control used to read ليس اليوم, so one card said both. A person
/// reads that once and stops trusting the screen, so the card is not allowed
/// to carry the same word twice, once as a fact and once as an action.
void main() {
  setUpAll(loadAppFonts);
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('a card that says اليوم says it once, not also "not today"', (
    t,
  ) async {
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    final kitchen = rooms.firstWhere((r) => r.id == 'kitchen');
    final today = dayNumber(DateTime.now());
    // One task of the kitchen done today and the rest still due: the state
    // where a card can show a status and a control at the same time.
    await SharedPreferencesAsync().setString(
      RotationStore.storageKey,
      jsonEncode({
        'last': {kitchen.tasks.first.id: today},
        'disabled': <String>[],
        'packs': <String, List<String>>{},
        'deferred': <String, int>{},
      }),
    );
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.binding.platformDispatcher.localeTestValue = const Locale('ar');
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);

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
    for (var i = 0; i < 80; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await t.pump(const Duration(milliseconds: 30));
      if (find.byType(BudgetButtons).evaluate().isNotEmpty) break;
    }
    final card = find.byKey(const ValueKey('home-room-kitchen'));
    await t.scrollUntilVisible(
      card,
      200,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await t.pumpAndSettle();
    expect(card, findsOneWidget);
    final inCard = find.descendant(
      of: card,
      matching: find.textContaining('اليوم'),
    );
    expect(
      inCard,
      findsOneWidget,
      reason:
          'the card carries اليوم more than once, so one of them is a '
          'control reading as a status',
    );

    // The three lines are one account of the room, in the order a person asks:
    // what happened last, what is still due, then what can be done about it.
    // Order is what stops them being read as three separate statements, so it
    // is measured rather than described.
    final status = find.descendant(
      of: card,
      matching: find.text('آخر مهمة اليوم'),
    );
    final due = find.descendant(
      of: card,
      matching: find.textContaining('المستحقة'),
    );
    final control = find.descendant(
      of: card,
      matching: find.widgetWithText(TextButton, 'أجّلها إلى الغد'),
    );
    expect(status, findsOneWidget);
    expect(due, findsOneWidget);
    expect(control, findsOneWidget);
    final yStatus = t.getTopLeft(status).dy;
    final yDue = t.getTopLeft(due).dy;
    final yControl = t.getTopLeft(control).dy;
    expect(
      yStatus < yDue && yDue < yControl,
      isTrue,
      reason:
          'card order is status $yStatus, due $yDue, control $yControl: '
          'the control belongs under the facts it acts on',
    );
  });
}

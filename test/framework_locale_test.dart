// The framework draws its own strings: a date picker's Cancel and OK, a back button's tooltip, a
// dialog's dismiss label. An app can declare Arabic, carry a full Arabic string table and still
// show English there, because the delegate that supplies them resolves to the framework's default.
// A test that only reads the app's own tables cannot see it.
//
// Two things are asserted, and the second is the one that catches a delegate that is present but
// still English: the resolved locale equals the app's, and at least one framework string actually
// differs between two declared languages.

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';

Future<void> _pumpWith(WidgetTester t, String code) async {
  // Tear the previous tree down first: pumping the same widget type again reuses its element and
  // the provider container with it, so the second locale would keep the first one's state.
  await t.pumpWidget(const SizedBox());
  t.binding.platformDispatcher.localeTestValue = Locale(code);
  addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
  final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
  await t.pumpWidget(
    ProviderScope(
      // A key per language: pumpWidget reuses State when the widget type matches, so without this the
      // second language would be read through the first one's state and the case would pass without
      // ever running in its own locale. Keep it when you add a third locale.
      key: ValueKey(code),
      overrides: [
        catalogProvider.overrideWith((ref) async => rooms),
        prefsProvider.overrideWithValue(SharedPreferencesAsync()),
      ],
      child: const CleaningApp(),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('the framework speaks the app language too', (t) async {
    await _pumpWith(t, 'en');
    final declared = t
        .widget<MaterialApp>(find.byType(MaterialApp))
        .supportedLocales
        .map((l) => l.languageCode)
        .toList();
    expect(
      declared,
      isNotEmpty,
      reason: 'the app declares no supported locale, so there is nothing to hold it to',
    );

    final okLabels = <String, String>{};
    for (final code in declared) {
      await _pumpWith(t, code);
      final context = t.element(find.byType(Navigator).first);
      final resolved = Localizations.localeOf(context).languageCode;
      expect(
        resolved,
        code,
        reason:
            'inside a $code app the framework resolved its own strings to $resolved: '
            'a delegate is missing or is falling back',
      );
      okLabels[code] = MaterialLocalizations.of(context).okButtonLabel;
    }

    if (declared.length > 1) {
      expect(
        okLabels.values.toSet().length,
        greaterThan(1),
        reason:
            'every declared language returned the same framework label, so the delegate is '
            'present and resolving to one language: $okLabels',
      );
    }
  });
}

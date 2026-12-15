// A pushed page and a dialog both take their direction from above the Navigator, not from the
// screen that opens them. Set at the app root, every route and every dialog inherits it. Set on a
// screen, everything that screen opens falls back to the MaterialApp default, which is left to
// right: an Arabic page and six Arabic dialogs shipped laid out LTR that way in a sibling app whose
// home screen was correctly RTL.
//
// The guard reads the app's own supportedLocales and holds it to them, so a product decision about
// which languages ship cannot leave this test asserting a language the app no longer has. It
// asserts nothing per page on purpose: when the root sets the direction, a per-page direction test
// cannot fail, and a test that cannot fail is not a guard.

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

/// Right-to-left languages, as a set rather than a single case: the expected direction is derived
/// from the locale, so it never has to be edited when the app's language list changes.
const _rtl = {'ar', 'fa', 'he', 'ur'};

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

  testWidgets(
    'the root resolves every locale it declares to that locale\'s direction',
    (t) async {
      await _pumpWith(t, 'en');
      final declared = t
          .widget<MaterialApp>(find.byType(MaterialApp))
          .supportedLocales
          .map((l) => l.languageCode)
          .toSet();
      expect(
        declared,
        isNotEmpty,
        reason: 'the app declares no supported locale, so there is nothing to hold it to',
      );

      for (final code in declared) {
        await _pumpWith(t, code);
        final direction = Directionality.of(
          t.element(find.byType(Navigator).first),
        );
        expect(
          direction,
          _rtl.contains(code) ? TextDirection.rtl : TextDirection.ltr,
          reason:
              'locale $code must reach the Navigator: a pushed route and a dialog both read '
              'their direction from there, not from the screen that opens them',
        );
      }
    },
  );
}

// A pushed page and a dialog both take their direction from above the Navigator, not from the
// screen that opens them. Set at the app root, every route and every dialog inherits it. Set on a
// screen, everything that screen opens falls back to the MaterialApp default, which is left to
// right: an Arabic page and six Arabic dialogs shipped laid out LTR that way in a sibling app whose
// home screen was correctly RTL.
//
// This guard holds the direction where it belongs, at the root, so a later refactor cannot move it
// back down to a screen. It asserts nothing about individual pages on purpose: when the root sets
// the direction, a per-page direction test cannot fail, and a test that cannot fail is not a guard.

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';

/// The direction a route opened from here would inherit: the Navigator's own context.
Future<TextDirection> _rootDirection(WidgetTester t, Locale locale) async {
  t.binding.platformDispatcher.localeTestValue = locale;
  addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
  final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        catalogProvider.overrideWith((ref) async => rooms),
        prefsProvider.overrideWithValue(SharedPreferencesAsync()),
      ],
      child: const CleaningApp(),
    ),
  );
  await t.pumpAndSettle();
  return Directionality.of(t.element(find.byType(Navigator).first));
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('the app root sets the direction above the navigator', (t) async {
    expect(
      await _rootDirection(t, const Locale('ar')),
      TextDirection.rtl,
      reason: 'Arabic must reach the Navigator, not only the home screen',
    );
  });

  testWidgets('the same root gives English its own direction', (t) async {
    expect(
      await _rootDirection(t, const Locale('en')),
      TextDirection.ltr,
      reason: 'a root that always answers RTL would pass the Arabic case by accident',
    );
  });
}

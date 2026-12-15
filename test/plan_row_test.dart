import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'render_harness.dart';

const _boundary = ValueKey('capture');

/// Opens the Arabic rotation plan for the 10-minute budget, with [last] as the
/// stored history, and returns the plan rows' subtitles.
Future<List<String>> _openPlan(
  WidgetTester t, {
  required Map<String, int> last,
}) async {
  t.binding.platformDispatcher.localeTestValue = const Locale('ar');
  addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
  // Seeded through the store's own key, so the screen reads the same history it
  // would read from a real session rather than a fixture of its own.
  await SharedPreferencesAsync().setString(
    'rotation.v1',
    jsonEncode({
      'last': last,
      'disabled': <String>[],
      'packs': <String, List<String>>{},
      'deferred': <String, int>{},
    }),
  );
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        catalogProvider.overrideWith((ref) async => rooms),
        prefsProvider.overrideWithValue(SharedPreferencesAsync()),
      ],
      child: const RepaintBoundary(key: _boundary, child: CleaningApp()),
    ),
  );
  await t.pumpAndSettle();
  await t.tap(find.text('١٠ دقائق'));
  await t.pumpAndSettle();
  await t.tap(find.text('التنظيف الدوري'));
  await t.pumpAndSettle();
  final tiles = find.byType(CheckboxListTile);
  return [
    for (var i = 0; i < tiles.evaluate().length; i++)
      ((t.widget<CheckboxListTile>(tiles.at(i)).subtitle! as Text).data)!,
  ];
}

/// A task row says what the task costs and when it was last done. The second
/// half is what decides whether it is worth doing now.
void main() {
  setUpAll(loadAppFonts);
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('a plan row carries the minutes and the last done line', (
    t,
  ) async {
    final subtitles = await _openPlan(t, last: const {});
    expect(subtitles, isNotEmpty);
    for (final s in subtitles) {
      expect(s, contains('•'));
      expect(s, contains('لم تُنظّف بعد'));
      // Arabic-Indic digits only: no Latin numeral reaches the row.
      expect(RegExp(r'[0-9]').hasMatch(s), isFalse);
    }
    final image = await t.runAsync(
      () => capture(t, 'cleaning-plan-rows-ar.png', key: _boundary),
    );
    expect(image, isNotNull);
    image!.dispose();
  });

  testWidgets('a plan row names the day it was last done', (t) async {
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    final yesterday = dayNumber(DateTime.now()) - 1;
    final subtitles = await _openPlan(
      t,
      last: {
        for (final r in rooms)
          for (final task in r.tasks) task.id: yesterday,
      },
    );
    expect(subtitles, isNotEmpty);
    // Arabic puts no numeral on the singular day, so a task done yesterday
    // reads "أمس" and nothing falls back to "not cleaned yet".
    for (final s in subtitles) {
      expect(s, endsWith('أمس'));
      expect(s, isNot(contains('لم تُنظّف بعد')));
    }
    final image = await t.runAsync(
      () => capture(t, 'cleaning-plan-rows-done-ar.png', key: _boundary),
    );
    expect(image, isNotNull);
    image!.dispose();
  });
}

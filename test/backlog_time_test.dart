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

/// The plan screen answers one question: keep going or stop here. A count of
/// tasks does not answer it; what the rest of the room costs does.
void main() {
  setUpAll(loadAppFonts);
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('the plan says what the rest of the room costs', (t) async {
    t.binding.platformDispatcher.localeTestValue = const Locale('ar');
    addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    await SharedPreferencesAsync().setString(
      'rotation.v1',
      jsonEncode({
        'last': <String, int>{},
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

    // The room on screen, so the expected number comes from its own tasks
    // rather than from a figure typed into the test.
    final labels = {
      for (final r in rooms)
        if (r.routine) r.label(true): r,
    };
    final shown = labels.keys.firstWhere(
      (label) => find.text(label).evaluate().isNotEmpty,
      orElse: () => fail('no room title on the plan screen'),
    );
    final room = labels[shown]!;
    final expected = room.tasks.fold(0, (sum, task) => sum + task.minutes);
    String? line;
    for (final w in t.widgetList<Text>(find.byType(Text))) {
      final d = w.data;
      if (d != null && d.contains('المستحقة')) line = d;
    }
    expect(line, isNotNull);
    // Count and cost, both present, and the cost carries its unit.
    expect(line, contains('·'));
    expect(line, contains('تحتاج نحو'));
    // The number is the room's own total, in Arabic-Indic digits, with the unit
    // that agrees with it.
    final arabic = '$expected'
        .split('')
        .map((d) => '٠١٢٣٤٥٦٧٨٩'[int.parse(d)])
        .join();
    expect(line!, contains(arabic), reason: 'expected $expected minutes');
    expect(line, contains(expected == 2 ? 'دقيقتان' : 'دقيقة'));
    expect(RegExp('[0-9]').hasMatch(line), isFalse, reason: line);
    final image = await t.runAsync(
      () => capture(t, 'cleaning-plan-cost-ar.png', key: _boundary),
    );
    image!.dispose();
  });
}

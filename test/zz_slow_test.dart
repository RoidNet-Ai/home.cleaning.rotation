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

class SlowPrefs extends SharedPreferencesAsync {
  @override
  Future<void> setString(String key, String value) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return super.setString(key, value);
  }
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  testWidgets('done screen still arrives when the write is slow', (t) async {
    t.binding.platformDispatcher.localeTestValue = const Locale('ar');
    addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith((ref) async => rooms),
          prefsProvider.overrideWithValue(SlowPrefs()),
        ],
        child: const CleaningApp(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('١٠ دقائق'));
    await t.pumpAndSettle();
    await t.tap(find.text('التنظيف الدوري'));
    await t.pumpAndSettle();
    await t.tap(find.byType(CheckboxListTile).first);
    await t.pumpAndSettle();
    await t.tap(find.text('إنهاء تنظيف اليوم'));
    await t.pumpAndSettle();
    // ignore: avoid_print
    print(
      'AFTER SETTLE: done title found = ${find.text('انتهيت لليوم').evaluate().length}',
    );
    await t.pump(const Duration(milliseconds: 600));
    await t.pumpAndSettle();
    // ignore: avoid_print
    print(
      'AFTER WAIT: done title found = ${find.text('انتهيت لليوم').evaluate().length}',
    );
  });
}

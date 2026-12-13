import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:home_cleaning_rotation/l10n/app_localizations.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'render_harness.dart';

const _boundary = ValueKey('capture');

/// The done screen's summary tiles put a big numeral above a label. That label
/// is a heading, not a count phrase: the number never agrees with it, so it is
/// the same word at one, two and eleven, and no plural branch is involved.
void main() {
  setUpAll(loadAppFonts);
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('the tile label is the category word, whatever the number', (
    t,
  ) async {
    late BuildContext context;
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final l = context.l;
    for (final n in [0, 1, 2, 3, 11, 40]) {
      expect(l.unitTasks, 'المهام', reason: 'at $n');
      expect(l.unitMinutes, 'الدقائق', reason: 'at $n');
      expect(l.unitRooms, 'الغرف', reason: 'at $n');
    }
    // The category word carries the article, so it reads as a heading.
    expect(l.unitTasks.startsWith('ال'), isTrue);
  });

  testWidgets('the sentence rule is untouched by the tile rule', (t) async {
    late BuildContext context;
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    // Inside a sentence the count lives in its branch and the dual has no
    // numeral, which is a different job from the tile's heading.
    expect(tasksLabel(context, 2), 'مهمتان');
    expect(tasksLabel(context, 3), '٣ مهام');
    expect(minutesLabel(context, 2), 'دقيقتان');
  });

  testWidgets('two done reads ٢ over المهام on the device-sized screen', (
    t,
  ) async {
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
    final tiles = find.byType(CheckboxListTile);
    for (var i = 0; i < 2; i++) {
      await t.tap(tiles.at(i));
      await t.pumpAndSettle();
    }
    await t.tap(find.text('إنهاء تنظيف اليوم'));
    await t.pumpAndSettle();
    // The tile: the numeral alone on its line, the heading under it, no count
    // phrase anywhere in the pair.
    // The numeral is wrapped in isolate marks so it keeps left-to-right digit
    // order inside the Arabic line, so match on the digit itself.
    expect(find.textContaining('٢'), findsWidgets);
    expect(find.text('المهام'), findsOneWidget);
    expect(find.text('الدقائق'), findsOneWidget);
    expect(find.text('الغرف'), findsOneWidget);
    final image = await t.runAsync(
      () => capture(t, 'cleaning-done-tiles-ar.png', key: _boundary),
    );
    image!.dispose();
  });
}

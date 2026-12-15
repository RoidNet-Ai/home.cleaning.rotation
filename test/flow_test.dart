import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:home_cleaning_rotation/upgrade/pro_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'render_harness.dart';

const boundary = ValueKey('capture');
const writePreviews = bool.fromEnvironment('VISUAL_QA');
Future<void> shot(WidgetTester t, String name) async {
  if (!writePreviews) return;
  final render = t.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
  final image = await render.toImage(pixelRatio: 1.55);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File('/downloads/$name').writeAsBytesSync(png!.buffer.asUint8List());
  image.dispose();
}

void main() {
  setUpAll(loadAppFonts);
  // These walks cover the whole app, which is what a buyer sees; the free
  // rotation is two rooms and has its own gate test.
  setUpAll(() => ProStore.instance.debugSetPro(true));
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets(
    'English 10 minute routine persists what was checked and rotates',
    (t) async {
      await t.view.resetAndSetSize();
      t.binding.platformDispatcher.localeTestValue = const Locale('en');
      addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
      final rooms = readRooms(
        File('assets/checklists.json').readAsStringSync(),
      );
      final prefs = SharedPreferencesAsync();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            catalogProvider.overrideWith((ref) async => rooms),
            prefsProvider.overrideWithValue(prefs),
          ],
          child: const CleaningApp(),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('How much time do you have?'), findsOneWidget);
      expect(find.text('Explore the full version'), findsNothing);
      await t.tap(find.text('10 min'));
      await t.pumpAndSettle();
      await t.tap(find.text('Routine rotation'));
      await t.pumpAndSettle();
      expect(find.text('Kitchen'), findsOneWidget);
      // The line carries the room's cost as well now, so match its opening.
      expect(find.textContaining('Total room backlog: 13'), findsOneWidget);
      final first = find.byType(CheckboxListTile).first;
      expect(find.byType(CheckboxListTile), findsNWidgets(3));
      await t.tap(first);
      await t.pumpAndSettle();
      expect(find.text('This session: 1 of 3 done'), findsOneWidget);
      await t.tap(find.text('Finish for today'));
      await t.pumpAndSettle();
      expect(find.text('Done for today'), findsOneWidget);
      expect(find.text('Explore the full version'), findsNothing);
      var read = await prefs.getString(RotationStore.storageKey);
      expect(RotationData.decode(read).last.keys, ['kitchen.1']);
      await t.tap(find.text('Back to start'));
      await t.pumpAndSettle();
      await t.tap(find.text('10 min'));
      await t.pumpAndSettle();
      await t.tap(find.text('Routine rotation'));
      await t.pumpAndSettle();
      expect(find.text('Bathroom'), findsOneWidget);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(find.text('Total room backlog: 12'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Arabic compact screens and pack navigation; capture actual frames',
    (t) async {
      await t.view.resetAndSetSize();
      t.binding.platformDispatcher.localeTestValue = const Locale('ar');
      addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
      final rooms = readRooms(
        File('assets/checklists.json').readAsStringSync(),
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [catalogProvider.overrideWith((ref) async => rooms)],
          child: const RepaintBoundary(key: boundary, child: CleaningApp()),
        ),
      );
      await t.pumpAndSettle();
      expect(
        Directionality.of(t.element(find.text('كم عندك من وقت للتنظيف؟'))),
        TextDirection.rtl,
      );
      expect(
        Theme.of(t.element(find.byType(Scaffold).first))
            .textTheme
            .headlineMedium
            ?.fontFamily,
        'Almarai',
      );
      expect(find.text('قوائم للمناسبات'), findsNothing);
      expect(find.text('غرف بيتك'), findsNothing);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNWidgets(2));
      expect(find.byKey(const ValueKey('home-room-kitchen')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-room-bath')), findsOneWidget);
      final kitchen = t.getRect(
        find.byKey(const ValueKey('home-room-kitchen')),
      );
      final bath = t.getRect(find.byKey(const ValueKey('home-room-bath')));
      expect(kitchen.width, bath.width);
      expect(kitchen.height, bath.height);
      expect(kitchen.bottom, lessThanOrEqualTo(bath.top));
      expect(find.text('الحمّام'), findsOneWidget);
      await t.runAsync(() => shot(t, 'cleaning-home-ar.png'));
      // A list that scrolls has to be walked to its end: a row below the fold is
      // never built, so an assertion at the top says nothing about it.
      final lastRoom = find.text('الشرفة أو الفناء');
      await t.scrollUntilVisible(
        lastRoom,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(
        lastRoom,
        findsOneWidget,
        reason: 'the last room must be reachable',
      );
      await t.scrollUntilVisible(
        find.text('١٠ دقائق'),
        -240,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();

      await t.tap(find.text('١٠ دقائق'));
      await t.pumpAndSettle();
      expect(find.text('لأي غرض تنظّف اليوم؟'), findsOneWidget);
      expect(find.byType(ChoiceCard), findsNWidgets(3));
      await t.runAsync(() => shot(t, 'cleaning-choose-ar.png'));
      await t.tap(find.text('التنظيف الدوري'));
      await t.pumpAndSettle();
      expect(find.text('المطبخ'), findsOneWidget);
      expect(
        find.textContaining('إجمالي مهام الغرفة المستحقة'),
        findsOneWidget,
      );
      expect(find.byType(CheckboxListTile), findsNWidgets(3));
      await t.runAsync(() => shot(t, 'cleaning-plan-ar.png'));
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('قوائم للمناسبات'));
      await t.tap(find.text('قوائم للمناسبات'));
      await t.pumpAndSettle();
      await t.tap(find.text('قبل وصول الضيوف · المدخل والجلوس'));
      await t.pumpAndSettle();
      await t.tap(find.text('تابع هذه القائمة'));
      await t.pumpAndSettle();
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('the suggested room opens its own session when tapped', (
    t,
  ) async {
    await t.view.resetAndSetSize();
    t.binding.platformDispatcher.localeTestValue = const Locale('ar');
    addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    // A suggestion only exists once the rotation has history, so seed one.
    final prefs = SharedPreferencesAsync();
    await prefs.setString(
      'rotation.v1',
      RotationData(last: {rooms.first.id: 1}).encode(),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith((ref) async => rooms),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: const CleaningApp(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('١٠ دقائق'));
    await t.pumpAndSettle();
    final suggestion = find.text(rooms.first.label(true));
    expect(suggestion, findsOneWidget);
    await t.tap(suggestion);
    await t.pumpAndSettle();
    // The plan screen for that room, not back on the choice screen.
    expect(find.text('خطتك لليوم'), findsOneWidget);
    expect(find.text('لأي غرض تنظّف اليوم؟'), findsNothing);
  });

  testWidgets('the completion screen shows the day that was actually done', (
    t,
  ) async {
    await t.view.resetAndSetSize();
    t.binding.platformDispatcher.localeTestValue = const Locale('ar');
    addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    await t.pumpWidget(
      ProviderScope(
        overrides: [catalogProvider.overrideWith((ref) async => rooms)],
        child: const RepaintBoundary(key: boundary, child: CleaningApp()),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('١٠ دقائق'));
    await t.pumpAndSettle();
    await t.tap(find.text('التنظيف الدوري'));
    await t.pumpAndSettle();
    await t.tap(find.byType(CheckboxListTile).first);
    await t.pumpAndSettle();
    await t.tap(find.byType(CheckboxListTile).at(1));
    await t.pumpAndSettle();
    await t.tap(find.text('إنهاء تنظيف اليوم'));
    await t.pumpAndSettle();
    expect(find.text('انتهيت لليوم'), findsOneWidget);
    expect(find.byType(TodaySummary), findsOneWidget);
    final summary = t.widget<TodaySummary>(find.byType(TodaySummary));
    expect(summary.tasks, 2);
    expect(summary.rooms, 1);
    expect(summary.minutes, greaterThan(0));
    expect(find.textContaining('٢'), findsWidgets);
    await t.runAsync(() => shot(t, 'cleaning-done-ar.png'));
    expect(t.takeException(), isNull);
  });
}

extension on TestFlutterView {
  Future<void> resetAndSetSize() async {
    physicalSize = const Size(390, 844);
    devicePixelRatio = 1;
    addTearDown(resetPhysicalSize);
    addTearDown(resetDevicePixelRatio);
  }
}

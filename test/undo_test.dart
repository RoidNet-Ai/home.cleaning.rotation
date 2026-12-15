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

/// Undoing a session has to be exact: a task that was already done before the
/// session keeps its earlier day, and a task the session was the first to mark
/// goes back to having no day at all. Both are read back out of the store, not
/// out of the screen.
void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  Future<ProviderContainer> container(List<Room> rooms) async {
    final c = ProviderContainer(
      overrides: [
        catalogProvider.overrideWith((ref) async => rooms),
        prefsProvider.overrideWithValue(SharedPreferencesAsync()),
      ],
    );
    addTearDown(c.dispose);
    await c.read(rotationProvider.future);
    return c;
  }

  test('undo restores the day each task held before the session', () async {
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    final kitchen = rooms.firstWhere((r) => r.id == 'kitchen');
    final today = dayNumber(DateTime.now());
    // One of the room's tasks was already done three days ago, so the session
    // must not wipe that: undoing it has to put the old day back, not remove
    // the entry.
    final earlier = today - 3;
    await SharedPreferencesAsync().setString(
      'rotation.v1',
      jsonEncode({
        'last': {kitchen.tasks.first.id: earlier},
        'disabled': <String>[],
        'packs': <String, List<String>>{},
        'deferred': <String, int>{},
      }),
    );
    final c = await container(rooms);
    final store = c.read(rotationProvider.notifier);
    final plan = Plan(kitchen, kitchen.tasks.take(2).toList());

    await store.finish(plan, {for (final t in plan.tasks) t.id});
    var data = c.read(rotationProvider).requireValue;
    expect(data.last[kitchen.tasks.first.id], today);
    expect(data.last[kitchen.tasks[1].id], today);
    expect(data.undo, isNotNull);

    await store.undoLastFinish();
    data = c.read(rotationProvider).requireValue;
    expect(
      data.last[kitchen.tasks.first.id],
      earlier,
      reason: 'the earlier day returns',
    );
    expect(
      data.last.containsKey(kitchen.tasks[1].id),
      isFalse,
      reason: 'no day at all',
    );
    expect(
      data.undo,
      isNull,
      reason: 'a second tap cannot undo something else',
    );

    // Re-ticking after the undo writes the day again, so the undo left the
    // store in a state a normal session can build on.
    await store.finish(plan, {for (final t in plan.tasks) t.id});
    data = c.read(rotationProvider).requireValue;
    expect(data.last[kitchen.tasks.first.id], today);
    expect(data.last[kitchen.tasks[1].id], today);
  });

  test('undo takes a pack session back to the set it started from', () async {
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    final pack = rooms.firstWhere((r) => !r.routine);
    await SharedPreferencesAsync().setString(
      'rotation.v1',
      jsonEncode({
        'last': <String, int>{},
        'disabled': <String>[],
        'packs': {
          pack.id: [pack.tasks.first.id],
        },
        'deferred': <String, int>{},
      }),
    );
    final c = await container(rooms);
    final store = c.read(rotationProvider.notifier);
    final plan = Plan(pack, pack.tasks.take(3).toList());
    final before = {...?c.read(rotationProvider).requireValue.packs[pack.id]};

    await store.finish(plan, {for (final t in plan.tasks) t.id});
    expect(c.read(rotationProvider).requireValue.packs[pack.id]!.length, 3);

    await store.undoLastFinish();
    expect(c.read(rotationProvider).requireValue.packs[pack.id], before);
  });

  testWidgets('the done screen offers the undo and it brings the room back', (
    t,
  ) async {
    t.binding.platformDispatcher.localeTestValue = const Locale('ar');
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
    await t.tap(find.text('١٠ دقائق'));
    await t.pumpAndSettle();
    await t.tap(find.text('التنظيف الدوري'));
    await t.pumpAndSettle();
    final tiles = find.byType(CheckboxListTile);
    final count = tiles.evaluate().length;
    for (var i = 0; i < count; i++) {
      await t.tap(tiles.at(i));
      await t.pumpAndSettle();
    }
    await t.tap(find.text('إنهاء تنظيف اليوم'));
    await t.pumpAndSettle();
    expect(find.text('أخطأت؟ تراجع عن هذه الجلسة'), findsOneWidget);

    await t.tap(find.text('أخطأت؟ تراجع عن هذه الجلسة'));
    await t.pumpAndSettle();
    final stored = RotationData.decode(
      await SharedPreferencesAsync().getString('rotation.v1'),
    );
    expect(
      stored.last,
      isEmpty,
      reason: 'every task the session wrote is cleared',
    );
    // The room is due again: its rows are back with nothing done.
    await t.tap(find.text('١٠ دقائق'));
    await t.pumpAndSettle();
    await t.tap(find.text('التنظيف الدوري'));
    await t.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNWidgets(count));
  });

  test('undo leaves a deferral and the other rooms alone', () async {
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    final routine = rooms.where((r) => r.routine).take(2).toList();
    final c = await container(rooms);
    final store = c.read(rotationProvider.notifier);
    final today = dayNumber(DateTime.now());

    // A room put off for tomorrow, then a session in a different room, then the
    // session taken back. The deferral is not part of what the finish wrote, so
    // undoing must not touch it.
    await store.deferRoom(routine.first.id);
    final plan = Plan(routine[1], routine[1].tasks.take(2).toList());
    await store.finish(plan, {for (final t in plan.tasks) t.id});
    expect(
      c.read(rotationProvider).requireValue.deferred[routine.first.id],
      today,
    );

    await store.undoLastFinish();
    final data = c.read(rotationProvider).requireValue;
    expect(
      data.deferred[routine.first.id],
      today,
      reason: 'the deferral stands',
    );
    expect(data.last, isEmpty, reason: 'only the session is taken back');
  });
}

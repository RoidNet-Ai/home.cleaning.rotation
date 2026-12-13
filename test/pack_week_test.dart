import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The week line says it counts what was finished in the last seven days
/// "across every room and checklist". A checklist tick carried no day, so the
/// line could never count one: the sentence promised more than the data could
/// support. A tick is now dated, and these are the four things that has to keep
/// being true for the line to stay honest.
void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
  final checklist = rooms.firstWhere((r) => !r.routine);
  final routine = rooms.firstWhere((r) => r.routine);
  final today = dayNumber(DateTime.now());

  Future<ProviderContainer> container() async {
    final c = ProviderContainer(
      overrides: [
        catalogProvider.overrideWith((ref) async => rooms),
        prefsProvider.overrideWithValue(SharedPreferencesAsync()),
        clockProvider.overrideWithValue(DateTime.now),
      ],
    );
    addTearDown(c.dispose);
    await c.read(rotationProvider.future);
    return c;
  }

  Future<void> seed(Map<String, Object?> json) => SharedPreferencesAsync()
      .setString(
        RotationStore.storageKey,
        jsonEncode({
          'last': <String, int>{},
          'disabled': <String>[],
          'packs': <String, List<String>>{},
          'deferred': <String, int>{},
          ...json,
        }),
      );

  test('a checklist tick is dated, and the week line counts it', () async {
    final c = await container();
    final plan = Plan(checklist, checklist.tasks.take(2).toList());
    await c
        .read(rotationProvider.notifier)
        .finish(plan, {for (final task in plan.tasks) task.id});
    final data = c.read(rotationProvider).requireValue;
    expect(data.packLast[checklist.tasks.first.id], today);
    expect(data.packLast[checklist.tasks[1].id], today);
    // Two ticks today, in a checklist, are two tasks the line has to count.
    expect(doneThisWeek(data, rooms, today), 2);
  });

  test('a checklist tick from outside the week is not counted', () async {
    final id = checklist.tasks.first.id;
    await seed({
      'packs': {
        checklist.id: [id],
      },
      'packLast': {id: today - weekWindowDays},
    });
    final c = await container();
    final data = c.read(rotationProvider).requireValue;
    expect(data.packs[checklist.id], contains(id));
    expect(doneThisWeek(data, rooms, today), 0);
  });

  test('undo takes the tick and its day back together', () async {
    final c = await container();
    final plan = Plan(checklist, [checklist.tasks.first]);
    await c.read(rotationProvider.notifier).finish(plan, {plan.tasks.first.id});
    await c.read(rotationProvider.notifier).undoLastFinish();
    final data = c.read(rotationProvider).requireValue;
    expect(data.packs[checklist.id] ?? const <String>{}, isEmpty);
    expect(data.packLast, isEmpty);
    expect(doneThisWeek(data, rooms, today), 0);
  });

  test('undo gives back the earlier day a re-ticked task held', () async {
    final id = checklist.tasks.first.id;
    final earlier = today - 2;
    await seed({
      'packs': {
        checklist.id: [id],
      },
      'packLast': {id: earlier},
    });
    final c = await container();
    await c
        .read(rotationProvider.notifier)
        .finish(Plan(checklist, [checklist.tasks.first]), {id});
    expect(c.read(rotationProvider).requireValue.packLast[id], today);
    await c.read(rotationProvider.notifier).undoLastFinish();
    // The tick was there before the session, so undoing restores its day
    // rather than deleting it: the same rule the routine rooms follow.
    expect(c.read(rotationProvider).requireValue.packLast[id], earlier);
  });

  test('resetting a checklist clears its days with its ticks', () async {
    final c = await container();
    final plan = Plan(checklist, [checklist.tasks.first]);
    await c.read(rotationProvider.notifier).finish(plan, {plan.tasks.first.id});
    await c.read(rotationProvider.notifier).reset(checklist);
    final data = c.read(rotationProvider).requireValue;
    expect(data.packs[checklist.id] ?? const <String>{}, isEmpty);
    expect(data.packLast, isEmpty);
    expect(doneThisWeek(data, rooms, today), 0);
  });

  test('every other action that saves keeps the checklist days', () async {
    // A field carried by hand through seven saves is a field one of them will
    // drop; this walks the others and reads the day back out of the store.
    final c = await container();
    final plan = Plan(checklist, [checklist.tasks.first]);
    await c.read(rotationProvider.notifier).finish(plan, {plan.tasks.first.id});
    final store = c.read(rotationProvider.notifier);
    await store.setRoom(routine.id, false);
    await store.setRoom(routine.id, true);
    await store.deferRoom(routine.id);
    await store.undeferRoom(routine.id);
    expect(c.read(rotationProvider).requireValue.packLast, {
      checklist.tasks.first.id: today,
    });
    final reloaded = await container();
    expect(reloaded.read(rotationProvider).requireValue.packLast, {
      checklist.tasks.first.id: today,
    });
  });
}

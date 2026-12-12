import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/rotation.dart';

void main() {
  final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
  final now = DateTime(2026, 12, 12);
  final today = dayNumber(now);
  const empty = RotationData();

  test(
    'catalog has 142 paired, nonempty originals in 10 rooms and six packs',
    () {
      expect(rooms.where((r) => r.routine), hasLength(10));
      expect(rooms.where((r) => !r.routine), hasLength(6));
      final tasks = rooms.expand((r) => r.tasks).toList();
      expect(tasks, hasLength(142));
      expect(tasks.map((t) => t.id).toSet(), hasLength(142));
      expect(tasks.map((t) => t.en).toSet(), hasLength(142));
      expect(tasks.map((t) => t.ar).toSet(), hasLength(142));
      expect(
        tasks.every(
          (t) =>
              t.en.trim().isNotEmpty &&
              t.ar.trim().isNotEmpty &&
              t.minutes > 0 &&
              t.repeatDays > 0,
        ),
        isTrue,
      );
    },
  );

  test('every room has its own task count, not one repeated number', () {
    final routine = rooms.where((r) => r.routine).toList();
    final lengths = routine.map((r) => r.tasks.length).toList();
    expect(lengths.toSet().length, greaterThan(3));
    expect(lengths.every((n) => n >= 6), isTrue);
    expect(
      routine.firstWhere((r) => r.id == 'kitchen').tasks.length,
      lengths.reduce((a, b) => a > b ? a : b),
    );
  });

  test('a longer time cap selects more of the same room, never the backlog', () {
    final kitchen = rooms.firstWhere((r) => r.id == 'kitchen');
    int count(int budget) => recommend(
      rooms: rooms,
      data: empty,
      now: now,
      budget: budget,
    ).singleWhere((p) => p.room.id == 'kitchen').tasks.length;
    final ten = count(10), twenty = count(20), forty = count(40);
    expect(ten, lessThan(twenty));
    expect(twenty, lessThan(forty));
    expect(forty, lessThan(kitchen.tasks.length));
  });

  test('recommendations fit each time cap and never span multiple rooms', () {
    for (final budget in [10, 20, 40]) {
      final plans = recommend(
        rooms: rooms,
        data: empty,
        now: now,
        budget: budget,
      );
      expect(plans, hasLength(10));
      for (final p in plans) {
        expect(p.tasks, isNotEmpty);
        expect(p.tasks.every(p.room.tasks.contains), isTrue);
        expect(p.minutes, lessThanOrEqualTo(budget));
      }
    }
  });

  test(
    'a completed item rotates out, uncompleted stays due, disabled room never appears',
    () {
      final start = recommend(
        rooms: rooms,
        data: empty,
        now: now,
        budget: 10,
      ).first;
      final updated = RotationData(
        last: {start.tasks.first.id: today},
        disabled: {'bath'},
      );
      final plans = recommend(
        rooms: rooms,
        data: updated,
        now: now,
        budget: 10,
      );
      expect(plans.first.room.id, isNot(start.room.id));
      expect(plans.map((p) => p.room.id), isNot(contains('bath')));
      final kitchen = plans.singleWhere((p) => p.room.id == start.room.id);
      expect(kitchen.tasks, isNot(contains(start.tasks.first)));
      expect(kitchen.tasks, contains(start.tasks[1]));
    },
  );

  test(
    'completion cadence and caught-up state are correct across local dates',
    () {
      final allRoutine = rooms.where((r) => r.routine);
      final filled = RotationData(
        last: {
          for (final r in allRoutine)
            for (final c in r.tasks) c.id: today,
        },
      );
      expect(
        recommend(rooms: rooms, data: filled, now: now, budget: 40),
        isEmpty,
      );
      final tomorrow = recommend(
        rooms: rooms,
        data: filled,
        now: now.add(const Duration(days: 1)),
        budget: 40,
      );
      expect(tomorrow, isNotEmpty);
      expect(
        tomorrow.expand((e) => e.tasks).every((t) => t.repeatDays == 1),
        isTrue,
      );
    },
  );

  test(
    'pack progress survives persistence without altering routine recommendation',
    () {
      final pack = rooms.firstWhere((r) => !r.routine);
      final updated = RotationData(
        packs: {
          pack.id: {pack.tasks.first.id},
        },
      );
      final saved = RotationData.decode(updated.encode());
      final p = recommend(
        rooms: rooms,
        data: saved,
        now: now,
        budget: 10,
        packId: pack.id,
      ).single;
      expect(p.tasks, isNot(contains(pack.tasks.first)));
      expect(p.tasks, contains(pack.tasks[1]));
      expect(
        recommend(
          rooms: rooms,
          data: saved,
          now: now,
          budget: 10,
        ).first.room.routine,
        isTrue,
      );
    },
  );
}

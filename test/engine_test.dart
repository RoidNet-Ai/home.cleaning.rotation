import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/ads/ads_init.dart';
import 'package:home_cleaning_rotation/rotation.dart';

Room room(String id, List<Chore> tasks, {bool routine = true}) =>
    Room(id, id, id, 'kitchen', routine, tasks);

void main() {
  final kitchen = room('kitchen', const [
    Chore('kitchen.1', 'Wipe counters', 'امسح', 3, 1),
    Chore('kitchen.2', 'Scrub stove', 'افرك', 6, 3),
  ]);
  final bath = room('bath', const [
    Chore('bath.1', 'Clean sink', 'نظف', 3, 1),
  ]);

  test('dirtiness is elapsed over interval, never-done is mostly dirty', () {
    const data = RotationData(last: {'kitchen.1': 100});
    expect(dirtiness(data, kitchen.tasks[0], 100), 0);
    expect(dirtiness(data, kitchen.tasks[0], 101), 1);
    expect(dirtiness(data, kitchen.tasks[1], 101), 0.85);
    expect(roomCleanliness(data, kitchen, 100), closeTo(0.575, 0.001));
  });

  test('pickNextTask chooses dirtiest fitting the budget, skips skipped', () {
    const data = RotationData(
      last: {'kitchen.1': 98, 'kitchen.2': 90, 'bath.1': 99},
    );
    final pick = pickNextTask(
      rooms: [kitchen, bath],
      data: data,
      today: 100,
      budgetMinutes: 5,
    );
    // kitchen.2 is dirtiest but 6 minutes does not fit a 5-minute day.
    expect(pick?.task.id, 'kitchen.1');
    const skipped = RotationData(
      last: {'kitchen.1': 98, 'bath.1': 99},
      skipped: {'kitchen.1': 100},
    );
    expect(
      pickNextTask(
        rooms: [kitchen, bath],
        data: skipped,
        today: 100,
        budgetMinutes: 15,
      )?.task.id,
      'bath.1',
    );
  });

  test('1.0 rotation.v1 payload migrates with nothing lost', () {
    final old = jsonEncode({
      'last': {'kitchen.1': 42},
      'disabled': ['balcony'],
      'packs': {
        'guest_entry': ['guest_entry.1'],
      },
      'packLast': {'guest_entry.1': 41},
      'deferred': {},
    });
    final data = RotationData.decode(old);
    expect(data.last['kitchen.1'], 42);
    expect(data.disabled, contains('balcony'));
    expect(data.packs['guest_entry'], contains('guest_entry.1'));
    expect(data.onboarded, isTrue); // history = no onboarding again
    expect(data.dailyMinutes, 15);
    final roundTrip = RotationData.decode(data.encode());
    expect(roundTrip.last, data.last);
    expect(roundTrip.packs['guest_entry'], data.packs['guest_entry']);
  });

  test('forgiving streak freezes one missed day per week', () {
    const data = RotationData(streak: 5, lastActiveDay: 100);
    expect(nextStreak(data, 101).$1, 6);
    expect(nextStreak(data, 102).$1, 6); // frozen bridge
    final frozen = RotationData(
      streak: 6,
      lastActiveDay: 102,
      freezeWeek: 102 ~/ 7,
    );
    expect(nextStreak(frozen, 104).$1, 1); // second gap same week resets
  });

  test('weekly race and turn rotation are local and correct', () {
    const data = RotationData(
      members: ['Sara', 'Omar'],
      log: [
        Completion(100, 'Sara', 10, 'kitchen.1'),
        Completion(99, 'Omar', 7, 'bath.1'),
        Completion(90, 'Sara', 50, 'kitchen.2'),
      ],
    );
    expect(weeklyPoints(data, 100), {'Sara': 10, 'Omar': 7});
    expect(turnToday(data, 100), 'Sara');
    expect(turnToday(data, 101), 'Omar');
    expect(totalPoints(data), 67);
  });

  test('guest plan is entry, bath, kitchen in order, skipping done', () {
    final rooms = [
      room('guest_kitchen', const [Chore('guest_kitchen.1', 'a', 'a', 3, 1)],
          routine: false),
      room('guest_entry', const [
        Chore('guest_entry.1', 'a', 'a', 3, 1),
        Chore('guest_entry.2', 'b', 'b', 3, 1),
      ], routine: false),
      room('guest_bath', const [Chore('guest_bath.1', 'a', 'a', 3, 1)],
          routine: false),
    ];
    const data = RotationData(packs: {
      'guest_entry': {'guest_entry.1'},
    });
    expect(
      guestPlan(rooms, data).map((p) => p.task.id).toList(),
      ['guest_entry.2', 'guest_bath.1', 'guest_kitchen.1'],
    );
  });

  test('ads whenReady always completes, even when consent is denied', () async {
    final state = await AdsInit.start(
      configured: true,
      askConsent: () async => false,
      initialize: () async {},
    );
    expect(state, AdsState.consentDenied);
    expect(await AdsInit.whenReady(timeout: const Duration(seconds: 1)),
        isFalse);
  });

  test('ads whenReady completes true on ready', () async {
    final state = await AdsInit.start(
      configured: true,
      askConsent: () async => true,
      initialize: () async {},
    );
    expect(state, AdsState.ready);
    expect(await AdsInit.whenReady(), isTrue);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/rotation.dart';

/// "Not today" is the one thing a household app must allow without lying about
/// history. A deferral takes the room out of today's rotation and puts it back
/// tomorrow with every due task it had; it is not a completion.
void main() {
  final room = Room('bath', 'Bathroom', 'الحمّام', 'bath', true, const [
    Chore('b1', 'Sink', 'المغسلة', 5, 3),
    Chore('b2', 'Floor', 'الأرضية', 10, 7),
  ]);

  test('a deferred room is out of today and back tomorrow', () {
    final now = DateTime(2026, 12, 13, 8);
    final today = dayNumber(now);
    final data = RotationData(deferred: {'bath': today});
    expect(
      recommend(rooms: [room], data: data, now: now, budget: 40),
      isEmpty,
      reason: 'a room put off is not offered again today',
    );
    final tomorrow = now.add(const Duration(days: 1));
    final next = recommend(
      rooms: [room],
      data: data,
      now: tomorrow,
      budget: 40,
    );
    expect(next, hasLength(1));
    // Every task is still due: nothing was marked done.
    expect(next.single.tasks, hasLength(2));
    expect(data.last, isEmpty);
  });

  test('a deferral survives a restart', () {
    final data = RotationData(
      last: const {'b1': 5},
      deferred: const {'bath': 99},
    );
    final back = RotationData.decode(data.encode());
    expect(back.deferred, {'bath': 99});
    expect(back.last, {'b1': 5});
  });

  test('an older store with no deferrals still decodes', () {
    final old = RotationData.decode(
      '{"last":{"b1":5},"disabled":[],"packs":{}}',
    );
    expect(old.deferred, isEmpty);
    expect(old.last, {'b1': 5});
  });

  test('a checklist is unaffected by deferrals', () {
    final pack = Room('move', 'Move out', 'تسليم المسكن', 'box', false, const [
      Chore('m1', 'Keys', 'المفاتيح', 5, 0),
    ]);
    final now = DateTime(2026, 12, 13, 8);
    final plans = recommend(
      rooms: [pack],
      data: RotationData(deferred: {'move': dayNumber(now)}),
      now: now,
      budget: 40,
      packId: 'move',
    );
    expect(plans, hasLength(1), reason: 'a checklist has no rotation to defer');
  });
}

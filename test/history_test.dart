import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/rotation.dart';

/// The home row now answers "which room is next": what is due, and when the
/// room was last touched. Both come from the same per-task last-done data the
/// rotation already stores.
void main() {
  final room = Room('kitchen', 'Kitchen', 'المطبخ', 'kitchen', true, const [
    Chore('k1', 'Counters', 'الأسطح', 5, 3),
    Chore('k2', 'Floor', 'الأرضية', 10, 7),
    Chore('k3', 'Fridge', 'الثلاجة', 15, 14),
  ]);

  test('a room never cleaned is due everywhere and has no last day', () {
    final insight = roomInsight(const RotationData(), room, 100);
    expect(insight.due, 3);
    expect(insight.doneThisWeek, 0);
    expect(insight.lastDay, isNull);
  });

  test('due follows each task interval, and lastDay is the newest', () {
    final data = RotationData(last: {'k1': 99, 'k2': 90});
    final insight = roomInsight(data, room, 100);
    // k1 is one day into a three-day interval: not due. k2 is ten days into a
    // seven-day one: due. k3 was never done: due.
    expect(insight.due, 2);
    expect(insight.doneThisWeek, 1);
    expect(insight.lastDay, 99);
  });

  test('the week counts only what was done inside it', () {
    final data = RotationData(last: {'k1': 100, 'k2': 94, 'k3': 80});
    // 0 and 6 days ago are inside the week; 20 days ago is not.
    expect(doneThisWeek(data, [room], 100), 2);
    expect(roomInsight(data, room, 100).doneThisWeek, 2);
  });

  test('a checklist room is not counted as due', () {
    final pack = Room('move', 'Move out', 'تسليم المسكن', 'box', false, const [
      Chore('m1', 'Keys', 'المفاتيح', 5, 0),
    ]);
    final insight = roomInsight(const RotationData(), pack, 100);
    expect(insight.due, 0, reason: 'a checklist has no interval to be due on');
  });
}

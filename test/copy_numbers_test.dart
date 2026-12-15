import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/rotation.dart';

/// Numbers the copy states must come from the constant that defines them.
/// A sentence that spells the number out itself drifts the moment the constant
/// changes, and the reader then sees the app contradict its own rule.
void main() {
  const arabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

  String arabicOf(int n) =>
      n.toString().split('').map((d) => arabic[int.parse(d)]).join();

  test('the week window is stated once and read from the constant', () {
    final en = jsonDecode(
      File('lib/l10n/app_en.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    final ar = jsonDecode(
      File('lib/l10n/app_ar.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    // The sentence takes the number as a placeholder, so it cannot disagree
    // with the constant.
    expect(en['inLastWeek'], contains('{days}'));
    expect(ar['inLastWeek'], contains('{days}'));
    // And neither language spells the window out in its own digits.
    for (final value in [en['inLastWeek'], ar['inLastWeek']]) {
      expect(value, isNot(contains('$weekWindowDays')), reason: '$value');
      expect(
        value,
        isNot(contains(arabicOf(weekWindowDays))),
        reason: '$value',
      );
    }
    // The constant itself is what the count uses: a task done on the last day
    // inside the window counts, the first day outside it does not.
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    final room = rooms.firstWhere((r) => r.routine);
    final today = 20000;
    final inside = RotationData(
      last: {room.tasks.first.id: today - weekWindowDays + 1},
    );
    final outside = RotationData(
      last: {room.tasks.first.id: today - weekWindowDays},
    );
    expect(doneThisWeek(inside, [room], today), 1);
    expect(doneThisWeek(outside, [room], today), 0);
  });
}

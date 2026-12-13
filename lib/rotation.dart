import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui_shared.dart';

class Chore {
  const Chore(this.id, this.en, this.ar, this.minutes, this.repeatDays);
  factory Chore.fromJson(Map<String, dynamic> m) => Chore(
    m['id'] as String,
    m['en'] as String,
    m['ar'] as String,
    m['minutes'] as int,
    m['repeatDays'] as int,
  );
  final String id, en, ar;
  final int minutes, repeatDays;
  String label(bool arabic) => arabic ? ar : en;
}

class Room {
  const Room(this.id, this.en, this.ar, this.icon, this.routine, this.tasks);
  factory Room.fromJson(Map<String, dynamic> m) => Room(
    m['id'] as String,
    m['en'] as String,
    m['ar'] as String,
    m['icon'] as String,
    m['routine'] as bool,
    List.unmodifiable(
      (m['tasks'] as List).cast<Map<String, dynamic>>().map(Chore.fromJson),
    ),
  );
  final String id, en, ar, icon;
  final bool routine;
  final List<Chore> tasks;
  String label(bool arabic) => arabic ? ar : en;
}

final catalogProvider = FutureProvider<List<Room>>(
  (ref) async =>
      readRooms(await rootBundle.loadString('assets/checklists.json')),
);
List<Room> readRooms(String s) => List.unmodifiable(
  (jsonDecode(s) as List).cast<Map<String, dynamic>>().map(Room.fromJson),
);
final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// What the most recent finish overwrote, so it can be taken back exactly.
/// Only the keys that finish wrote are held, with the value each held before it,
/// so undoing a session never touches a task that was already done today.
class UndoRecord {
  const UndoRecord({
    required this.day,
    this.lastBefore = const {},
    this.packRoomId,
    this.packBefore,
    this.packLastBefore = const {},
  });
  final int day;

  /// Task id to the day number it held before the finish; null when it had no
  /// entry at all, which is the ordinary case for a task done for the first time.
  final Map<String, int?> lastBefore;

  /// For a pack session, the room whose pack changed and the set it held before.
  final String? packRoomId;
  final Set<String>? packBefore;

  /// For a checklist session, the day each ticked task held before it: null
  /// when it had none, which is the ordinary case for a first tick.
  final Map<String, int?> packLastBefore;

  factory UndoRecord.fromJson(Map<String, dynamic> m) => UndoRecord(
    day: m['day'] as int,
    lastBefore: ((m['lastBefore'] as Map?) ?? const {}).map(
      (k, v) => MapEntry(k as String, v as int?),
    ),
    packRoomId: m['packRoomId'] as String?,
    packBefore: (m['packBefore'] as List?)?.cast<String>().toSet(),
    packLastBefore: ((m['packLastBefore'] as Map?) ?? const {}).map(
      (k, v) => MapEntry(k as String, v as int?),
    ),
  );

  Map<String, dynamic> toJson() => {
    'day': day,
    'lastBefore': lastBefore,
    'packRoomId': packRoomId,
    'packBefore': packBefore?.toList(),
    'packLastBefore': packLastBefore,
  };
}

class RotationData {
  const RotationData({
    this.last = const {},
    this.disabled = const {},
    this.packs = const {},
    this.packLast = const {},
    this.deferred = const {},
    this.undo,
  });
  final Map<String, int> last;
  final Set<String> disabled;
  final Map<String, Set<String>> packs;

  /// The day each checklist task was ticked. A checklist task is done once and
  /// never comes back, so its tick has no due date to read; without this the
  /// week line could not count a checklist at all.
  final Map<String, int> packLast;

  /// Rooms the user put off for a day, keyed to the day they put them off on.
  /// A deferral is not a completion: the room comes back tomorrow with its due
  /// tasks untouched, and nothing in the history pretends otherwise.
  final Map<String, int> deferred;

  /// The last session, if it can still be taken back. A new finish replaces it.
  final UndoRecord? undo;

  factory RotationData.decode(String? source) {
    if (source == null) return const RotationData();
    final m = jsonDecode(source) as Map<String, dynamic>;
    return RotationData(
      last: (m['last'] as Map).cast<String, int>(),
      disabled: (m['disabled'] as List).cast<String>().toSet(),
      packs: (m['packs'] as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, (v as List).cast<String>().toSet()),
      ),
      packLast: ((m['packLast'] as Map?) ?? const {}).cast<String, int>(),
      deferred: ((m['deferred'] as Map?) ?? const {}).cast<String, int>(),
      undo: switch (m['undo']) {
        final Map<String, dynamic> u => UndoRecord.fromJson(u),
        _ => null,
      },
    );
  }

  String encode() => jsonEncode({
    'last': last,
    'disabled': disabled.toList(),
    'packs': packs.map((k, v) => MapEntry(k, v.toList())),
    'packLast': packLast,
    'deferred': deferred,
    if (undo != null) 'undo': undo!.toJson(),
  });
}

final rotationProvider = AsyncNotifierProvider<RotationStore, RotationData>(
  RotationStore.new,
);

class RotationStore extends AsyncNotifier<RotationData> {
  static const storageKey = 'rotation.v1';
  @override
  Future<RotationData> build() async =>
      RotationData.decode(await ref.read(prefsProvider).getString(storageKey));

  Future<void> _save(RotationData next) async {
    await ref.read(prefsProvider).setString(storageKey, next.encode());
    if (ref.mounted) state = AsyncData(next);
  }

  Future<void> setRoom(String id, bool enabled) async {
    final old = state.requireValue;
    final disabled = {...old.disabled};
    if (enabled) {
      disabled.remove(id);
    } else {
      disabled.add(id);
    }
    await _save(
      RotationData(
        last: old.last,
        disabled: disabled,
        packs: old.packs,
        packLast: old.packLast,
        deferred: old.deferred,
      ),
    );
  }

  Future<void> finish(Plan plan, Set<String> done) async {
    final old = state.requireValue;
    final valid = plan.tasks.map((t) => t.id).where(done.contains).toList();
    final today = dayNumber(ref.read(clockProvider)());
    if (plan.room.routine) {
      await _save(
        RotationData(
          last: {...old.last, for (final id in valid) id: today},
          disabled: old.disabled,
          packs: old.packs,
          packLast: old.packLast,
          deferred: old.deferred,
          undo: UndoRecord(
            day: today,
            lastBefore: {for (final id in valid) id: old.last[id]},
          ),
        ),
      );
    } else {
      // A tick on a checklist is a completion like any other, so it carries
      // the day it was ticked. The week line says it counts every room and
      // checklist, and a tick with no day is a fact the line cannot read.
      final before = old.packs[plan.room.id] ?? const <String>{};
      await _save(
        RotationData(
          last: old.last,
          disabled: old.disabled,
          packs: {
            ...old.packs,
            plan.room.id: {...before, ...valid},
          },
          packLast: {...old.packLast, for (final id in valid) id: today},
          deferred: old.deferred,
          undo: UndoRecord(
            day: today,
            packRoomId: plan.room.id,
            packBefore: before,
            packLastBefore: {for (final id in valid) id: old.packLast[id]},
          ),
        ),
      );
    }
  }

  /// Puts the last session back the way it was, key by key, and forgets the
  /// record so a second tap cannot undo something else.
  Future<void> undoLastFinish() async {
    final old = state.requireValue;
    final record = old.undo;
    if (record == null) return;
    final last = {...old.last};
    for (final entry in record.lastBefore.entries) {
      if (entry.value == null) {
        last.remove(entry.key);
      } else {
        last[entry.key] = entry.value!;
      }
    }
    final packs = {...old.packs};
    if (record.packRoomId != null) {
      packs[record.packRoomId!] = {...?record.packBefore};
    }
    final packLast = {...old.packLast};
    for (final entry in record.packLastBefore.entries) {
      if (entry.value == null) {
        packLast.remove(entry.key);
      } else {
        packLast[entry.key] = entry.value!;
      }
    }
    await _save(
      RotationData(
        last: last,
        disabled: old.disabled,
        packs: packs,
        packLast: packLast,
        deferred: old.deferred,
      ),
    );
  }

  Future<void> deferRoom(String roomId) async {
    final old = state.requireValue;
    final today = dayNumber(ref.read(clockProvider)());
    await _save(
      RotationData(
        last: old.last,
        disabled: old.disabled,
        packs: old.packs,
        packLast: old.packLast,
        deferred: {...old.deferred, roomId: today},
        undo: old.undo,
      ),
    );
  }

  Future<void> undeferRoom(String roomId) async {
    final old = state.requireValue;
    await _save(
      RotationData(
        last: old.last,
        disabled: old.disabled,
        packs: old.packs,
        packLast: old.packLast,
        deferred: {...old.deferred}..remove(roomId),
        undo: old.undo,
      ),
    );
  }

  Future<void> reset(Room room) async {
    final old = state.requireValue;
    // A reset checklist has no ticks left, so it has no ticked days left
    // either: keeping them would leave the week line counting a tick the list
    // no longer shows.
    final ids = {for (final task in room.tasks) task.id};
    await _save(
      RotationData(
        last: old.last,
        disabled: old.disabled,
        packs: {...old.packs}..remove(room.id),
        packLast: {...old.packLast}..removeWhere((id, _) => ids.contains(id)),
        deferred: old.deferred,
        undo: old.undo,
      ),
    );
  }
}

int dayNumber(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// What one room's history adds up to. [due] uses the same rule the plan uses,
/// so the number here is the number the plan would offer.
class RoomInsight {
  const RoomInsight({
    required this.due,
    required this.doneThisWeek,
    required this.lastDay,
  });
  final int due;
  final int doneThisWeek;
  final int? lastDay;
}

/// When a task was last done, from whichever record holds it: a routine room
/// keeps its days in [RotationData.last], a checklist in
/// [RotationData.packLast], because a checklist task is done once and never
/// comes back.
int? doneDay(RotationData data, Chore chore) =>
    data.last[chore.id] ?? data.packLast[chore.id];

/// Due is a routine-room idea: a checklist task is never due again, so this
/// reads the routine record alone.
bool isDue(RotationData data, Chore chore, int today) {
  final day = data.last[chore.id];
  return day == null || today - day >= chore.repeatDays;
}

RoomInsight roomInsight(RotationData data, Room room, int today) {
  var done = 0;
  int? last;
  for (final chore in room.tasks) {
    final day = doneDay(data, chore);
    if (day == null) continue;
    if (today - day < 7) done++;
    if (last == null || day > last) last = day;
  }
  final due = room.tasks
      .where((c) => room.routine ? isDue(data, c, today) : false)
      .length;
  return RoomInsight(due: due, doneThisWeek: done, lastDay: last);
}

/// How many days back the week line counts. The copy states this number, so it
/// lives here once and the sentence is built from it.
const weekWindowDays = 7;

/// Everything finished in the last week, across every room and checklist.
int doneThisWeek(RotationData data, List<Room> rooms, int today) {
  var done = 0;
  for (final room in rooms) {
    for (final chore in room.tasks) {
      final day = doneDay(data, chore);
      if (day != null && today - day < weekWindowDays) done++;
    }
  }
  return done;
}

class Plan {
  const Plan(this.room, this.tasks);
  final Room room;
  final List<Chore> tasks;
  int get minutes => tasks.fold(0, (sum, t) => sum + t.minutes);
}

List<Plan> recommend({
  required List<Room> rooms,
  required RotationData data,
  required DateTime now,
  required int budget,
  String? packId,
}) {
  final today = dayNumber(now);
  final plans = <(Plan, int, int, int)>[];
  for (final (index, room) in rooms.indexed) {
    if (packId == null
        ? !room.routine || data.disabled.contains(room.id)
        : room.routine || room.id != packId) {
      continue;
    }
    // Put off for today: the room is out of the rotation until tomorrow, and
    // comes back with every due task it had.
    if (packId == null && data.deferred[room.id] == today) continue;
    final pending = room.routine
        ? room.tasks.where((t) {
            final day = data.last[t.id];
            return day == null || today - day >= t.repeatDays;
          }).toList()
        : room.tasks
              .where((t) => !(data.packs[room.id]?.contains(t.id) ?? false))
              .toList();
    final visible = <Chore>[];
    var left = budget;
    for (final t in pending) {
      if (t.minutes <= left) {
        visible.add(t);
        left -= t.minutes;
      }
    }
    if (visible.isEmpty) continue;
    final completedToday = room.tasks
        .where((t) => data.last[t.id] == today)
        .length;
    final newest = room.tasks
        .map((t) => data.last[t.id] ?? -1)
        .reduce((a, b) => a > b ? a : b);
    plans.add((
      Plan(room, List.unmodifiable(visible)),
      completedToday,
      newest,
      index,
    ));
  }
  plans.sort((a, b) {
    final todayOrder = a.$2.compareTo(b.$2);
    if (todayOrder != 0) return todayOrder;
    final recency = a.$3.compareTo(b.$3);
    return recency != 0 ? recency : a.$4.compareTo(b.$4);
  });
  return plans.map((e) => e.$1).toList(growable: false);
}

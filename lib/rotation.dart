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
  // Effort is derived from minutes so content stays the single source:
  // a short wipe is light, a long scrub is heavy. Points reward both.
  int get effort => minutes <= 3 ? 1 : (minutes <= 5 ? 2 : 3);
  int get points => minutes + effort * 2;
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

class Completion {
  const Completion(this.day, this.member, this.points, this.taskId);
  final int day, points;
  final String member, taskId;
  Map<String, dynamic> toJson() =>
      {'d': day, 'm': member, 'p': points, 't': taskId};
  factory Completion.fromJson(Map<String, dynamic> m) => Completion(
    m['d'] as int? ?? 0,
    m['m'] as String? ?? '',
    m['p'] as int? ?? 0,
    m['t'] as String? ?? '',
  );
}

class RotationData {
  const RotationData({
    this.last = const {},
    this.disabled = const {},
    this.packs = const {},
    this.packLast = const {},
    this.deferred = const {},
    this.undo,
    this.onboarded = false,
    this.dailyMinutes = 15,
    this.members = const [],
    this.reminderHour,
    this.reminderMinute,
    this.log = const [],
    this.streak = 0,
    this.lastActiveDay,
    this.freezeWeek,
    this.skipped = const {},
    this.turnShift = 0,
  });
  final Map<String, int> last;
  final Set<String> disabled;
  final Map<String, Set<String>> packs;
  final Map<String, int> packLast;
  final Map<String, int> deferred;
  final UndoRecord? undo;
  // 1.1 profile/engine fields. All optional in stored JSON so a 1.0
  // rotation.v1 payload migrates with nothing lost.
  final bool onboarded;
  final int dailyMinutes;
  final List<String> members;
  final int? reminderHour, reminderMinute;
  final List<Completion> log;
  final int streak;
  final int? lastActiveDay;
  final int? freezeWeek;
  // Tasks put off today (skip/later), taskId -> day.
  final Map<String, int> skipped;
  // Manual turn swaps: added to the day number when picking today's turn,
  // so swapping today also moves tomorrow to the next person.
  final int turnShift;

  RotationData copyWith({
    Map<String, int>? last,
    Set<String>? disabled,
    Map<String, Set<String>>? packs,
    Map<String, int>? packLast,
    Map<String, int>? deferred,
    UndoRecord? undo,
    bool clearUndo = false,
    bool? onboarded,
    int? dailyMinutes,
    List<String>? members,
    int? reminderHour,
    int? reminderMinute,
    bool clearReminder = false,
    List<Completion>? log,
    int? streak,
    int? lastActiveDay,
    int? freezeWeek,
    Map<String, int>? skipped,
    int? turnShift,
  }) => RotationData(
    last: last ?? this.last,
    disabled: disabled ?? this.disabled,
    packs: packs ?? this.packs,
    packLast: packLast ?? this.packLast,
    deferred: deferred ?? this.deferred,
    undo: clearUndo ? null : (undo ?? this.undo),
    onboarded: onboarded ?? this.onboarded,
    dailyMinutes: dailyMinutes ?? this.dailyMinutes,
    members: members ?? this.members,
    reminderHour: clearReminder ? null : (reminderHour ?? this.reminderHour),
    reminderMinute:
        clearReminder ? null : (reminderMinute ?? this.reminderMinute),
    log: log ?? this.log,
    streak: streak ?? this.streak,
    lastActiveDay: lastActiveDay ?? this.lastActiveDay,
    freezeWeek: freezeWeek ?? this.freezeWeek,
    skipped: skipped ?? this.skipped,
    turnShift: turnShift ?? this.turnShift,
  );

  factory RotationData.decode(String? source) {
    if (source == null) return const RotationData();
    final m = jsonDecode(source) as Map<String, dynamic>;
    final last = ((m['last'] as Map?) ?? const {}).cast<String, int>();
    final packs = ((m['packs'] as Map<String, dynamic>?) ?? const {}).map(
      (k, v) => MapEntry(k, (v as List).cast<String>().toSet()),
    );
    return RotationData(
      last: last,
      disabled: ((m['disabled'] as List?) ?? const []).cast<String>().toSet(),
      packs: packs,
      packLast: ((m['packLast'] as Map?) ?? const {}).cast<String, int>(),
      deferred: ((m['deferred'] as Map?) ?? const {}).cast<String, int>(),
      undo: switch (m['undo']) {
        final Map<String, dynamic> u => UndoRecord.fromJson(u),
        _ => null,
      },
      // A 1.0 user with history is not sent through onboarding again.
      onboarded:
          m['onboarded'] as bool? ?? (last.isNotEmpty || packs.isNotEmpty),
      dailyMinutes: m['dailyMinutes'] as int? ?? 15,
      members: ((m['members'] as List?) ?? const []).cast<String>(),
      reminderHour: m['reminderHour'] as int?,
      reminderMinute: m['reminderMinute'] as int?,
      log: ((m['log'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(Completion.fromJson)
          .toList(),
      streak: m['streak'] as int? ?? 0,
      lastActiveDay: m['lastActiveDay'] as int?,
      freezeWeek: m['freezeWeek'] as int?,
      skipped: ((m['skipped'] as Map?) ?? const {}).cast<String, int>(),
      turnShift: m['turnShift'] as int? ?? 0,
    );
  }

  String encode() => jsonEncode({
    'last': last,
    'disabled': disabled.toList(),
    'packs': packs.map((k, v) => MapEntry(k, v.toList())),
    'packLast': packLast,
    'deferred': deferred,
    if (undo != null) 'undo': undo!.toJson(),
    'onboarded': onboarded,
    'dailyMinutes': dailyMinutes,
    'members': members,
    'reminderHour': reminderHour,
    'reminderMinute': reminderMinute,
    'log': log.map((c) => c.toJson()).toList(),
    'streak': streak,
    'lastActiveDay': lastActiveDay,
    'freezeWeek': freezeWeek,
    'skipped': skipped,
    'turnShift': turnShift,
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

  int get _today => dayNumber(ref.read(clockProvider)());

  Future<void> setRoom(String id, bool enabled) async {
    final old = state.requireValue;
    final disabled = {...old.disabled};
    if (enabled) {
      disabled.remove(id);
    } else {
      disabled.add(id);
    }
    await _save(old.copyWith(disabled: disabled));
  }

  Future<void> saveProfile({
    bool? onboarded,
    int? dailyMinutes,
    List<String>? members,
    Set<String>? disabled,
    int? reminderHour,
    int? reminderMinute,
    bool clearReminder = false,
  }) async {
    final old = state.requireValue;
    await _save(
      old.copyWith(
        onboarded: onboarded,
        dailyMinutes: dailyMinutes,
        members: members,
        disabled: disabled,
        reminderHour: reminderHour,
        reminderMinute: reminderMinute,
        clearReminder: clearReminder,
      ),
    );
  }

  Future<void> addMember(String name) async {
    final old = state.requireValue;
    final clean = name.trim();
    if (clean.isEmpty || old.members.contains(clean)) return;
    await _save(old.copyWith(members: [...old.members, clean]));
  }

  /// Removes one name only. Everyone else's points and history stay.
  Future<void> removeMember(String name) async {
    final old = state.requireValue;
    await _save(
      old.copyWith(members: old.members.where((m) => m != name).toList()),
    );
  }

  /// Renames a member and moves their past points to the new name, so
  /// editing a name never loses the weekly race history.
  Future<void> renameMember(String oldName, String newName) async {
    final old = state.requireValue;
    final clean = newName.trim();
    if (clean.isEmpty || clean == oldName) return;
    if (old.members.contains(clean)) return;
    await _save(
      old.copyWith(
        members: [
          for (final m in old.members) m == oldName ? clean : m,
        ],
        log: [
          for (final c in old.log)
            c.member == oldName
                ? Completion(c.day, clean, c.points, c.taskId)
                : c,
        ],
      ),
    );
  }

  /// Passes today's turn to the next person.
  Future<void> swapTurn() async {
    final old = state.requireValue;
    if (old.members.length < 2) return;
    await _save(old.copyWith(turnShift: old.turnShift + 1));
  }

  /// One task, done. Updates dirtiness, points, the weekly race log and the
  /// forgiving streak in one save.
  Future<void> completeTask(Room room, Chore task, String member) async {
    final old = state.requireValue;
    final today = _today;
    final streak = nextStreak(old, today);
    final log = [...old.log, Completion(today, member, task.points, task.id)];
    await _save(
      old.copyWith(
        last: room.routine ? {...old.last, task.id: today} : old.last,
        packs: room.routine
            ? old.packs
            : {
                ...old.packs,
                room.id: {...?old.packs[room.id], task.id},
              },
        packLast: room.routine
            ? old.packLast
            : {...old.packLast, task.id: today},
        log: log.length > 600 ? log.sublist(log.length - 600) : log,
        streak: streak.$1,
        lastActiveDay: today,
        freezeWeek: streak.$2,
        skipped: {...old.skipped}..remove(task.id),
        undo: UndoRecord(
          day: today,
          lastBefore: room.routine ? {task.id: old.last[task.id]} : const {},
          packRoomId: room.routine ? null : room.id,
          packBefore: room.routine ? null : (old.packs[room.id] ?? const {}),
          packLastBefore:
              room.routine ? const {} : {task.id: old.packLast[task.id]},
        ),
      ),
    );
  }

  Future<void> skipTask(String taskId) async {
    final old = state.requireValue;
    await _save(old.copyWith(skipped: {...old.skipped, taskId: _today}));
  }

  Future<void> finish(Plan plan, Set<String> done) async {
    final old = state.requireValue;
    final valid = plan.tasks.map((t) => t.id).where(done.contains).toList();
    final today = _today;
    if (plan.room.routine) {
      await _save(
        old.copyWith(
          last: {...old.last, for (final id in valid) id: today},
          undo: UndoRecord(
            day: today,
            lastBefore: {for (final id in valid) id: old.last[id]},
          ),
        ),
      );
    } else {
      final before = old.packs[plan.room.id] ?? const <String>{};
      await _save(
        old.copyWith(
          packs: {
            ...old.packs,
            plan.room.id: {...before, ...valid},
          },
          packLast: {...old.packLast, for (final id in valid) id: today},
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
      old.copyWith(
        last: last,
        packs: packs,
        packLast: packLast,
        clearUndo: true,
      ),
    );
  }

  Future<void> deferRoom(String roomId) async {
    final old = state.requireValue;
    await _save(
      old.copyWith(deferred: {...old.deferred, roomId: _today}),
    );
  }

  Future<void> undeferRoom(String roomId) async {
    final old = state.requireValue;
    await _save(
      old.copyWith(deferred: {...old.deferred}..remove(roomId)),
    );
  }

  Future<void> reset(Room room) async {
    final old = state.requireValue;
    final ids = {for (final task in room.tasks) task.id};
    await _save(
      old.copyWith(
        packs: {...old.packs}..remove(room.id),
        packLast: {...old.packLast}..removeWhere((id, _) => ids.contains(id)),
      ),
    );
  }

  /// Wipe everything local (settings reset, confirmed by the user first).
  Future<void> resetAll() async {
    await ref.read(prefsProvider).remove(storageKey);
    if (ref.mounted) state = const AsyncData(RotationData());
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

// ---------------------------------------------------------------------------
// 1.1 engine: dirtiness, one-task picking, streak, family race.
// ---------------------------------------------------------------------------

/// How dirty a task is: elapsed / its own interval. Never done counts as
/// mostly dirty, not fully, so a new home does not read as 0% clean.
double dirtiness(RotationData data, Chore task, int today) {
  final day = data.last[task.id];
  if (day == null) return 0.7;
  final elapsed = today - day;
  if (elapsed <= 0) return 0;
  final ratio = elapsed / task.repeatDays;
  return ratio > 1.5 ? 1.5 : ratio;
}

double roomCleanliness(RotationData data, Room room, int today) {
  if (room.tasks.isEmpty) return 1;
  var dirt = 0.0;
  for (final t in room.tasks) {
    final d = dirtiness(data, t, today);
    dirt += d > 1 ? 1 : d;
  }
  return 1 - dirt / room.tasks.length;
}

/// Whole-home cleanliness 0..1 over the rooms the user actually has.
double homeCleanliness(
  RotationData data,
  List<Room> rooms,
  int today, {
  Set<String>? allowedIds,
}) {
  final routine = rooms
      .where(
        (r) =>
            r.routine &&
            !data.disabled.contains(r.id) &&
            (allowedIds == null || allowedIds.contains(r.id)),
      )
      .toList();
  if (routine.isEmpty) return 1;
  var sum = 0.0;
  for (final r in routine) {
    sum += roomCleanliness(data, r, today);
  }
  return sum / routine.length;
}

class PickedTask {
  const PickedTask(this.room, this.task);
  final Room room;
  final Chore task;
}

/// The one task to do now: dirtiest first, fitting the chosen minutes and
/// (for a 5-minute day) light effort. Skipped-today tasks sit out.
PickedTask? pickNextTask({
  required List<Room> rooms,
  required RotationData data,
  required int today,
  required int budgetMinutes,
  Set<String> exclude = const {},
}) {
  final candidates = <(PickedTask, double)>[];
  for (final room in rooms) {
    if (!room.routine || data.disabled.contains(room.id)) continue;
    for (final task in room.tasks) {
      if (exclude.contains(task.id)) continue;
      if (data.skipped[task.id] == today) continue;
      final dirt = dirtiness(data, task, today);
      if (dirt < 0.34) continue; // still clean enough; leave it alone
      candidates.add((PickedTask(room, task), dirt));
    }
  }
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) {
    final fitsA = a.$1.task.minutes <= budgetMinutes ? 0 : 1;
    final fitsB = b.$1.task.minutes <= budgetMinutes ? 0 : 1;
    if (fitsA != fitsB) return fitsA - fitsB;
    if (budgetMinutes <= 5) {
      final e = a.$1.task.effort.compareTo(b.$1.task.effort);
      if (e != 0 && (b.$2 - a.$2).abs() < 0.25) return e;
    }
    final d = b.$2.compareTo(a.$2);
    if (d != 0) return d;
    return a.$1.task.minutes.compareTo(b.$1.task.minutes);
  });
  return candidates.first.$1;
}

/// Guest plan: entry/living, guest bath, kitchen — in that order, one task
/// at a time, skipping what is already ticked in those packs.
List<PickedTask> guestPlan(List<Room> rooms, RotationData data) {
  const order = ['guest_entry', 'guest_bath', 'guest_kitchen'];
  final out = <PickedTask>[];
  for (final id in order) {
    for (final room in rooms) {
      if (room.id != id) continue;
      final done = data.packs[room.id] ?? const <String>{};
      for (final task in room.tasks) {
        if (!done.contains(task.id)) out.add(PickedTask(room, task));
      }
    }
  }
  return out;
}

/// Forgiving streak: one missed day per week is frozen automatically.
(int, int?) nextStreak(RotationData data, int today) {
  final last = data.lastActiveDay;
  if (last == null) return (1, data.freezeWeek);
  if (last == today) return (data.streak < 1 ? 1 : data.streak, data.freezeWeek);
  if (today - last == 1) return (data.streak + 1, data.freezeWeek);
  final week = today ~/ 7;
  if (today - last == 2 && data.freezeWeek != week) {
    return (data.streak + 1, week); // frozen day bridges the gap
  }
  return (1, data.freezeWeek);
}

/// Points per member in the last 7 days (the weekly race).
Map<String, int> weeklyPoints(RotationData data, int today) {
  final out = <String, int>{};
  for (final c in data.log) {
    if (today - c.day < 7 && c.member.isNotEmpty) {
      out[c.member] = (out[c.member] ?? 0) + c.points;
    }
  }
  return out;
}

int totalPoints(RotationData data) =>
    data.log.fold(0, (sum, c) => sum + c.points);

/// Whose turn today is, rotating by day (plus manual swaps).
/// Null when no names were added yet.
String? turnToday(RotationData data, int today) {
  if (data.members.isEmpty) return null;
  return data.members[(today + data.turnShift) % data.members.length];
}

/// Whose turn tomorrow is, so the family page can explain the rotation.
String? turnTomorrow(RotationData data, int today) =>
    turnToday(data, today + 1);

import 'package:material_ui/material_ui.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'app_config.dart';
import 'l10n/app_localizations.dart';
import 'rotation.dart';
import 'ui_shared.dart';
import 'iap_config.dart';
import 'pro.dart';
import 'upgrade/pro_store.dart';
import 'ads/ads_init.dart';
import 'ads/banner_ad_bar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Capture builds only: the store set is photographed on a device in the
  // language of the listing it goes into, and a frame may not open on a
  // brand-new install. This writes the same preferences a reader would have
  // after a few ordinary weeks. Every other build starts empty.
  if (const bool.fromEnvironment('CAPTURE_MODE')) await _seedCapture();
  // Consent and the ads SDK run beside the first frame, never in front of it.
  // start() does not throw: a build that cannot initialise ads runs with them
  // off instead of taking the app down.
  unawaited(AdsInit.start());
  // Read the store beside the first frame: a slow or missing store never holds
  // the app back, and the free rotation keeps working without one.
  unawaited(ProStore.instance.start());
  runApp(const ProviderScope(child: CleaningApp()));
}

/// The state the store screenshots are taken in: a home that has been cleaned
/// for a week or two, and the language of the listing. Only reachable from a
/// build that passes --dart-define=CAPTURE_MODE=true.
Future<void> _seedCapture() async {
  const locale = String.fromEnvironment('CAPTURE_LOCALE', defaultValue: 'en');
  final prefs = SharedPreferencesAsync();
  await prefs.setString(AppConfig.localeKey, locale == 'ar' ? 'ar' : 'en');
  await prefs.setString(AppConfig.appearanceKey, 'light');
  if (await prefs.getString(RotationStore.storageKey) != null) return;
  final rooms = readRooms(
    await rootBundle.loadString('assets/checklists.json'),
  );
  final today = dayNumber(DateTime.now());
  final last = <String, int>{};
  for (final room in rooms.where((r) => r.routine)) {
    for (final (i, chore) in room.tasks.indexed) {
      // Spread over the last ten days, so some chores are done today, some are
      // a few days old and some have come due: the list reads like a week of
      // ordinary cleaning, not like a test fixture.
      last[chore.id] = today - ((i * 2) % 10);
    }
  }
  // One checklist under way, so the packs page shows progress and a last date
  // instead of a column of zeroes.
  final packs = <String, Set<String>>{};
  final packLast = <String, int>{};
  final pack = rooms.where((r) => !r.routine).firstOrNull;
  if (pack != null) {
    final done = pack.tasks.take(pack.tasks.length ~/ 2).toList();
    packs[pack.id] = {for (final task in done) task.id};
    for (final (i, task) in done.indexed) {
      packLast[task.id] = today - (i + 1);
    }
  }
  await prefs.setString(
    RotationStore.storageKey,
    RotationData(last: last, packs: packs, packLast: packLast).encode(),
  );
}

class CleaningApp extends ConsumerStatefulWidget {
  const CleaningApp({super.key});
  @override
  ConsumerState<CleaningApp> createState() => _AppState();
}

class _AppState extends ConsumerState<CleaningApp> {
  late final GoRouter router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Home()),
      GoRoute(
        path: '/choose/:minutes',
        builder: (_, s) => CleaningChoice(
          minutes: int.tryParse(s.pathParameters['minutes']!) ?? 10,
        ),
      ),

      GoRoute(path: '/settings', builder: (_, _) => const SettingsPage()),
      GoRoute(
        path: '/privacy',
        builder: (_, _) => const PolicyPage(terms: false),
      ),
      GoRoute(path: '/terms', builder: (_, _) => const PolicyPage(terms: true)),
      GoRoute(path: '/rooms', builder: (_, _) => const RoomsPage()),
      GoRoute(path: '/due', builder: (_, _) => const DuePage()),
      GoRoute(
        path: '/packs/:minutes',
        builder: (_, s) => PacksPage(
          minutes: int.tryParse(s.pathParameters['minutes']!) ?? 10,
        ),
      ),
      GoRoute(
        path: '/pack/:id/:minutes',
        builder: (_, s) => PackPage(
          id: s.pathParameters['id']!,
          minutes: int.tryParse(s.pathParameters['minutes']!) ?? 10,
        ),
      ),
      GoRoute(
        path: '/plan/:minutes',
        builder: (_, s) => PlanPage(
          minutes: int.tryParse(s.pathParameters['minutes']!) ?? 10,
          pack: s.uri.queryParameters['pack'],
        ),
      ),
      GoRoute(
        path: '/finish',
        builder: (_, s) =>
            DonePage(isPack: s.uri.queryParameters['pack'] == 'yes'),
      ),
    ],
  );
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(languageProvider.notifier).restore();
      if (mounted) ref.read(appearanceProvider.notifier).restore();
    });
  }

  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    debugShowCheckedModeBanner: false,
    locale: Locale(ref.watch(languageProvider)),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: buildTheme(
      Brightness.light,
      arabic: ref.watch(languageProvider) == 'ar',
    ),
    darkTheme: buildTheme(
      Brightness.dark,
      arabic: ref.watch(languageProvider) == 'ar',
    ),
    themeMode: switch (ref.watch(appearanceProvider)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    },
    routerConfig: router,
  );
}

const budgets = [10, 20, 40];
bool arabic(BuildContext c) => Localizations.localeOf(c).languageCode == 'ar';
IconData roomIcon(String name) => switch (name) {
  'kitchen' => Icons.soup_kitchen_outlined,
  'bath' => Icons.bathtub_outlined,
  'living' => Icons.weekend_outlined,
  'bed' => Icons.bed_outlined,
  'dining' => Icons.table_restaurant_outlined,
  'entry' => Icons.door_front_door_outlined,
  'laundry' => Icons.local_laundry_service_outlined,
  'office' => Icons.desk_outlined,
  'kids' => Icons.toys_outlined,
  'outside' => Icons.yard_outlined,
  'move' => Icons.inventory_2_outlined,
  'guest' => Icons.people_outline,
  _ => Icons.home_outlined,
};

class BudgetButtons extends StatelessWidget {
  const BudgetButtons({super.key});
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 9,
    runSpacing: 9,
    children: [
      for (final (i, min) in budgets.indexed)
        SizedBox(
          width: 99,
          child: i == 0
              ? FilledButton(
                  onPressed: () => context.push('/choose/$min'),
                  child: Text(minutesLabel(context, min)),
                )
              : OutlinedButton(
                  onPressed: () => context.push('/choose/$min'),
                  child: Text(minutesLabel(context, min)),
                ),
        ),
    ],
  );
}

class Home extends ConsumerWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final rooms = ref.watch(allowedRoomsProvider);
    final data = ref.watch(rotationProvider).asData?.value;
    final today = ref.watch(clockProvider)();
    final rotation = rooms.isEmpty || data == null
        ? const <Plan>[]
        : recommend(rooms: rooms, data: data, now: today, budget: 40);
    final day = dayNumber(today);
    final rotationOrder = rotation.map((plan) => plan.room).toList();
    final visibleRooms = data == null
        ? const <Room>[]
        : [
            ...rotationOrder,
            ...rooms.where(
              (room) =>
                  room.routine &&
                  !data.disabled.contains(room.id) &&
                  !rotationOrder.contains(room),
            ),
          ];
    final theme = Theme.of(context);
    return Scaffold(
      // Collapses to nothing until an ad has loaded, so a build with ads off,
      // unfilled or unconfigured leaves no empty box behind.
      bottomNavigationBar: const BannerAdBar(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(23, 19, 23, 24),
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.home_outlined,
                      color: theme.colorScheme.primary,
                      size: 21,
                    ),
                    const SizedBox(width: 8),
                    Text(l.brand, style: theme.textTheme.labelLarge),
                  ],
                ),
                const SizedBox(height: 23),
                Text(
                  l.homeEyebrow,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 7),
                Text(l.homeTitle, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 10),
                Text(l.homeIntro, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 16),
                const BudgetButtons(),
                const SizedBox(height: 30),
                if (visibleRooms.isNotEmpty) ...[
                  Text(l.rotationPreview, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 10),
                  for (final room in visibleRooms)
                    _RoomProgressRow(
                      room: room,
                      due: room.tasks
                          .where((task) => isDue(data!, task, day))
                          .length,
                      finished: room.tasks
                          .where((task) => data!.last[task.id] == day)
                          .length,
                      lastDay: roomInsight(data!, room, day).lastDay,
                      today: day,
                      deferred: data.deferred[room.id] == day,
                      onDefer: () async {
                        final store = ref.read(rotationProvider.notifier);
                        if (data.deferred[room.id] == day) {
                          await store.undeferRoom(room.id);
                        } else {
                          await store.deferRoom(room.id);
                        }
                      },
                    ),
                  const SizedBox(height: 6),
                  // The week is a line under the list, not the point of the
                  // screen: the morning question is which room is next.
                  Text(
                    '${tasksLabel(context, doneThisWeek(data!, rooms, day))} '
                    '${l.inLastWeek(context.num(weekWindowDays))}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ] else if (data != null)
                  Text(l.caughtUp, style: theme.textTheme.titleMedium),
                // The done screen offers the take-back once, and a person who
                // tapped back home has left it behind. The same take-back is
                // here while the session can still be undone, because the
                // wrong tap is noticed on the list, not on the screen that
                // congratulated them.
                if (data?.undo != null) ...[
                  const SizedBox(height: 14),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () async {
                        await ref
                            .read(rotationProvider.notifier)
                            .undoLastFinish();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l.sessionUndone)),
                        );
                      },
                      icon: const Icon(Icons.undo, size: 15),
                      label: Text(l.undoSession),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoomProgressRow extends StatelessWidget {
  const _RoomProgressRow({
    required this.room,
    required this.finished,
    required this.due,
    required this.lastDay,
    required this.today,
    required this.deferred,
    required this.onDefer,
  });
  final Room room;
  final int finished, due;
  final int? lastDay;
  final int today;
  final bool deferred;
  final VoidCallback onDefer;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = finished + due;
    return Container(
      key: ValueKey('home-room-${room.id}'),
      constraints: const BoxConstraints(minHeight: 80),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: colors.tertiaryContainer,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              roomIcon(room.icon),
              size: 23,
              color: colors.onTertiaryContainer,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  room.label(arabic(context)),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  // The count says what is left; the line under it says when
                  // the room was last touched, which is what decides whether it
                  // is the next one to do. A deferred room says so instead.
                  deferred
                      ? l.deferredToday
                      : lastDay == null
                      ? l.neverCleaned
                      : l.lastCleaned(
                          context.num(today - lastDay!),
                          today - lastDay!,
                        ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                // The card reads as one account of the room, in the order a
                // person asks: what happened last, what is still due, then what
                // can be done about it. The control sits under the facts it
                // acts on rather than between them.
                Text(
                  l.dueTasks(context.num(due)),
                  style: theme.textTheme.bodySmall,
                ),
                // Put a room off, or bring it back: the smallest control that
                // answers "not this one today" without lying about history.
                // Nothing due means nothing to put off, so the control is not
                // offered: a button that does nothing is worse than no button.
                if (deferred || due > 0)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: onDefer,
                      icon: Icon(
                        deferred ? Icons.undo : Icons.snooze,
                        size: 15,
                      ),
                      label: Text(deferred ? l.restoreRoom : l.deferRoom),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: theme.textTheme.labelSmall,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 11),
          Semantics(
            label: l.progress(context.num(finished), context.num(count)),
            child: ExcludeSemantics(
              child: SizedBox.square(
                dimension: 47,
                child: Center(
                  child: SizedBox.square(
                    dimension: 34,
                    child: CircularProgressIndicator(
                      value: count == 0 ? 1 : finished / count,
                      strokeWidth: 4,
                      backgroundColor: colors.outlineVariant,
                      color: colors.primary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CleaningChoice extends ConsumerWidget {
  const CleaningChoice({super.key, required this.minutes});
  final int minutes;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final rooms = ref.watch(allowedRoomsProvider);
    final data = ref.watch(rotationProvider).asData?.value;
    final now = ref.watch(clockProvider)();
    final suggested = rooms.isEmpty || data == null
        ? null
        : (recommend(
            rooms: rooms,
            data: data,
            now: now,
            budget: minutes,
          ).firstOrNull);
    return FocusPage(
      title: l.focusQuestion,
      eyebrow: minutesLabel(context, minutes),
      icon: Icons.cleaning_services_outlined,
      headerActions: [
        IconButton(
          tooltip: l.settings,
          onPressed: () => context.push('/settings'),
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
      children: [
        ChoiceCard(
          icon: Icons.repeat,
          title: l.rotation,
          hint: l.rotationHint,
          onTap: () => context.push('/plan/$minutes'),
        ),
        const SizedBox(height: 12),
        ChoiceCard(
          icon: Icons.checklist,
          title: l.packs,
          hint: l.packsHint,
          onTap: () => context.push('/packs/$minutes'),
        ),
        const SizedBox(height: 12),
        ChoiceCard(
          icon: Icons.tune,
          title: l.yourRooms,
          hint: l.roomsHint,
          onTap: () => context.push('/rooms'),
        ),
        if (suggested != null) ...[
          const SizedBox(height: 26),
          Text(
            l.suggestionNow,
            style: Theme.of(context).textTheme.labelLarge!.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          // The suggestion is the fastest way into a session, so it must be
          // tappable: it used to be a plain row that did nothing.
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => context.push('/plan/$minutes'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Row(
                children: [
                  Icon(
                    roomIcon(suggested.room.icon),
                    color: Theme.of(context).colorScheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      suggested.room.label(context.isArabic),
                      style: Theme.of(context).textTheme.titleMedium!
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    tasksLabel(context, suggested.tasks.length),
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 4),
                  forwardChevron(context),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

Widget withRotation(
  WidgetRef ref,
  BuildContext context,
  Widget Function(List<Room>, RotationData) build,
) {
  final rooms = ref.watch(catalogProvider);
  final data = ref.watch(rotationProvider);
  final l = context.l;
  if (rooms.hasError || data.hasError) {
    return FocusPage(
      title: l.loadProblem,
      children: [
        OutlinedButton(
          onPressed: () {
            ref.invalidate(catalogProvider);
            ref.invalidate(rotationProvider);
          },
          child: Text(l.tryAgain),
        ),
      ],
    );
  }
  if (!rooms.hasValue || !data.hasValue) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
  return build(rooms.requireValue, data.requireValue);
}

class RoomsPage extends ConsumerStatefulWidget {
  const RoomsPage({super.key});
  @override
  ConsumerState<RoomsPage> createState() => _RoomsState();
}

class _RoomsState extends ConsumerState<RoomsPage> {
  bool saving = false;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    // A purchase changes what these rows may do, so the page follows the
    // store rather than being rebuilt by the screen that opened the sheet.
    animation: ProStore.instance,
    builder: (context, _) => withRotation(ref, context, (rooms, data) {
      final l = context.l;
      final available = rooms.where((r) => r.routine).toList();
      final pro = proActive();
      final enabled = available
          .where((r) => !data.disabled.contains(r.id))
          .length;

      Widget roomTile(int index, Room room) {
        // Free tier is about 35% of the rooms; the rest are Pro, or one
        // room at a time through a rewarded ad. A locked row says how
        // much is free and how much is locked instead of doing nothing.
        if (!zoneUnlocked(ref, rooms, room)) {
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.lock_outline),
            title: Text(room.label(arabic(context))),
            subtitle: Text(
              l.freeLocked(
                context.num(IAPConfig.freeRooms),
                context.num(available.length - IAPConfig.freeRooms),
              ),
            ),
            trailing: Text(l.proTitle),
            onTap: () => openProOffer(context, ref, zoneId: room.id),
          );
        }
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: Icon(roomIcon(room.icon)),
          title: Text(room.label(arabic(context))),
          value: !data.disabled.contains(room.id),
          onChanged:
              saving || (enabled == 1 && !data.disabled.contains(room.id))
              ? null
              : (v) async {
                  setState(() => saving = true);
                  try {
                    await ref
                        .read(rotationProvider.notifier)
                        .setRoom(room.id, v);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(l.storageProblem)));
                    }
                  } finally {
                    if (mounted) setState(() => saving = false);
                  }
                },
        );
      }

      return FocusPage(
        title: l.yourRooms,
        description: l.roomsIntro,
        icon: Icons.tune,
        children: [
          for (final (index, room) in available.indexed) roomTile(index, room),
        ],
      );
    }),
  );
}

class PacksPage extends ConsumerWidget {
  const PacksPage({super.key, required this.minutes});
  final int minutes;
  @override
  Widget build(BuildContext context, WidgetRef ref) => AnimatedBuilder(
    animation: ProStore.instance,
    builder: (context, _) => withRotation(ref, context, (rooms, data) {
      final l = context.l;
      final pro = proActive();
      final today = dayNumber(ref.watch(clockProvider)());
      // A checklist row says how far it got and when it last moved: the same
      // "when was this" a person asks of a saved document, asked of a
      // checklist. A checklist nobody has ticked says only its progress,
      // because there is no when to give.
      int? lastTick(Room room) {
        int? last;
        for (final task in room.tasks) {
          final day = data.packLast[task.id];
          if (day != null && (last == null || day > last)) last = day;
        }
        return last;
      }

      return FocusPage(
        title: l.choosePack,
        description: l.packIntro,
        icon: Icons.checklist,
        children: [
          // The guest-arrival and move-out checklists are the paid tier, so a
          // locked row says so instead of opening a checklist nobody can use.
          for (final room in rooms.where((r) => !r.routine))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                zoneUnlocked(ref, rooms, room)
                    ? roomIcon(room.icon)
                    : Icons.lock_outline,
              ),
              title: Text(room.label(arabic(context))),
              subtitle: Text(
                [
                  l.progress(
                    context.num(data.packs[room.id]?.length ?? 0),
                    context.num(room.tasks.length),
                  ),
                  if (lastTick(room) case final day?)
                    l.lastCleaned(context.num(today - day), today - day),
                ].join(' • '),
              ),
              onTap: zoneUnlocked(ref, rooms, room)
                  ? () => context.push('/pack/${room.id}/$minutes')
                  : () => openProOffer(context, ref, zoneId: room.id),
              trailing: forwardChevron(context),
            ),
        ],
      );
    }),
  );
}

class PackPage extends ConsumerStatefulWidget {
  const PackPage({super.key, required this.id, required this.minutes});
  final String id;
  final int minutes;
  @override
  ConsumerState<PackPage> createState() => _PackState();
}

class _PackState extends ConsumerState<PackPage> {
  bool saving = false;
  @override
  Widget build(BuildContext context) => withRotation(ref, context, (
    rooms,
    data,
  ) {
    final l = context.l;
    final room = rooms
        .where((r) => !r.routine && r.id == widget.id)
        .firstOrNull;
    if (room == null) {
      return FocusPage(
        title: l.choosePack,
        children: [
          TextButton(onPressed: () => context.go('/'), child: Text(l.backHome)),
        ],
      );
    }
    // Deep links and restored routes land here too: a locked checklist
    // stays locked however it was reached.
    if (!zoneUnlocked(ref, rooms, room)) {
      return FocusPage(
        title: room.label(arabic(context)),
        icon: Icons.lock_outline,
        description: l.proTitle,
        actions: [
          FilledButton(
            onPressed: () => openProOffer(context, ref, zoneId: room.id),
            child: Text(l.proTitle),
          ),
          TextButton(onPressed: () => context.go('/'), child: Text(l.backHome)),
        ],
        children: const [],
      );
    }
    final count = data.packs[room.id]?.length ?? 0;
    final all = count == room.tasks.length;
    return FocusPage(
      title: room.label(arabic(context)),
      icon: roomIcon(room.icon),
      description: all
          ? l.packFinished
          : l.progress(context.num(count), context.num(room.tasks.length)),
      children: [
        if (!all)
          FilledButton(
            onPressed: () =>
                context.push('/plan/${widget.minutes}?pack=${room.id}'),
            child: Text(l.continuePack),
          ),
        if (count > 0)
          TextButton(
            onPressed: saving
                ? null
                : () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: Text(l.resetTitle),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c, false),
                            child: Text(l.cancel),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: Text(l.resetPack),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true || !context.mounted) return;
                    setState(() => saving = true);
                    try {
                      await ref.read(rotationProvider.notifier).reset(room);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l.storageProblem)),
                        );
                      }
                    } finally {
                      if (mounted) setState(() => saving = false);
                    }
                  },
            child: Text(l.resetPack),
          ),
      ],
    );
  });
}

class PlanPage extends ConsumerStatefulWidget {
  const PlanPage({super.key, required this.minutes, required this.pack});
  final int minutes;
  final String? pack;
  @override
  ConsumerState<PlanPage> createState() => _PlanState();
}

class _PlanState extends ConsumerState<PlanPage> {
  List<Plan>? planList;
  var index = 0;
  final checked = <String>{};
  bool saving = false;
  @override
  Widget build(BuildContext context) => withRotation(ref, context, (
    rooms,
    data,
  ) {
    final l = context.l;
    if (widget.pack != null) {
      final packRoom = rooms
          .where((r) => !r.routine && r.id == widget.pack)
          .firstOrNull;
      if (packRoom != null && !zoneUnlocked(ref, rooms, packRoom)) {
        return FocusPage(
          title: packRoom.label(arabic(context)),
          icon: Icons.lock_outline,
          description: l.proTitle,
          actions: [
            FilledButton(
              onPressed: () =>
                  openProOffer(context, ref, zoneId: packRoom.id),
              child: Text(l.proTitle),
            ),
            TextButton(
              onPressed: () => context.go('/'),
              child: Text(l.backHome),
            ),
          ],
          children: const [],
        );
      }
    }
    final allowed = ref.read(allowedRoomsProvider);
    final plans = planList ??= recommend(
      rooms: widget.pack == null
          ? [...allowed, ...rooms.where((r) => !r.routine)]
          : rooms,
      data: data,
      now: ref.read(clockProvider)(),
      budget: budgets.contains(widget.minutes) ? widget.minutes : 10,
      packId: widget.pack,
    );
    if (plans.isEmpty) {
      return FocusPage(
        title: widget.pack == null ? l.caughtUp : l.packFinished,
        icon: Icons.check_circle_outline,
        description: widget.pack == null ? l.caughtUpBody : null,
        actions: [
          FilledButton(
            onPressed: () => context.go('/'),
            child: Text(l.backHome),
          ),
        ],
        children: [],
      );
    }
    final plan = plans[index];
    final today = dayNumber(ref.read(clockProvider)());
    final remaining = plan.room.routine
        ? plan.room.tasks.where((t) => isDue(data, t, today)).toList()
        : plan.room.tasks
              .where(
                (t) => !(data.packs[plan.room.id]?.contains(t.id) ?? false),
              )
              .toList();
    final backlog = remaining.length;
    // What the whole room still costs, not only how many tasks are in it: the
    // decision on this screen is whether to keep going or stop here.
    final backlogMinutes = remaining.fold(0, (sum, t) => sum + t.minutes);
    return FocusPage(
      title: plan.room.label(arabic(context)),
      icon: roomIcon(plan.room.icon),
      eyebrow: l.roomStep,
      description: l.planDescription(minutesLabel(context, plan.minutes)),
      actions: [
        if (plans.length > 1 && checked.isEmpty)
          TextButton(
            onPressed: saving
                ? null
                : () => setState(() => index = (index + 1) % plans.length),
            child: Text(l.skipRoom),
          ),
        FilledButton.icon(
          onPressed: saving || checked.isEmpty
              ? null
              : () async {
                  setState(() => saving = true);
                  try {
                    await ref
                        .read(rotationProvider.notifier)
                        .finish(plan, checked);
                    if (context.mounted) {
                      context.go(
                        '/finish${widget.pack != null ? '?pack=yes' : ''}',
                      );
                    }
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(l.storageProblem)));
                    }
                  } finally {
                    if (mounted) setState(() => saving = false);
                  }
                },
          icon: const Icon(Icons.check),
          label: Text(l.finish),
        ),
      ],
      children: [
        Text(
          sessionProgressLabel(context, checked.length, plan.tasks.length),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: plan.tasks.isEmpty ? 0 : checked.length / plan.tasks.length,
        ),
        const SizedBox(height: 10),
        Text(
          backlog == 0
              ? l.dueTasks(context.num(backlog))
              : '${l.dueTasks(context.num(backlog))} · '
                    '${l.roomBacklogTime(minutesLabel(context, backlogMinutes))}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        for (final t in plan.tasks)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: checked.contains(t.id),
            title: Text(t.label(arabic(context))),
            // The task's own history, not only the room's: "ten minutes" says
            // what it costs, and the line under it says when it was last done.
            subtitle: Text(
              '${minutesLabel(context, t.minutes)} • '
              '${switch (data.last[t.id]) {
                null => l.neverCleaned,
                final day => l.lastCleaned(context.num(dayNumber(ref.read(clockProvider)()) - day), dayNumber(ref.read(clockProvider)()) - day),
              }}',
            ),
            onChanged: saving
                ? null
                : (v) => setState(() {
                    if (v == true) {
                      checked.add(t.id);
                    } else {
                      checked.remove(t.id);
                    }
                  }),
          ),
      ],
    );
  });
}

class DonePage extends ConsumerWidget {
  const DonePage({super.key, required this.isPack});
  final bool isPack;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(proOffersProvider);
    final today = dayNumber(ref.read(clockProvider)());
    final data = ref.watch(rotationProvider).asData?.value;
    final rooms = ref.watch(allowedRoomsProvider);
    var tasks = 0, minutes = 0;
    final touched = <String>{};
    final next = data == null || rooms.isEmpty
        ? null
        : recommend(
            rooms: rooms,
            data: data,
            now: ref.read(clockProvider)(),
            budget: 10,
          ).firstOrNull;
    final nextRoom = next?.room;
    if (data != null) {
      for (final room in rooms) {
        for (final chore in room.tasks) {
          if (data.last[chore.id] == today) {
            tasks++;
            minutes += chore.minutes;
            touched.add(room.id);
          }
        }
      }
    }
    return FocusPage(
      title: isPack ? context.l.packComplete : context.l.completeTitle,
      description: isPack ? context.l.packCompleteBody : context.l.completeBody,
      icon: Icons.task_alt,
      actions: [
        FilledButton(
          onPressed: () async {
            await ref.read(purchaseIntroProvider).finish(context);
            if (context.mounted) context.go('/');
          },
          child: Text(context.l.backHome),
        ),
        // Finishing is one tap and takes a whole room off the list. If it was
        // the wrong tap, the session can be taken back exactly: only the keys
        // this finish wrote are restored, so a task already done today stays
        // done.
        if (data?.undo != null)
          TextButton(
            onPressed: () async {
              await ref.read(rotationProvider.notifier).undoLastFinish();
              if (!context.mounted) return;
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(context.l.sessionUndone)));
              context.go('/');
            },
            child: Text(context.l.undoSession),
          ),
      ],
      children: [
        if (tasks > 0)
          TodaySummary(tasks: tasks, minutes: minutes, rooms: touched.length),
        if (nextRoom != null) ...[
          const SizedBox(height: 26),
          Text(
            context.l.nextUp,
            style: Theme.of(context).textTheme.labelLarge!.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                roomIcon(nextRoom.icon),
                color: Theme.of(context).colorScheme.primary,
                size: 22,
              ),
              const SizedBox(width: 10),
              Text(
                nextRoom.label(context.isArabic),
                style: Theme.of(context).textTheme.titleMedium!
                    .copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// What to clean today, in the order this app would take the rooms, with the
/// last time each was done. The week's count is a line under the list, not the
/// point of the screen: a person at seven in the morning wants the next room,
/// not a dashboard.
class DuePage extends ConsumerWidget {
  const DuePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    return withRotation(ref, context, (rooms, data) {
      final now = ref.read(clockProvider)();
      final today = dayNumber(now);
      // The order is the app's own: the widest budget so no room is dropped for
      // not fitting, which would make this list disagree with the plan.
      final order = recommend(rooms: rooms, data: data, now: now, budget: 40);
      final week = doneThisWeek(data, rooms, today);
      return FocusPage(
        title: l.dueTitle,
        description: l.dueIntro,
        icon: Icons.checklist_rtl,
        actions: order.isEmpty
            ? null
            : [
                FilledButton.icon(
                  onPressed: () => context.push('/plan/20'),
                  icon: const Icon(Icons.play_arrow),
                  label: Text(l.startNow),
                ),
              ],
        children: [
          if (order.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.nothingDue,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l.nothingDueBody,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            )
          else
            for (final plan in order)
              _DueRow(
                room: plan.room,
                insight: roomInsight(data, plan.room, today),
                today: today,
              ),
          const SizedBox(height: 6),
          Text(
            '${tasksLabel(context, week)} ${l.inLastWeek(context.num(weekWindowDays))}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    });
  }
}

class _DueRow extends StatelessWidget {
  const _DueRow({
    required this.room,
    required this.insight,
    required this.today,
  });
  final Room room;
  final RoomInsight insight;
  final int today;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final last = insight.lastDay;
    final when = last == null
        ? l.neverCleaned
        : l.lastCleaned(context.num(today - last), today - last);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLowest,
          border: Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    room.label(context.isArabic),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    when,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              tasksLabel(context, insight.due),
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.primary,
              ),
            ),
            const SizedBox(width: 4),
            forwardChevron(context),
          ],
        ),
      ),
    );
  }
}

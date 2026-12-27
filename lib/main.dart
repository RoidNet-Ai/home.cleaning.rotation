import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ads/ads_init.dart';
import 'ads/banner_ad_bar.dart';
import 'ads/fullscreen_ads.dart';
import 'ads/native_ad_card.dart';
import 'app_config.dart';
import 'iap_config.dart';
import 'l10n/app_localizations.dart';
import 'pro.dart';
import 'rotation.dart';
import 'services/reminder.dart';
import 'ui_shared.dart';
import 'upgrade/pro_store.dart';

/// One platform lookup for the life of the process: a future made inside
/// build() starts again on every rebuild, so the widget behind it drops back to
/// waiting on a theme change, a rotation or a keyboard opening.
final Future<PackageInfo> _roidnetPackageInfo = PackageInfo.fromPlatform();


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A capture build seeds its own data; a release build can never be one.
  if (const bool.fromEnvironment('CAPTURE_MODE') && !kReleaseMode) {
    await _seedCapture();
  }
  unawaited(AdsInit.start().then((_) => FullScreenAds.preloadAll()));
  unawaited(ProStore.instance.start());
  unawaited(Reminder.init());
  runApp(const ProviderScope(child: CleaningApp()));
}

Future<void> _seedCapture() async {
  const locale = String.fromEnvironment('CAPTURE_LOCALE', defaultValue: 'en');
  final prefs = SharedPreferencesAsync();
  await prefs.setString(AppConfig.localeKey, locale == 'ar' ? 'ar' : 'en');
  await prefs.setString(AppConfig.appearanceKey, 'light');
  if (await prefs.getString(RotationStore.storageKey) != null) return;
  final rooms = readRooms(await rootBundle.loadString('assets/checklists.json'));
  final today = dayNumber(DateTime.now());
  final last = <String, int>{};
  for (final room in rooms.where((r) => r.routine)) {
    for (final (i, chore) in room.tasks.indexed) {
      last[chore.id] = today - ((i * 2) % 10);
    }
  }
  await prefs.setString(
    RotationStore.storageKey,
    RotationData(
      last: last,
      onboarded: true,
      dailyMinutes: 15,
      members: const ['Sara', 'Omar'],
      streak: 6,
      lastActiveDay: today,
      log: [
        Completion(today, 'Sara', 24, 'kitchen.1'),
        Completion(today - 1, 'Omar', 18, 'bath.1'),
      ],
    ).encode(),
  );
}

class CleaningApp extends ConsumerStatefulWidget {
  const CleaningApp({super.key});
  @override
  ConsumerState<CleaningApp> createState() => _AppState();
}

class _AppState extends ConsumerState<CleaningApp>
    with WidgetsBindingObserver {
  late final GoRouter router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Shell()),
      GoRoute(path: '/settings', builder: (_, _) => const Shell(tab: 3)),
      GoRoute(path: '/privacy', builder: (_, _) => const PolicyPage(terms: false)),
      GoRoute(path: '/terms', builder: (_, _) => const PolicyPage(terms: true)),
    ],
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(languageProvider.notifier).restore();
      ref.read(appearanceProvider.notifier).restore();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) FullScreenAds.onPaused();
    if (state == AppLifecycleState.resumed) {
      final onboarded =
          ref.read(rotationProvider).asData?.value.onboarded ?? false;
      unawaited(FullScreenAds.onResumed(onboardingDone: onboarded));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    debugShowCheckedModeBanner: false,
    locale: Locale(ref.watch(languageProvider)),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: buildTheme(Brightness.light, arabic: ref.watch(languageProvider) == 'ar'),
    darkTheme: buildTheme(Brightness.dark, arabic: ref.watch(languageProvider) == 'ar'),
    themeMode: switch (ref.watch(appearanceProvider)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    },
    routerConfig: router,
  );
}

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

/// Confirm-then-watch rewarded flow with explicit loading/failure states.
/// Returns true only when the reward was earned and the zone unlocked.
Future<bool> watchRewardedFor(
  BuildContext context,
  WidgetRef ref,
  String zoneId,
) async {
  final l = context.l;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.l.rewardedConfirmTitle),
      content: Text(ctx.l.rewardedConfirmBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(ctx.l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ctx.l.watchNow),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(l.adLoading), duration: const Duration(seconds: 2)),
  );
  final outcome = await FullScreenAds.showRewarded();
  if (!context.mounted) return false;
  switch (outcome) {
    case RewardedOutcome.earned:
      await ref.read(rewardedUnlocksProvider.notifier).unlock(zoneId);
      return true;
    case RewardedOutcome.dismissed:
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.rewardedDismissed)));
      return false;
    case RewardedOutcome.failed:
    case RewardedOutcome.unavailable:
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.adFailed)));
      return false;
  }
}

class Shell extends ConsumerStatefulWidget {
  const Shell({super.key, this.tab = 0});
  final int tab;
  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  late int _tab = widget.tab;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final data = ref.watch(rotationProvider);
    final rooms = ref.watch(catalogProvider);
    if (data.isLoading || rooms.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (data.hasError || rooms.hasError) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(l.loadProblem, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final value = data.requireValue;
    if (!value.onboarded) {
      return Onboarding(rooms: rooms.requireValue);
    }
    final pages = [
      HomeTab(rooms: rooms.requireValue, data: value),
      RoomsTab(rooms: rooms.requireValue, data: value),
      FamilyTab(rooms: rooms.requireValue, data: value),
      const SettingsTab(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      // Banner sits directly ABOVE the bottom navigation bar, never under it.
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BannerAdBar(),
          NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),
                selectedIcon: const Icon(Icons.home),
                label: l.tabHome,
              ),
              NavigationDestination(
                icon: const Icon(Icons.meeting_room_outlined),
                selectedIcon: const Icon(Icons.meeting_room),
                label: l.tabRooms,
              ),
              NavigationDestination(
                icon: const Icon(Icons.people_outline),
                selectedIcon: const Icon(Icons.people),
                label: l.tabFamily,
              ),
              NavigationDestination(
                icon: const Icon(Icons.settings_outlined),
                selectedIcon: const Icon(Icons.settings),
                label: l.tabSettings,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Onboarding: one question per page, then straight to the first task.
// ---------------------------------------------------------------------------
class Onboarding extends ConsumerStatefulWidget {
  const Onboarding({super.key, required this.rooms});
  final List<Room> rooms;
  @override
  ConsumerState<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends ConsumerState<Onboarding> {
  int _step = 0;
  final Set<String> _have = {};
  int _minutes = 15;
  final _names = TextEditingController();
  int? _reminderHour;

  @override
  void initState() {
    super.initState();
    // Default: the four free rooms on, so one tap on Next is enough.
    _have.addAll(
      widget.rooms.where((r) => r.routine).take(IAPConfig.freeRooms).map((r) => r.id),
    );
  }

  @override
  void dispose() {
    _names.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final routine = widget.rooms.where((r) => r.routine).toList();
    final disabled = {
      for (final r in routine)
        if (!_have.contains(r.id)) r.id,
    };
    final members = _names.text
        .split(RegExp(r'[,،]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .take(6)
        .toList();
    await ref.read(rotationProvider.notifier).saveProfile(
      onboarded: true,
      dailyMinutes: _minutes,
      members: members,
      disabled: disabled,
      reminderHour: _reminderHour,
      reminderMinute: _reminderHour == null ? null : 0,
      clearReminder: _reminderHour == null,
    );
    if (_reminderHour != null && mounted) {
      final granted = await Reminder.requestPermission();
      if (granted && mounted) {
        await Reminder.scheduleDaily(
          hour: _reminderHour!,
          minute: 0,
          title: context.l.guestsComing,
          body: context.l.firstTaskHint,
        );
      }
    }
    // Straight to the first task: value before any paywall.
    if (!mounted) return;
    final data = ref.read(rotationProvider).requireValue;
    final today = dayNumber(DateTime.now());
    final allowed = ref.read(allowedRoomsProvider);
    final pick = pickNextTask(
      rooms: allowed,
      data: data,
      today: today,
      budgetMinutes: _minutes,
    );
    if (pick != null && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TaskPage(pick: pick, budget: _minutes),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final ar = arabic(context);
    final theme = Theme.of(context);
    final routine = widget.rooms.where((r) => r.routine).toList();
    final titles = [l.onbRooms, l.onbMinutes, l.onbFamily, l.onbReminder];
    final hints = [l.onbRoomsHint, l.onbMinutesHint, l.onbFamilyHint, l.onbReminderHint];
    return Scaffold(
      // Banner fully above the system navigation area, never clipped by
      // it; collapses to nothing until an ad has actually loaded.
      bottomNavigationBar: const SafeArea(
        top: false,
        child: BannerAdBar(),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  for (var i = 0; i < 4; i++)
                    Expanded(
                      child: Container(
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: i <= _step
                              ? theme.colorScheme.primary
                              : theme.colorScheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 36),
              Text(
                titles[_step],
                style: theme.textTheme.headlineMedium
                    ?.copyWith(fontSize: 34, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Text(
                hints[_step],
                style: theme.textTheme.bodyLarge?.copyWith(fontSize: 19),
              ),
              const SizedBox(height: 28),
              Expanded(
                child: SingleChildScrollView(
                  child: switch (_step) {
                    0 => Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final room in routine)
                          ChoiceChip(
                            avatar: Icon(roomIcon(room.icon), size: 22),
                            label: Text(
                              room.label(ar),
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            selected: _have.contains(room.id),
                            onSelected: (sel) => setState(() {
                              if (sel) {
                                _have.add(room.id);
                              } else if (_have.length > 1) {
                                _have.remove(room.id);
                              }
                            }),
                          ),
                      ],
                    ),
                    1 => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final m in [5, 15, 30])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: _BigChoice(
                              label: m == 5
                                  ? l.min5
                                  : m == 15
                                      ? l.min15
                                      : l.min30,
                              selected: _minutes == m,
                              onTap: () => setState(() => _minutes = m),
                            ),
                          ),
                      ],
                    ),
                    2 => TextField(
                      controller: _names,
                      style: const TextStyle(fontSize: 20),
                      decoration: InputDecoration(
                        hintText: l.onbFamilyHintField,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                    _ => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final h in [9, 17, 20])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: _BigChoice(
                              label: '${context.num(h)}:00',
                              selected: _reminderHour == h,
                              onTap: () => setState(() => _reminderHour = h),
                            ),
                          ),
                        _BigChoice(
                          label: l.noReminder,
                          selected: _reminderHour == null,
                          onTap: () => setState(() => _reminderHour = null),
                        ),
                      ],
                    ),
                  },
                ),
              ),
              if (_step == 2 || _step == 3)
                TextButton(
                  onPressed: () {
                    if (_step == 2) _names.clear();
                    if (_step == 3) _reminderHour = null;
                    if (_step < 3) {
                      setState(() => _step++);
                    } else {
                      _finish();
                    }
                  },
                  child: Text(l.skip, style: const TextStyle(fontSize: 18)),
                ),
              FilledButton(
                onPressed: () {
                  if (_step < 3) {
                    setState(() => _step++);
                  } else {
                    _finish();
                  }
                },
                child: Text(
                  _step < 3 ? l.next : l.letsGo,
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BigChoice extends StatelessWidget {
  const _BigChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? theme.colorScheme.primaryContainer
          : theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (selected) const Icon(Icons.check_circle, size: 30),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Home: cleanliness ring + one huge Start + Guests + streak/points only.
// ---------------------------------------------------------------------------
class HomeTab extends ConsumerStatefulWidget {
  const HomeTab({super.key, required this.rooms, required this.data});
  final List<Room> rooms;
  final RotationData data;
  @override
  ConsumerState<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends ConsumerState<HomeTab> {
  late int _budget = widget.data.dailyMinutes;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final theme = Theme.of(context);
    final today = dayNumber(DateTime.now());
    final allowed = ref.watch(allowedRoomsProvider);
    final allowedIds = allowed.map((r) => r.id).toSet();
    final clean = homeCleanliness(
      widget.data,
      widget.rooms,
      today,
      allowedIds: allowedIds.isEmpty ? null : allowedIds,
    );
    final pct = (clean * 100).round();
    final pick = pickNextTask(
      rooms: allowed,
      data: widget.data,
      today: today,
      budgetMinutes: _budget,
    );
    final turn = turnToday(widget.data, today);
    // First locked room, for a visible rewarded entry before free runs out.
    final locked = widget.rooms
        .where((r) => r.routine && !zoneUnlocked(ref, widget.rooms, r))
        .firstOrNull;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        children: [
          Center(
            child: SizedBox(
              width: 210,
              height: 210,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 210,
                    height: 210,
                    child: CircularProgressIndicator(
                      value: clean,
                      strokeWidth: 18,
                      backgroundColor: theme.colorScheme.surfaceContainerHigh,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${context.num(pct)}%',
                        style: const TextStyle(
                          fontSize: 52,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Icon(Icons.home, size: 30),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            l.homeClean(context.num(pct)),
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium
                ?.copyWith(fontSize: 30, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            children: [
              Chip(
                avatar: const Icon(Icons.local_fire_department, size: 20),
                label: Text(
                  l.streakDays(context.num(widget.data.streak)),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              Chip(
                avatar: const Icon(Icons.stars, size: 20),
                label: Text(
                  l.pointsLabel(context.num(totalPoints(widget.data))),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              if (turn != null)
                Chip(
                  avatar: const Icon(Icons.person, size: 20),
                  label: Text(
                    l.todayTurn(turn),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 26),
          Text(
            l.chooseMinutes,
            style: theme.textTheme.titleLarge
                ?.copyWith(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final m in [5, 15, 30])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(
                        m == 5 ? l.min5 : m == 15 ? l.min15 : l.min30,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      selected: _budget == m,
                      onSelected: (_) => setState(() => _budget = m),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          if (pick == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    const Icon(Icons.celebration, size: 44),
                    const SizedBox(height: 10),
                    Text(
                      l.allClean,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      l.allCleanBody,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18),
                    ),
                  ],
                ),
              ),
            )
          else
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => TaskPage(pick: pick, budget: _budget),
                ),
              ),
              icon: const Icon(Icons.play_arrow, size: 32),
              label: Text(
                l.startNowBig,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(76),
              ),
            ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => GuestPage(rooms: widget.rooms),
              ),
            ),
            icon: const Icon(Icons.people, size: 28),
            label: Text(
              l.guestsComing,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(68),
            ),
          ),
          if (locked != null && !ref.watch(proActiveProvider)) ...[
            const SizedBox(height: 14),
            Card(
              child: ListTile(
                leading: const Icon(Icons.play_circle_outline, size: 32),
                // The room on one line and the offer on the next, with the verb
                // in it: a dash chain of three labels asks the reader to
                // assemble the offer, and this card's whole job is to be pressed.
                title: Text(
                  locked.label(arabic(context)),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  l.watchToOpen,
                  style: const TextStyle(fontSize: 16),
                ),
                onTap: () => watchRewardedFor(context, ref, locked.id),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// One task, big timer, Done / Skip / Later, short celebration.
// ---------------------------------------------------------------------------
class TaskPage extends ConsumerStatefulWidget {
  const TaskPage({
    super.key,
    required this.pick,
    required this.budget,
    this.guestQueue,
    this.guestIndex = 0,
  });
  final PickedTask pick;
  final int budget;
  final List<PickedTask>? guestQueue;
  final int guestIndex;
  @override
  ConsumerState<TaskPage> createState() => _TaskPageState();
}

class _TaskPageState extends ConsumerState<TaskPage> {
  late int _secondsLeft = widget.pick.task.minutes * 60;
  Timer? _timer;
  bool _running = false;
  bool _celebrating = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _toggleTimer() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_secondsLeft > 0) {
          _secondsLeft--;
        } else {
          _timer?.cancel();
          _running = false;
        }
      });
    });
  }

  String get _clock {
    final m = _secondsLeft ~/ 60;
    final s = _secondsLeft % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Future<void> _done() async {
    _timer?.cancel();
    final data = ref.read(rotationProvider).requireValue;
    final today = dayNumber(DateTime.now());
    final member = turnToday(data, today) ?? '';
    await ref
        .read(rotationProvider.notifier)
        .completeTask(widget.pick.room, widget.pick.task, member);
    if (!mounted) return;
    setState(() => _celebrating = true);
    // Paywall once, only after first real value.
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 600), () async {
        if (mounted) await ref.read(purchaseIntroProvider).finish(context);
      }),
    );
  }

  Future<void> _skip() async {
    await ref.read(rotationProvider.notifier).skipTask(widget.pick.task.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final ar = arabic(context);
    final theme = Theme.of(context);
    final task = widget.pick.task;
    final data = ref.watch(rotationProvider).asData?.value;
    final rooms = ref.watch(catalogProvider).asData?.value ?? const <Room>[];
    final today = dayNumber(DateTime.now());
    final pct = data == null
        ? 0
        : (homeCleanliness(data, rooms, today) * 100).round();

    if (_celebrating) {
      final isGuest = widget.guestQueue != null;
      final hasNextGuest =
          isGuest && widget.guestIndex + 1 < widget.guestQueue!.length;
      return Scaffold(
        bottomNavigationBar: const SafeArea(
          top: false,
          child: BannerAdBar(),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 48,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.celebration, size: 84),
                const SizedBox(height: 20),
                Text(
                  l.celebrate(context.num(task.points)),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isGuest && !hasNextGuest
                      ? l.guestReady
                      : l.homeNowClean(context.num(pct)),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 36),
                if (hasNextGuest)
                  FilledButton(
                    onPressed: () {
                      final next = widget.guestQueue![widget.guestIndex + 1];
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
                          builder: (_) => TaskPage(
                            pick: next,
                            budget: widget.budget,
                            guestQueue: widget.guestQueue,
                            guestIndex: widget.guestIndex + 1,
                          ),
                        ),
                      );
                    },
                    child: Text(
                      l.nextTask,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  )
                else
                  FilledButton(
                    onPressed: () {
                      // Navigation never waits on an ad. The celebration closes
                      // now and the interstitial, if one is going to show, is
                      // fired without this route waiting on it: awaiting it is
                      // what left the finish button doing nothing at all.
                      Navigator.of(context).pop();
                      unawaited(FullScreenAds.maybeShowInterstitial());
                    },
                    child: Text(
                      l.finishDay,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                if (!isGuest) ...[
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () {
                      final allowed = ref.read(allowedRoomsProvider);
                      final next = data == null
                          ? null
                          : pickNextTask(
                              rooms: allowed,
                              data: data,
                              today: today,
                              budgetMinutes: widget.budget,
                            );
                      if (next == null) {
                        Navigator.of(context).pop();
                      } else {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                TaskPage(pick: next, budget: widget.budget),
                          ),
                        );
                      }
                    },
                    child: Text(
                      l.nextTask,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final effort = task.effort == 1
        ? l.effortLight
        : task.effort == 2
            ? l.effortMedium
            : l.effortHeavy;
    // Actions and banner are pinned in the bottom bar and the task itself
    // scrolls: a long task title or a large font can never push the Done /
    // Skip / Later buttons below the screen edge (the clipped empty frame
    // under Done in 1.1.0+4). The banner sits fully above the system
    // navigation area and collapses to nothing until an ad loads.
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.pick.room.label(ar)),
        leading: const BackButton(),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BannerAdBar(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton.icon(
                    onPressed: _done,
                    icon: const Icon(Icons.check, size: 30),
                    label: Text(
                      l.taskDone,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(64),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _skip,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          child: Text(
                            l.taskSkip,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          child: Text(
                            l.taskLater,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 32,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.guestQueue != null) ...[
                    Text(
                      l.guestProgress(
                        context.num(widget.guestIndex + 1),
                        context.num(widget.guestQueue!.length),
                      ),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  Icon(roomIcon(widget.pick.room.icon), size: 64),
                  const SizedBox(height: 18),
                  Text(
                    task.label(ar),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${minutesLabel(context, task.minutes)} · $effort · ${l.pointsLabel(context.num(task.points))}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Center(
                    child: InkWell(
                      onTap: _toggleTimer,
                      borderRadius: BorderRadius.circular(100),
                      child: Container(
                        width: 190,
                        height: 190,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: theme.colorScheme.primaryContainer,
                        ),
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _clock,
                              style: const TextStyle(
                                fontSize: 48,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Icon(
                              _running ? Icons.pause : Icons.play_arrow,
                              size: 36,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Guests: when -> focused plan task by task -> home ready.
// ---------------------------------------------------------------------------
class GuestPage extends ConsumerWidget {
  const GuestPage({super.key, required this.rooms});
  final List<Room> rooms;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final rotation = ref.watch(rotationProvider);
    // This page can be built before the rotation has loaded: a deep link, a
    // notification that opens a route, or route restoration reaches it without
    // the shell having rendered first. Shell guards the same provider; this
    // page asserted instead, and requireValue on an AsyncLoading throws.
    if (rotation.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!rotation.hasValue) {
      return Scaffold(
        appBar: AppBar(title: Text(l.guestTitle)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(l.loadProblem, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final data = rotation.requireValue;
    final plan = guestPlan(rooms, data);
    // Free tier: first two guest packs; the kitchen pack needs Pro/rewarded.
    final freePlan = plan
        .where((p) => zoneUnlocked(ref, rooms, p.room))
        .toList();
    final hasLocked = freePlan.length < plan.length;
    // Choices scroll in the body; actions and banner are pinned at the
    // bottom, so nothing is clipped and no empty band is reserved.
    return Scaffold(
      appBar: AppBar(title: Text(l.guestTitle)),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BannerAdBar(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (plan.isEmpty)
                    Text(
                      l.guestReady,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    )
                  else
                    FilledButton(
                      onPressed: () {
                        final queue = freePlan.isEmpty ? plan : freePlan;
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute<void>(
                            builder: (_) => TaskPage(
                              pick: queue.first,
                              budget: 30,
                              guestQueue: queue,
                            ),
                          ),
                        );
                      },
                      child: Text(
                        l.guestStart,
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  if (hasLocked && !ref.watch(proActiveProvider)) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final kitchen = rooms
                            .where((r) => r.id == 'guest_kitchen')
                            .firstOrNull;
                        if (kitchen != null) {
                          await watchRewardedFor(context, ref, kitchen.id);
                        }
                      },
                      icon: const Icon(Icons.play_circle_outline),
                      label: Text(l.watchToOpen),
                    ),
                    TextButton(
                      onPressed: () => openProOffer(context, ref),
                      child: Text(l.openWithPro),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              l.guestWhen,
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 24),
            _BigChoice(label: l.guestInHour, selected: true, onTap: () {}),
            const SizedBox(height: 14),
            _BigChoice(label: l.guestTomorrow, selected: false, onTap: () {}),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Rooms: colored dirtiness bars, locked + rewarded entry, packs.
// ---------------------------------------------------------------------------
class RoomsTab extends ConsumerWidget {
  const RoomsTab({super.key, required this.rooms, required this.data});
  final List<Room> rooms;
  final RotationData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final ar = arabic(context);
    final today = dayNumber(DateTime.now());
    final routine = rooms.where((r) => r.routine).toList();
    final packs = rooms.where((r) => !r.routine).toList();
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        children: [
          Text(
            l.roomsTitle,
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 18),
          for (final (index, room) in routine.indexed) ...[
            _RoomCard(room: room, data: data, today: today, rooms: rooms),
            const SizedBox(height: 12),
            // Native ad inside the natural rooms list, labelled as an ad.
            // Collapses to nothing until a creative loads; Pro sees none.
            if (index == 3 && !ref.watch(proActiveProvider))
              const NativeAdCard(),
          ],
          const SizedBox(height: 12),
          Text(
            l.packsTitle,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          for (final pack in packs) ...[
            Builder(
              builder: (context) {
                final unlocked = zoneUnlocked(ref, rooms, pack);
                final done = data.packs[pack.id]?.length ?? 0;
                return Card(
                  child: ListTile(
                    leading: Icon(roomIcon(pack.icon), size: 30),
                    title: Text(
                      pack.label(ar),
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      unlocked
                          ? l.progress(
                              context.num(done),
                              context.num(pack.tasks.length),
                            )
                          : l.lockedRoom,
                      style: const TextStyle(fontSize: 16),
                    ),
                    trailing: unlocked
                        ? forwardChevron(context)
                        : const Icon(Icons.lock_outline),
                    onTap: () async {
                      if (unlocked) {
                        final queue = pack.tasks
                            .where(
                              (t) =>
                                  !(data.packs[pack.id]?.contains(t.id) ??
                                      false),
                            )
                            .map((t) => PickedTask(pack, t))
                            .toList();
                        if (queue.isNotEmpty && context.mounted) {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => TaskPage(
                                pick: queue.first,
                                budget: 30,
                                guestQueue: queue,
                              ),
                            ),
                          );
                        }
                      } else {
                        await openProOffer(context, ref, zoneId: pack.id);
                      }
                    },
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _RoomCard extends ConsumerWidget {
  const _RoomCard({
    required this.room,
    required this.data,
    required this.today,
    required this.rooms,
  });
  final Room room;
  final RotationData data;
  final int today;
  final List<Room> rooms;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final ar = arabic(context);
    final unlocked = zoneUnlocked(ref, rooms, room);
    final clean = roomCleanliness(data, room, today);
    final pct = (clean * 100).round();
    final color = clean >= 0.75
        ? Colors.green
        : clean >= 0.45
            ? Colors.amber.shade700
            : Colors.red.shade600;
    final enabled = !data.disabled.contains(room.id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(roomIcon(room.icon), size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    room.label(ar),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (!unlocked)
                  const Icon(Icons.lock_outline)
                else
                  Switch(
                    value: enabled,
                    onChanged: (v) =>
                        ref.read(rotationProvider.notifier).setRoom(room.id, v),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: clean,
                minHeight: 14,
                color: color,
                backgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHigh,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l.cleanPct(context.num(pct)),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            if (!unlocked) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => watchRewardedFor(context, ref, room.id),
                      icon: const Icon(Icons.play_circle_outline),
                      label: Text(l.watchToOpen),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () =>
                          openProOffer(context, ref, zoneId: room.id),
                      child: Text(l.openWithPro),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Family: weekly race, today's turn, share today's plan. Local only.
// ---------------------------------------------------------------------------
class FamilyTab extends ConsumerWidget {
  const FamilyTab({super.key, required this.rooms, required this.data});
  final List<Room> rooms;
  final RotationData data;

  Future<void> _nameDialog(
    BuildContext context,
    WidgetRef ref, {
    String? existing,
  }) async {
    final l = context.l;
    // Free: 2 members. More members are part of Pro.
    if (existing == null &&
        data.members.length >= 2 &&
        !ref.read(proActiveProvider)) {
      await openProOffer(context, ref);
      return;
    }
    final controller = TextEditingController(text: existing ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          existing == null ? l.addMemberBig : l.editMember,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            hintText: l.memberNameHint,
            labelText: l.memberName,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.cancel, style: const TextStyle(fontSize: 19)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(
              existing == null ? l.addMemberBig : l.saveName,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    if (existing == null) {
      await ref.read(rotationProvider.notifier).addMember(name);
    } else {
      await ref.read(rotationProvider.notifier).renameMember(existing, name);
    }
  }

  Future<void> _deleteDialog(
    BuildContext context,
    WidgetRef ref,
    String member,
  ) async {
    final l = context.l;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          l.deleteMemberTitle(member),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        content: Text(
          l.deleteMemberBody,
          style: const TextStyle(fontSize: 19, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel, style: const TextStyle(fontSize: 19)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              l.deleteMember,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (sure == true) {
      await ref.read(rotationProvider.notifier).removeMember(member);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final ar = arabic(context);
    final theme = Theme.of(context);
    final today = dayNumber(DateTime.now());
    final points = weeklyPoints(data, today);
    final sorted = [...data.members]
      ..sort((a, b) => (points[b] ?? 0).compareTo(points[a] ?? 0));
    final turn = turnToday(data, today);
    final tomorrow = turnTomorrow(data, today);
    final allowed = ref.watch(allowedRoomsProvider);
    final pick = pickNextTask(
      rooms: allowed,
      data: data,
      today: today,
      budgetMinutes: data.dailyMinutes,
    );
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        children: [
          Text(
            l.familyTitle,
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          // First-visit explanation in three short sentences, always here
          // so a new visitor understands the idea without guessing.
          Card(
            color: theme.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                l.familyIntro,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  height: 1.55,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Today's turn, big and explained, with a clear swap button.
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    turn == null ? l.familyTurnSolo : l.todayTurn(turn),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (turn != null && tomorrow != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      l.familyTurnHint(tomorrow),
                      style: const TextStyle(fontSize: 18, height: 1.45),
                    ),
                  ],
                  if (data.members.length >= 2) ...[
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: () =>
                          ref.read(rotationProvider.notifier).swapTurn(),
                      icon: const Icon(Icons.swap_horiz, size: 28),
                      label: Text(
                        l.familySwapTurn,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(60),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            l.familyMembersTitle,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            l.weeklyRace,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          for (final (i, member) in sorted.indexed) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          child: Text(
                            context.num(i + 1),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            member,
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          l.pointsLabel(context.num(points[member] ?? 0)),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                _nameDialog(context, ref, existing: member),
                            icon: const Icon(Icons.edit_outlined),
                            label: Text(
                              l.editMember,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                _deleteDialog(context, ref, member),
                            icon: const Icon(Icons.delete_outline),
                            label: Text(
                              l.deleteMember,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 6),
          FilledButton.icon(
            onPressed: () => _nameDialog(context, ref),
            icon: const Icon(Icons.person_add_outlined, size: 30),
            label: Text(
              l.addMemberBig,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(68),
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: pick == null
                ? null
                : () {
                    final box = context.findRenderObject() as RenderBox?;
                    final origin = box == null
                        ? null
                        : box.localToGlobal(Offset.zero) & box.size;
                    SharePlus.instance.share(
                      ShareParams(
                        text: l.sharePlanText(
                          pick.task.label(ar),
                          pick.room.label(ar),
                          context.num(pick.task.minutes),
                        ),
                        sharePositionOrigin: origin,
                      ),
                    );
                  },
            icon: const Icon(Icons.share_outlined),
            label: Text(
              l.sharePlan,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          if (!ref.watch(proActiveProvider)) ...[
            const SizedBox(height: 14),
            Card(
              child: ListTile(
                leading: const Icon(Icons.bar_chart_outlined),
                title: Text(l.statsPro),
                trailing: const Icon(Icons.lock_outline),
                onTap: () => openProOffer(context, ref),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Settings: full RoidNet standard order. RoidNet branding lives ONLY in the
// developer card at the bottom.
// ---------------------------------------------------------------------------
class SettingsTab extends ConsumerStatefulWidget {
  const SettingsTab({super.key});
  @override
  ConsumerState<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends ConsumerState<SettingsTab> {
  int _versionTaps = 0;
  bool _privacyOptions = false;

  @override
  void initState() {
    super.initState();
    AdsInit.privacyOptionsRequired().then((v) {
      if (mounted) setState(() => _privacyOptions = v);
    });
  }

  Future<void> _open(Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l.cannotOpen)));
    }
  }

  Widget _tile(
    IconData icon,
    String title, {
    String? subtitle,
    VoidCallback? onTap,
  }) {
    return ListTile(
      leading: Icon(icon, size: 28),
      title: Text(
        title,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
      ),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: const TextStyle(fontSize: 16)),
      trailing: onTap == null ? null : forwardChevron(context),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final ar = arabic(context);
    final pro = ref.watch(proActiveProvider);
    final data = ref.watch(rotationProvider).asData?.value;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        children: [
          Text(
            l.settings,
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 20),
          Text(
            l.language,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            children: [
              for (final item in [('ar', l.arabic), ('en', l.english)])
                ChoiceChip(
                  label: Text(
                    item.$2,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  selected: ref.watch(languageProvider) == item.$1,
                  onSelected: (_) =>
                      ref.read(languageProvider.notifier).select(item.$1),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            l.appearance,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            children: [
              for (final item in [
                ('system', l.appearanceSystem),
                ('light', l.appearanceLight),
                ('dark', l.appearanceDark),
              ])
                ChoiceChip(
                  label: Text(
                    item.$2,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  selected: ref.watch(appearanceProvider) == item.$1,
                  onSelected: (_) =>
                      ref.read(appearanceProvider.notifier).select(item.$1),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                _tile(
                  Icons.workspace_premium_outlined,
                  pro ? l.proStatus : l.proUpgrade,
                  onTap: pro ? null : () => openProOffer(context, ref),
                ),
                _tile(Icons.restore, l.restorePurchases, onTap: () async {
                  final ok = await ProStore.instance.restore();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok ? l.proStatus : l.restoreNone),
                    ),
                  );
                }),
                _tile(
                  Icons.notifications_outlined,
                  data?.reminderHour == null
                      ? l.reminderOff
                      : l.reminderAt(
                          '${data!.reminderHour!.toString().padLeft(2, '0')}:'
                          '${(data.reminderMinute ?? 0).toString().padLeft(2, '0')}',
                        ),
                  subtitle: l.change,
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(
                        hour: data?.reminderHour ?? 17,
                        minute: data?.reminderMinute ?? 0,
                      ),
                    );
                    if (picked == null || !context.mounted) return;
                    await ref.read(rotationProvider.notifier).saveProfile(
                      reminderHour: picked.hour,
                      reminderMinute: picked.minute,
                    );
                    final granted = await Reminder.requestPermission();
                    if (granted && context.mounted) {
                      await Reminder.scheduleDaily(
                        hour: picked.hour,
                        minute: picked.minute,
                        title: l.guestsComing,
                        body: l.firstTaskHint,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: [
                _tile(Icons.star_outline, l.rateApp, onTap: () async {
                  try {
                    final review = InAppReview.instance;
                    if (await review.isAvailable()) {
                      await review.requestReview();
                    } else {
                      await review.openStoreListing(
                        appStoreId: AppConfig.appStoreId,
                      );
                    }
                  } catch (_) {
                    await _open(AppConfig.playStore);
                  }
                }),
                // Lightweight feedback (mailto/WhatsApp, no Firebase) so
                // Data Safety does not change. See docs/competitor-study.md.
                _tile(Icons.feedback_outlined, l.feedback, onTap: () async {
                  final uri = Uri(
                    scheme: 'mailto',
                    path: AppConfig.contactEmail,
                    queryParameters: {'subject': l.feedbackSubject},
                  );
                  await _open(uri);
                }),
                _tile(Icons.share_outlined, l.shareApp, onTap: () {
                  final box = context.findRenderObject() as RenderBox?;
                  final origin = box == null
                      ? null
                      : box.localToGlobal(Offset.zero) & box.size;
                  SharePlus.instance.share(
                    ShareParams(
                      text: l.shareAppText(AppConfig.playStore.toString()),
                      sharePositionOrigin: origin,
                    ),
                  );
                }),
                _tile(
                  Icons.apps_outlined,
                  l.ourApps,
                  onTap: () => _open(AppConfig.ourApps),
                ),
                _tile(
                  Icons.chat_outlined,
                  l.whatsappChannel,
                  onTap: () => _open(AppConfig.whatsappChannel),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: [
                _tile(
                  Icons.lock_outline,
                  l.privacy,
                  onTap: () => _open(AppConfig.portfolioPrivacy),
                ),
                _tile(
                  Icons.description_outlined,
                  l.terms,
                  onTap: () => _open(AppConfig.terms),
                ),
                if (_privacyOptions)
                  _tile(
                    Icons.privacy_tip_outlined,
                    l.privacyOptions,
                    onTap: () async {
                      await AdsInit.showPrivacyOptions();
                      final v = await AdsInit.privacyOptionsRequired();
                      if (mounted) setState(() => _privacyOptions = v);
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: _tile(
              Icons.delete_forever_outlined,
              l.resetData,
              onTap: () async {
                final sure = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(ctx.l.resetData),
                    content: Text(ctx.l.resetDataBody),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(ctx.l.cancel),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(ctx.l.resetYes),
                      ),
                    ],
                  ),
                );
                if (sure == true) {
                  await Reminder.cancel();
                  await ref.read(rotationProvider.notifier).resetAll();
                }
              },
            ),
          ),
          const SizedBox(height: 20),
          // Developer card: the ONLY place RoidNet branding appears.
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l.developerCard,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      // One WhatsApp button only: opens a chat to the
                      // owner's Syrian number with the skill's ready
                      // message. No phone number is shown as text.
                      OutlinedButton.icon(
                        onPressed: () => _open(
                          AppConfig.getWhatsappUrl(ar ? 'ar' : 'en'),
                        ),
                        icon: const Icon(Icons.chat_outlined),
                        label: Text(l.whatsapp),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _open(AppConfig.website),
                        icon: const Icon(Icons.language),
                        label: Text(l.website),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FutureBuilder<PackageInfo>(
                    future: _roidnetPackageInfo,
                    builder: (context, snap) {
                      final v = snap.data == null
                          ? ''
                          : '${snap.data!.version}+${snap.data!.buildNumber}';
                      return InkWell(
                        onTap: () {
                          _versionTaps++;
                          if (_versionTaps >= 7) {
                            _versionTaps = 0;
                            AdsInit.openAdInspector();
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            l.versionLabel(v),
                            style: const TextStyle(fontSize: 17),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

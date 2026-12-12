import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'l10n/app_localizations.dart';
import 'rotation.dart';
import 'ui_shared.dart';
import 'pro.dart';

void main() => runApp(const ProviderScope(child: CleaningApp()));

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
                  child: Text(context.l.minutes(min)),
                )
              : OutlinedButton(
                  onPressed: () => context.push('/choose/$min'),
                  child: Text(context.l.minutes(min)),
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
    final rooms = ref.watch(catalogProvider).asData?.value;
    final data = ref.watch(rotationProvider).asData?.value;
    final today = ref.watch(clockProvider)();
    final rotation = rooms == null || data == null
        ? const <Plan>[]
        : recommend(rooms: rooms, data: data, now: today, budget: 40);
    final current = rotation.firstOrNull?.room;
    final next = rotation.skip(1).firstOrNull?.room;
    final eligible = current?.tasks ?? const <Chore>[];
    final day = dayNumber(today);
    final due = current == null
        ? 0
        : eligible
              .where(
                (t) =>
                    data!.last[t.id] == null ||
                    day - data.last[t.id]! >= t.repeatDays,
              )
              .length;
    final finished = current == null
        ? 0
        : eligible.where((t) => data!.last[t.id] == day).length;
    final theme = Theme.of(context);
    return Scaffold(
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
                if (current != null)
                  _RoomPeek(
                    room: current,
                    next: next,
                    finished: finished,
                    due: due,
                  )
                else if (rooms != null && data != null)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(l.caughtUp, style: theme.textTheme.titleMedium),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoomPeek extends StatelessWidget {
  const _RoomPeek({
    required this.room,
    required this.next,
    required this.finished,
    required this.due,
  });
  final Room room;
  final Room? next;
  final int finished, due;
  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.rotationPreview,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(30),
                ),
                padding: const EdgeInsets.all(17),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Stack(
                      alignment: AlignmentDirectional.topEnd,
                      children: [
                        SizedBox(
                          height: 100,
                          width: double.infinity,
                          child: CustomPaint(
                            painter: _RoomIllustration(
                              colors,
                              roomIcon(room.icon),
                              Directionality.of(context),
                            ),
                          ),
                        ),
                        Semantics(
                          label: l.progress(finished, finished + due),
                          child: ExcludeSemantics(
                            child: SizedBox.square(
                              dimension: 69,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox.expand(
                                    child: CircularProgressIndicator(
                                      value: finished / (finished + due),
                                      strokeWidth: 5,
                                      backgroundColor: colors.outlineVariant,
                                      color: colors.primary,
                                    ),
                                  ),
                                  Text(
                                    l.ringProgress(due),
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    Text(
                      room.label(arabic(context)),
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 5),
                    Text(l.dueTasks(due), style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            ),
            if (next != null) ...[
              const SizedBox(width: 11),
              SizedBox(
                width: 92,
                height: 165,
                child: Tooltip(
                  message: next!.label(arabic(context)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(25),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          roomIcon(next!.icon),
                          color: colors.onSecondaryContainer,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l.nextRoom,
                          style: theme.textTheme.labelSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: Text(
                            next!.label(arabic(context)),
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colors.onSecondaryContainer,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _RoomIllustration extends CustomPainter {
  const _RoomIllustration(this.colors, this.icon, this.direction);
  final ColorScheme colors;
  final IconData icon;
  final TextDirection direction;
  @override
  void paint(Canvas canvas, Size size) {
    final x = direction == TextDirection.rtl ? size.width - 56 : 56.0;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, 51), width: 104, height: 85),
      Paint()..color = colors.tertiaryContainer,
    );
    canvas.drawCircle(
      Offset(x - 40, 17),
      5,
      Paint()..color = colors.primary.withValues(alpha: .65),
    );
    canvas.drawCircle(
      Offset(x + 37, 83),
      4,
      Paint()..color = colors.primary.withValues(alpha: .60),
    );
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: 48,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: colors.onTertiaryContainer,
        ),
      ),
      textDirection: direction,
    )..layout();
    tp.paint(canvas, Offset(x - tp.width / 2, 51 - tp.height / 2));
    tp.dispose();
  }

  @override
  bool shouldRepaint(_RoomIllustration oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.icon != icon ||
      oldDelegate.direction != direction;
}

class CleaningChoice extends StatelessWidget {
  const CleaningChoice({super.key, required this.minutes});
  final int minutes;
  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return FocusPage(
      title: l.focusQuestion,
      eyebrow: l.minutes(minutes),
      icon: Icons.cleaning_services_outlined,
      headerActions: [
        IconButton(
          tooltip: l.settings,
          onPressed: () => context.push('/settings'),
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
      children: [
        FilledButton.icon(
          onPressed: () => context.push('/plan/$minutes'),
          icon: const Icon(Icons.repeat),
          label: Text(l.rotation),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => context.push('/packs/$minutes'),
          icon: const Icon(Icons.checklist),
          label: Text(l.packs),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => context.push('/rooms'),
          icon: const Icon(Icons.tune),
          label: Text(l.yourRooms),
        ),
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
  Widget build(BuildContext context) =>
      withRotation(ref, context, (rooms, data) {
        final l = context.l;
        final available = rooms.where((r) => r.routine);
        final enabled = available
            .where((r) => !data.disabled.contains(r.id))
            .length;
        return FocusPage(
          title: l.yourRooms,
          description: l.roomsIntro,
          icon: Icons.tune,
          children: [
            for (final room in available)
              SwitchListTile(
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
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l.storageProblem)),
                            );
                          }
                        } finally {
                          if (mounted) setState(() => saving = false);
                        }
                      },
              ),
          ],
        );
      });
}

class PacksPage extends ConsumerWidget {
  const PacksPage({super.key, required this.minutes});
  final int minutes;
  @override
  Widget build(BuildContext context, WidgetRef ref) => withRotation(
    ref,
    context,
    (rooms, data) {
      final l = context.l;
      return FocusPage(
        title: l.choosePack,
        description: l.packIntro,
        icon: Icons.checklist,
        children: [
          for (final room in rooms.where((r) => !r.routine))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(roomIcon(room.icon)),
              title: Text(room.label(arabic(context))),
              subtitle: Text(
                l.progress(data.packs[room.id]?.length ?? 0, room.tasks.length),
              ),
              onTap: () => context.push('/pack/${room.id}/$minutes'),
              trailing: const Icon(Icons.chevron_right),
            ),
        ],
      );
    },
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
    final count = data.packs[room.id]?.length ?? 0;
    final all = count == room.tasks.length;
    return FocusPage(
      title: room.label(arabic(context)),
      icon: roomIcon(room.icon),
      description: all ? l.packFinished : l.progress(count, room.tasks.length),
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
  Widget build(BuildContext context) =>
      withRotation(ref, context, (rooms, data) {
        final l = context.l;
        final plans = planList ??= recommend(
          rooms: rooms,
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
        return FocusPage(
          title: plan.room.label(arabic(context)),
          icon: roomIcon(plan.room.icon),
          eyebrow: l.roomStep,
          description: l.planDescription(plan.minutes),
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
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l.storageProblem)),
                          );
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
              l.progress(checked.length, plan.tasks.length),
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: checked.length / plan.tasks.length),
            const SizedBox(height: 12),
            for (final t in plan.tasks)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: checked.contains(t.id),
                title: Text(t.label(arabic(context))),
                subtitle: Text(l.minutes(t.minutes)),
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
      ],
      children: const [],
    );
  }
}

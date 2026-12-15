import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ads/fullscreen_ads.dart';
import 'app_config.dart';
import 'iap_config.dart';
import 'rotation.dart';
import 'upgrade/pro_store.dart';
import 'ui_shared.dart';
import 'package:url_launcher/url_launcher.dart';

class StoreBenefit {
  const StoreBenefit({required this.en, required this.ar});
  final String en, ar;
}

class StoreOffer {
  const StoreOffer({
    required this.id,
    required this.price,
    required this.benefits,
    required this.openPurchase,
  });
  final String id, price;
  final List<StoreBenefit> benefits;
  final Future<void> Function() openPurchase;
}

/// What the paid tier actually contains: the numbers are the ones in
/// assets/checklists.json, so the sheet cannot drift from the content.
const _benefits = <StoreBenefit>[
  StoreBenefit(
    en: 'Every room, plus all guest-arrival and move-out plans',
    ar: 'كل الغرف، وكل خطط الضيوف والانتقال',
  ),
  StoreBenefit(
    en: 'Unlimited family members and detailed stats',
    ar: 'أعضاء عائلة بلا حد وإحصاءات مفصلة',
  ),
  StoreBenefit(
    en: 'Remove all ads, and restore on your other devices.',
    ar: 'إزالة كل الإعلانات، مع الاستعادة على أجهزتك الأخرى.',
  ),
];

/// The real store. It answers with a price the store formatted and nothing
/// else: with no SDK key, no product or no network the list stays empty and
/// no paywall can open.
final proOffersProvider = FutureProvider<List<StoreOffer>>((ref) async {
  final store = ProStore.instance;
  await store.start();
  if (!store.configured) return const [];
  final offers = <StoreOffer>[];
  for (final id in IAPConfig.productIds) {
    final price = await store.priceFor(id);
    if (price == null || price.trim().isEmpty) continue;
    offers.add(
      StoreOffer(
        id: id,
        // Store prices can carry Arabic-Indic digits by locale; the
        // app always shows Latin digits.
        price: latinDigits(price),
        benefits: _benefits,
        openPurchase: () async {
          await store.buy(id);
        },
      ),
    );
  }
  return offers;
});

/// Rewarded unlocks: one locked room/checklist for 24 hours per ad.
/// Stored on device as zoneId -> expiry epoch millis.
final rewardedUnlocksProvider =
    NotifierProvider<RewardedUnlocksNotifier, Map<String, int>>(
      RewardedUnlocksNotifier.new,
    );

class RewardedUnlocksNotifier extends Notifier<Map<String, int>> {
  static const _key = 'roidnet.rewarded_unlocks.v1';

  @override
  Map<String, int> build() {
    _restore();
    return const {};
  }

  Future<void> _restore() async {
    try {
      final raw = await SharedPreferencesAsync().getString(_key);
      if (raw == null || raw.isEmpty) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      final map = <String, int>{};
      for (final part in raw.split(',')) {
        final kv = part.split(':');
        if (kv.length != 2) continue;
        final expiry = int.tryParse(kv[1]) ?? 0;
        if (expiry > now) map[kv[0]] = expiry;
      }
      state = map;
    } catch (_) {
      // A broken cache must not unlock anything: fail closed.
    }
  }

  bool isUnlocked(String zoneId) =>
      (state[zoneId] ?? 0) > DateTime.now().millisecondsSinceEpoch;

  Future<void> unlock(String zoneId) async {
    final expiry =
        DateTime.now().add(const Duration(hours: 24)).millisecondsSinceEpoch;
    state = {...state, zoneId: expiry};
    try {
      await SharedPreferencesAsync().setString(
        _key,
        state.entries.map((e) => '${e.key}:${e.value}').join(','),
      );
    } catch (_) {
      // Session unlock still applies even if persistence fails.
    }
  }
}

/// True when the paid tier is active. Screens that hold content back listen to
/// this so a purchase shows up everywhere at once.
bool proActive() => ProStore.instance.pro;

/// The entitlement as a provider, so a purchase rebuilds every screen that
/// reads the rotation instead of waiting for the next launch.
final proActiveProvider = NotifierProvider<ProActiveNotifier, bool>(
  ProActiveNotifier.new,
);

class ProActiveNotifier extends Notifier<bool> {
  @override
  bool build() {
    final store = ProStore.instance;
    void listener() => state = store.pro;
    store.addListener(listener);
    ref.onDispose(() => store.removeListener(listener));
    return store.pro;
  }
}

/// The rooms this install may actually use: the first [IAPConfig.freeRooms] of
/// the rotation for the free app, the whole rotation once paid. This is the
/// gate the planner reads, so a free rotation can never schedule a paid room.
final allowedRoomsProvider = Provider<List<Room>>((ref) {
  final all = ref.watch(catalogProvider).asData?.value ?? const <Room>[];
  if (ref.watch(proActiveProvider)) return all;
  final unlocked = ref.watch(rewardedUnlocksProvider);
  final now = DateTime.now().millisecondsSinceEpoch;
  final routine = all.where((r) => r.routine).toList();
  return [
    for (final (index, room) in routine.indexed)
      if (index < IAPConfig.freeRooms || (unlocked[room.id] ?? 0) > now) room,
  ];
});

/// Opens the paywall for a locked feature. Nothing happens when the store has
/// no price to show, so a build without a store never blocks the free app.
/// Whether a zone (room or checklist) is open for this install: Pro opens
/// everything, the free tier opens the first rooms/checklists, and a
/// rewarded ad opens one more zone for 24 hours. Fail-closed: when
/// RevenueCat is unreachable, paid zones stay locked.
bool zoneUnlocked(WidgetRef ref, List<Room> all, Room zone) {
  if (ref.watch(proActiveProvider)) return true;
  final siblings = all.where((r) => r.routine == zone.routine).toList();
  final index = siblings.indexWhere((r) => r.id == zone.id);
  final free = zone.routine ? IAPConfig.freeRooms : IAPConfig.freePacks;
  if (index >= 0 && index < free) return true;
  return ref.watch(rewardedUnlocksProvider.notifier).isUnlocked(zone.id);
}

Future<void> openProOffer(
  BuildContext context,
  WidgetRef ref, {
  String? zoneId,
}) async {
  final List<StoreOffer> offers =
      ref.read(proOffersProvider).asData?.value ??
      await ref.read(proOffersProvider.future);
  if (!context.mounted) return;
  // Always open: a dead tap when the store has no prices yet (emulator, no
  // Play account) reads as a broken app. The page shows benefits, the
  // unavailable message, rewarded unlock and restore.
  await _openPaywallThenDiscount(context, offers, zoneId: zoneId);
}

/// Muhammad's paywall rule (all apps): the first paywall shows the regular
/// products; closing it immediately shows the discount offer with the real
/// discount products and prices; closing that goes back home. Buying, or
/// unlocking with a rewarded ad, skips the discount page.
Future<void> _openPaywallThenDiscount(
  BuildContext context,
  List<StoreOffer> offers, {
  String? zoneId,
}) async {
  final regular = offers
      .where((o) => !o.id.contains('discount'))
      .toList(growable: false);
  final discounts = offers
      .where((o) => o.id.contains('discount'))
      .toList(growable: false);
  final done = await _openOffer(
    context,
    regular.isEmpty ? offers : regular,
    zoneId: zoneId,
  );
  if (done == true || !context.mounted || proActive()) return;
  // With no store prices at all the discount page still opens (benefits +
  // unavailable message) so the flow is the same everywhere; with prices
  // it carries only the real yearly_discount / lifetime_discount products.
  await _openOffer(context, discounts, zoneId: zoneId, isDiscount: true);
}

StoreOffer? purchasableOffer(List<StoreOffer>? offers) => offers
    ?.where(
      (o) =>
          IAPConfig.productIds.contains(o.id) &&
          o.price.trim().isNotEmpty &&
          o.benefits.isNotEmpty &&
          o.benefits.every(
            (b) =>
                b.en.trim().isNotEmpty &&
                b.ar.trim().isNotEmpty &&
                !RegExp(r'[A-Za-z]').hasMatch(b.ar),
          ),
    )
    .firstOrNull;

final purchaseIntroProvider = Provider<PurchaseIntro>(
  (ref) => PurchaseIntro(
    () => ref.read(proOffersProvider).asData?.value,
    () => ref.read(prefsProvider),
  ),
);

class PurchaseIntro {
  PurchaseIntro(this.offers, this.preferences);
  final List<StoreOffer>? Function() offers;
  final SharedPreferencesAsync Function() preferences;
  static const seenKey = 'roidnet.store_intro_seen.v1';
  bool shownThisSession = false;

  Future<void> finish(BuildContext context) async {
    if (shownThisSession) return;
    if (proActive()) return;
    final offer = purchasableOffer(offers());
    if (offer == null) return;
    try {
      final prefs = preferences();
      if (await prefs.getBool(seenKey) == true ||
          shownThisSession ||
          !context.mounted) {
        return;
      }
      shownThisSession = true;
      await prefs.setBool(seenKey, true);
    } catch (_) {
      // If the one-time state cannot be saved, don't interrupt a free flow.
      return;
    }
    if (!context.mounted) return;
    final all = offers() ?? [offer];
    await _openPaywallThenDiscount(context, all);
  }
}

/// Returns true when the user bought Pro or unlocked with a rewarded ad,
/// so no discount page follows a completed action.
Future<bool?> _openOffer(
  BuildContext context,
  List<StoreOffer> offers, {
  String? zoneId,
  bool isDiscount = false,
}) async {
  ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
  return Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) =>
          _ProPage(offers: offers, zoneId: zoneId, isDiscount: isDiscount),
    ),
  );
}


// Only render this tile after a real paid feature is implemented. Ready access
// continues into the feature; a locked tap opens the full-version route.
class PaidFeatureTile extends ConsumerWidget {
  const PaidFeatureTile({
    super.key,
    required this.title,
    required this.unlocked,
    required this.onOpen,
  });
  final String title;
  final bool unlocked;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (unlocked) return ListTile(title: Text(title), onTap: onOpen);
    final offers = ref.watch(proOffersProvider).asData?.value ?? const [];
    if (offers.isEmpty) return const SizedBox.shrink();
    return ListTile(
      title: Text(title),
      leading: const Icon(Icons.lock_outline),
      onTap: () => _openOffer(context, offers),
    );
  }
}

String planLabel(BuildContext context, String id) {
  final l = context.l;
  return switch (id) {
    'pro_weekly' => l.planWeekly,
    'pro_monthly' => l.planMonthly,
    'pro_yearly' => l.planYearly,
    'pro_yearly_discount' => l.planYearlyDiscount,
    'pro_lifetime' => l.planLifetime,
    'pro_lifetime_discount' => l.planLifetimeDiscount,
    _ => id,
  };
}

bool isSubscription(String id) => !id.contains('lifetime');

class _ProPage extends ConsumerStatefulWidget {
  const _ProPage({
    required this.offers,
    this.zoneId,
    this.isDiscount = false,
  });
  final List<StoreOffer> offers;
  final String? zoneId;
  final bool isDiscount;
  @override
  ConsumerState<_ProPage> createState() => _ProPageState();
}

class _ProPageState extends ConsumerState<_ProPage> {
  bool opening = false;
  String? selectedId;

  @override
  void initState() {
    super.initState();
    selectedId =
        widget.offers
            .where((o) => o.id == IAPConfig.productId)
            .firstOrNull
            ?.id ??
        widget.offers.firstOrNull?.id;
  }

  Future<void> _buy(StoreOffer offer) async {
    setState(() => opening = true);
    try {
      await offer.openPurchase();
      if (mounted && proActive()) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l.proError)));
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  Future<void> _restore() async {
    setState(() => opening = true);
    final ok = await ProStore.instance.restore();
    if (!mounted) return;
    setState(() => opening = false);
    if (ok && proActive()) {
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l.restoreNone)));
    }
  }

  Future<void> _watchRewarded() async {
    final zoneId = widget.zoneId;
    if (zoneId == null) return;
    setState(() => opening = true);
    final outcome = await FullScreenAds.showRewarded();
    if (!mounted) return;
    setState(() => opening = false);
    switch (outcome) {
      case RewardedOutcome.earned:
        await ref.read(rewardedUnlocksProvider.notifier).unlock(zoneId);
        if (mounted) Navigator.of(context).pop(true);
      case RewardedOutcome.dismissed:
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l.rewardedDismissed)));
      case RewardedOutcome.failed:
      case RewardedOutcome.unavailable:
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l.rewardedFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final selected = widget.offers
        .where((o) => o.id == selectedId)
        .firstOrNull;
    return FocusPage(
      title: widget.isDiscount ? l.discountTitle : l.proTitle,
      icon: widget.isDiscount
          ? Icons.local_offer_outlined
          : Icons.workspace_premium_outlined,
      description: widget.isDiscount ? l.discountBody : l.proBilling,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.continueFree),
        ),
      ],
      children: [
        for (final b in (selected?.benefits.isNotEmpty ?? false)
            ? selected!.benefits
            : _benefits)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.check),
            title: Text(ar ? b.ar : b.en),
          ),
        if (widget.offers.isEmpty) ...[
          const SizedBox(height: 12),
          Text(l.proError, style: Theme.of(context).textTheme.bodyLarge),
        ],
        const SizedBox(height: 12),
        RadioGroup<String>(
          groupValue: selectedId,
          onChanged: (v) {
            if (!opening) setState(() => selectedId = v);
          },
          child: Column(
            children: [
              for (final offer in widget.offers)
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: offer.id,
                  title: Text(planLabel(context, offer.id)),
                  subtitle: Text(
                    isSubscription(offer.id) ? l.planAutoRenew : l.planOneTime,
                  ),
                  secondary: Text(
                    offer.price,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: opening || selected == null
              ? null
              : () => _buy(selected),
          child: Text(l.proBuy),
        ),
        if (widget.zoneId != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: opening ? null : _watchRewarded,
            icon: const Icon(Icons.play_circle_outline),
            label: Text(l.watchAdUnlock),
          ),
        ],
        const SizedBox(height: 10),
        TextButton(
          onPressed: opening ? null : _restore,
          child: Text(l.restorePurchases),
        ),
        Wrap(
          spacing: 16,
          children: [
            TextButton(
              onPressed: () =>
                  launchUrl(AppConfig.terms, mode: LaunchMode.externalApplication),
              child: Text(l.terms),
            ),
            TextButton(
              onPressed: () => launchUrl(
                AppConfig.portfolioPrivacy,
                mode: LaunchMode.externalApplication,
              ),
              child: Text(l.privacy),
            ),
          ],
        ),
      ],
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'iap_config.dart';
import 'rotation.dart';
import 'upgrade/pro_store.dart';
import 'ui_shared.dart';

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
    en: 'Every room in the rotation: all 10 rooms and their 103 tasks',
    ar: 'كل غرف الترتيب: الغرف العشر ومهامها الـ١٠٣',
  ),
  StoreBenefit(
    en: 'The six guest-arrival and move-out checklists, 39 more tasks',
    ar: 'قوائم وصول الضيوف والانتقال الست، و٣٩ مهمة أخرى',
  ),
  StoreBenefit(
    en: 'One payment, kept for good. No subscription.',
    ar: 'دفعة واحدة تبقى لك. بلا اشتراك.',
  ),
];

/// The real store. It answers with a price the store formatted and nothing
/// else: with no SDK key, no product or no network the list stays empty and
/// no paywall can open.
final proOffersProvider = FutureProvider<List<StoreOffer>>((ref) async {
  final store = ProStore.instance;
  await store.start();
  if (!store.configured) return const [];
  final price = await store.priceFor(IAPConfig.productId);
  if (price == null || price.trim().isEmpty) return const [];
  return [
    StoreOffer(
      id: IAPConfig.productId,
      price: price,
      benefits: _benefits,
      openPurchase: () async {
        await store.buy(IAPConfig.productId);
      },
    ),
  ];
});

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
  return all.where((r) => r.routine).take(IAPConfig.freeRooms).toList();
});

/// Opens the paywall for a locked feature. Nothing happens when the store has
/// no price to show, so a build without a store never blocks the free app.
Future<void> openProOffer(BuildContext context, WidgetRef ref) async {
  final offer =
      purchasableOffer(ref.read(proOffersProvider).asData?.value) ??
      purchasableOffer(await ref.read(proOffersProvider.future));
  if (offer == null || !context.mounted) return;
  await _openOffer(context, offer);
}

StoreOffer? purchasableOffer(List<StoreOffer>? offers) => offers
    ?.where(
      (o) =>
          o.id == IAPConfig.productId &&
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
    if (context.mounted) await _openOffer(context, offer);
  }
}

Future<void> _openOffer(BuildContext context, StoreOffer offer) async {
  ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
  await Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => _ProPage(offer: offer)));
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
    final offer = purchasableOffer(ref.watch(proOffersProvider).asData?.value);
    if (offer == null) return const SizedBox.shrink();
    return ListTile(
      title: Text(title),
      leading: const Icon(Icons.lock_outline),
      onTap: () => _openOffer(context, offer),
    );
  }
}

class _ProPage extends StatefulWidget {
  const _ProPage({required this.offer});
  final StoreOffer offer;
  @override
  State<_ProPage> createState() => _ProPageState();
}

class _ProPageState extends State<_ProPage> {
  bool opening = false;
  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return FocusPage(
      title: l.proTitle,
      icon: Icons.workspace_premium_outlined,
      description: l.proBilling,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.continueFree),
        ),
      ],
      children: [
        for (final b in widget.offer.benefits)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.check),
            title: Text(ar ? b.ar : b.en),
          ),
        const SizedBox(height: 12),
        Text(widget.offer.price, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: opening
              ? null
              : () async {
                  setState(() => opening = true);
                  try {
                    await widget.offer.openPurchase();
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(l.proError)));
                    }
                  } finally {
                    if (mounted) setState(() => opening = false);
                  }
                },
          child: Text(l.proBuy),
        ),
      ],
    );
  }
}

abstract final class IAPConfig {
  /// Fleet product set, matched in code, Google Play, Apple and RevenueCat.
  /// Prices (USD base, competitor study 2026-12-15): weekly 1.99,
  /// monthly 3.99, yearly 19.99, yearly_discount 12.99,
  /// lifetime 49.99, lifetime_discount 29.99.
  static const productIds = <String>[
    'pro_weekly',
    'pro_monthly',
    'pro_yearly',
    'pro_yearly_discount',
    'pro_lifetime',
    'pro_lifetime_discount',
  ];
  static const productId = 'pro_yearly_discount';
  static const entitlementId = 'pro';

  /// Free tier: about 35% of each section, capped at 100 open items.
  /// Rooms: 4 of 10 routine rooms (46 of 103 tasks). Checklists: 2 of 6
  /// guest/move-out packs (12 of 39 tasks). Total 58 of 142 tasks free.
  /// A rewarded ad unlocks one more room or checklist for 24 hours.
  static const int freeRooms = 4;
  static const int freePacks = 2;
  static const int freeCapPerSection = 100;
}

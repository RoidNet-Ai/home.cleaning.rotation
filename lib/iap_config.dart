abstract final class IAPConfig {
  /// One-time purchase, not a subscription: the competitors in this niche sell
  /// auto-renewing plans and their reviews complain about it.
  static const productId = 'cleaning_plus_lifetime';
  static const entitlementId = 'pro';
  static const cadence = 'lifetime';

  /// Rooms anyone can use without paying. The rest of the rotation is paid.
  static const int freeRooms = 2;
}

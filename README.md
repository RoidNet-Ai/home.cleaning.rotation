# Room-by-Room Cleaning | جدول تنظيف البيت

A local-only RoidNet Flutter app for Android and iOS (`com.roidnet.home.cleaning.rotation`). Choose 10, 20, or 40 minutes and get the next due tasks in one room. Check what you finished; those items move out of the current rotation until due again. Unchecked items remain due. Switch off the rooms you do not have.

The bilingual catalogue has 119 original tasks: 80 in ten household rooms or zones, plus 39 in six guest-arrival or move-out checklists. Checklist progress is separate from the routine. Estimates are planning guides; follow product labels and the lease or landlord's written move-out instructions. App data is local. No sign-in, tracking, ads, or Firebase.

## Verify

Use Flutter 3.50.3 or the fleet-approved newer SDK. Run `flutter pub get`, `flutter analyze`, and `flutter test`. Physical-device smoke tests and native release signing remain separate. No store record is included. The shared RoidNet policy and terms are linked from Settings, alongside the app's specific privacy information and disclaimer.

## Pro preparation

Planned SKU: `home_cleaning_rotation_yearly` (yearly), entitlement `pro`. A Pro link can appear only after the user has finished and saved a cleaning session; the free workflow keeps working. This build includes the paywall UI and an empty-catalog adapter only, so the app hides the Pro link and screen entirely. A verified product with its price and bilingual benefits is required to show either. No live billing, store products, trial, feature limits or promises, payment SDK, or RevenueCat connection are present. Implement the paid benefit, purchase verification/restore, and review native store and privacy configuration before enabling an offer.

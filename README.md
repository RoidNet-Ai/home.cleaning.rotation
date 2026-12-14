# Room-by-Room Cleaning | جدول تنظيف البيت

A local-only RoidNet Flutter app for Android and iOS (`com.roidnet.home.cleaning.rotation`). Choose 10, 20, or 40 minutes and get the next due tasks in one room. Check what you finished; those items move out of the current rotation until due again. Unchecked items remain due. Switch off the rooms you do not have.

Each room row on the home screen says when the room was last touched and what is still due in it, with the week's finished count as a line under the list, so the first screen answers what to clean next rather than only how long you have. A room can be put off with ليس اليوم: it leaves today's rotation and returns tomorrow with every due task it had, because a deferral is not a completion and the history does not pretend otherwise.


Counted nouns use the ICU plural rules rather than arithmetic on the number: ١ دقيقة، ٢ دقيقتان، ٣ دقائق، ١١ دقيقة، ١٠١ دقيقة، ١٠٣ دقائق. Do not hand-roll a remainder check; a remainder of one is not the number one, and a remainder of two is not the dual. Numerals are formatted by the app's own digit helper and passed into the message, because the plural formatter itself renders Latin digits.
The bilingual catalogue has 142 original tasks: 103 across ten household rooms or zones, plus 39 in six guest-arrival or move-out checklists. Room sizes differ (6 to 13 tasks), so the home list shows each room's own backlog, and the chosen time cap selects as many of that room's due tasks as fit. Checklist progress is separate from the routine. Estimates are planning guides; follow product labels and the lease or landlord's written move-out instructions. App data is local. No sign-in, no tracking, no Firebase; the only third-party SDK is a Google AdMob banner.

## Verify

Use Flutter 3.50.3 or the fleet-approved newer SDK. Run `flutter pub get`, `flutter analyze`, and `flutter test`. Physical-device smoke tests and native release signing remain separate. No store record is included. The shared RoidNet policy and terms are linked from Settings, alongside the app's specific privacy information and disclaimer.

## Pro preparation

Planned SKU: `home_cleaning_rotation_yearly` (yearly), entitlement `pro`. The final first-use offer is placed after the completion screen of the first saved cleaning session. A locked premium feature can also open it when tapped. This build includes the offer UI and an empty-catalog adapter only, so the offer and any locked premium tiles stay hidden. A verified product with its price and bilingual benefits is required, and the free workflow remains intact. No live billing, store products, trial, feature limits or promises, payment SDK, or RevenueCat connection are present. Implement the paid benefit, purchase verification/restore, and review native store and privacy configuration before enabling an offer.

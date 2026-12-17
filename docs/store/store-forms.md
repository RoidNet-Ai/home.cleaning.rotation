# Store record: Room-by-Room Cleaning (home.cleaning.rotation)

Updated 2026-12-15. Copy-ready answers for every store field; API-fillable fields are filled by the workflows in this repo and verified by read-back. Listing copy lives in `fastlane/metadata/`.

## Identity
- Package/bundle: `com.roidnet.home.cleaning.rotation`
- Version: 1.0.0+3 (Apple version 1.0, build 3)
- Category: Lifestyle (Play + Apple primary; no Apple secondary)
- Copyright (Apple): `2026 RoidNet`
- Contact: info@roidnet.com · +905510185488 · https://roidnet.com/
- Privacy: https://roidnet.com/links/app-privacy.html
- Terms of Use (EULA): https://roidnet.com/links/app-terms.html
- Apple release type: MANUAL. Availability: all territories.

## Ads and purchases
- Contains ads: yes (Google AdMob banner + rewarded; UMP consent before SDK start; non-personalized where required). Pro removes ads.
- In-app purchases: yes, six products, one Pro entitlement:
  pro_weekly $1.99/week, pro_monthly $3.99/month, pro_yearly $19.99/year,
  pro_yearly_discount $12.99/year, pro_lifetime $49.99, pro_lifetime_discount $29.99 (USD base; stores localize).
- Free tier: 4/10 rooms (46 tasks) + 2/6 checklists (12 tasks) = 58/142 tasks. Rewarded ad opens one more room/checklist for 24 hours.

## Google Play declarations
- Content rating (IARC): all content questions No; digital purchases Yes; contains ads Yes. Expected Everyone.
- Target audience: 18+ / general adult household audience; not directed at children; no Families program.
- Data safety: Advertising ID collected+shared with Google (AdMob) for advertising/marketing, optional where consent applies; approximate location collected+shared with Google for advertising (AdMob); purchase history collected+shared with RevenueCat/Google for app functionality (entitlement). No personal info, messages, photos, files, contacts, health, browsing or precise location. Encrypted in transit: yes. Deletion request: info@roidnet.com; on-device schedule can be cleared in app settings/device storage.
- Ads declaration: contains ads yes. App access: all functionality available without account/login (free tier + rewarded unlock; Pro via store purchase).
- Government/financial/health declarations: none apply.

## Apple declarations
- Age rating: 4+ (all questionnaire items None/No; no unrestricted web access, no UGC).
- App Privacy: Device ID, Advertising Data, Product Interaction, Coarse Location, Performance Data and Other Diagnostic Data collected for third-party advertising + analytics (AdMob); Crash Data for analytics + app functionality; User ID and Purchase History for app functionality (RevenueCat entitlement). Linked to user: No for all. Tracking: No — iOS ads are non-personalised on every request, no ATT prompt, PrivacyInfo.xcprivacy NSPrivacyTracking=false with no tracking domains.
- Content rights: does not use third-party content (original task text).
- Export compliance: no non-exempt encryption (standard HTTPS only).
- Sign-in: none. Demo account: not required.

## Pricing study (2026-12-15)
Direct competitors (US App Store): Sweepy $3.99/mo, $19.99/yr; Tody $9.99/yr solo; Spotless $1.99/mo, $9.99/yr, $49.99 lifetime; Home Routines $1.99/mo, $19.99/yr; FlyLady $1.99/wk, $3.99/mo, $37.99/yr; Nipto $1.99/mo, $12.99/yr. Category yearly ceiling is low; our edge is ready EN/AR content (142 tasks). Adopted best-value set above: yearly matches the $19.99 ceiling, discounted yearly $12.99 is the paywall hero, lifetime matches Spotless $49.99 with a $29.99 discount option. Before: no products existed in Play/Apple/RevenueCat.

# Room-by-Room Cleaning: listing copy, and where every field lives

Written 14 Dec 2026. The copy itself lives in `fastlane/metadata/`, one file per field, and that is the only copy in this repo. This sheet maps each field to its file and records the console answers. If a value here disagrees with a file under `fastlane/metadata/`, the file is right and this sheet is stale.

Default language on both stores: English (United States). Arabic is an additional language with a full listing of its own, not a translation stub.

## Google Play

| Field | Value | Characters |
| --- | --- | --- |
| App name, en-US (limit 30) | `Cleaning Schedule: Room Tasks` | 29 / 30 |
| Short description, en-US (limit 80) | `Cleaning Schedule: choose your time and see which tasks are due in one room.` | 76 / 80 |
| Full description, en-US (limit 4,000) | `fastlane/metadata/android/en-US/full_description.txt` | 3087 / 4,000 |
| App name, ar (limit 30) | `جدول تنظيف البيت غرفة بغرفة` | 27 / 30 |
| Short description, ar (limit 80) | `جدول تنظيف البيت: اختر الوقت المتاح واعرف ما حان موعد تنظيفه في غرفة واحدة.` | 75 / 80 |
| Full description, ar (limit 4,000) | `fastlane/metadata/android/ar/full_description.txt` | 2351 / 4,000 |
| Category | Lifestyle |  |
| Contains ads | yes. Every ad answer on both stores is the ads-on set (see `docs/store/store-forms.md`) |  |
| In-app purchases | **no**. Nothing can be bought in this build. The pro offer UI exists, but its catalogue is empty, so no paywall and no locked tile is ever shown. |  |
| Privacy policy | https://roidnet-ai.github.io/roidnet-dashboard/legal/app-privacy.html |  |
| Terms of use | https://roidnet-ai.github.io/roidnet-dashboard/legal/app-terms.html |  |
| Support email | none: the app shows no email, so the listing carries none |  |

## App Store

| Field | en-US | ar-SA |
| --- | --- | --- |
| Name | `Cleaning Schedule by Room` (25 / 30) | `جدول تنظيف البيت` (16 / 30) |
| Subtitle | `10, 20 or 40 minute tasks` (25 / 30) | `١٠ أو ٢٠ أو ٤٠ دقيقة` (20 / 30) |
| Keywords | `chore list,housework,rotation,home,checklist,weekly,kitchen,bathroom,laundry,tidy` (81 / 100 bytes) | `مهام,المنزل,ترتيب,غرف,مطبخ,حمام,أسبوعي,قائمة,ضيوف` (90 / 100 bytes) |
| Description | `description.txt` (1279 / 4,000) | `description.txt` (1094 / 4,000) |

| App Store record | Value |
| --- | --- |
| Category | Lifestyle |
| Age rating | 4+ |
| Privacy policy URL | https://roidnet-ai.github.io/roidnet-dashboard/legal/app-privacy.html |
| Support URL | https://roidnet.com/ |
| Default language | English (United States) |

## Contact in the listing

- Privacy policy: https://roidnet-ai.github.io/roidnet-dashboard/legal/app-privacy.html (English and Arabic on one page, written for these ten apps).
- Terms of use: https://roidnet-ai.github.io/roidnet-dashboard/legal/app-terms.html (English and Arabic, same page pair).
- Support email: none: this app shows no email address, so none is put in the listing.
- Support URL for the App Store record: https://roidnet.com/ (the company site, which carries the contact address).
- No phone number goes in any listing field. This app shows no phone number at all.

## Claims in this copy, and where each was checked

| Claim | Checked against |
| --- | --- |
| 142 tasks | `assets/checklists.json`: 16 zones, 142 tasks |
| 103 across ten rooms and 39 in six checklists | the same file, split by its `routine` flag |
| 10, 20 or 40 minutes | the three session lengths the home screen offers |

## Language

The UI and the task catalogue are in Arabic and English.

## Ads

The app carries a live Google AdMob banner. The app id and the banner unit are in `lib/ads/ad_config.dart`, and the SDK starts on launch behind Google's UMP consent form. The Play "contains ads" answer and every data-safety and App Privacy answer about the advertising identifier are the ads-on set, recorded in `docs/store/store-forms.md`.

# Competitor study — 1.1.0 rebuild (2026-12-15)

Verdict on 1.0.0+3: weak, no idea, not useful. This study drove the rebuild.

## What competitors do well
- **Tody** — cleaning by need, not calendar: each task has its own interval and
  a visual dueness bar (green→red), so the plan follows how fast things get
  dirty. Free for one person; household sync is paid Premium+.
- **Sweepy** — room cleanliness bars, effort points (1–3 per task), streaks,
  family leaderboard, a schedule that matches the time you have.
- **Nipto** — fair turns that rotate automatically, points scaled by effort, a
  weekly race; kids without phones play as managed members on a parent device.
- **Home Routines / FlyLady style** — gentle daily routines, small steps.

Sources (checked 2026-12-15):
- https://elevenapril.com/blog/tody-alternatives
- https://evenlyathome.com/guides/best-chore-apps-for-couples
- https://www.thebennyapp.com/blog/smart-cleaning-apps
- https://gosu.team/apps/houseful/tody-alternatives
- Pricing already recorded in `docs/store/store-forms.md` (Sweepy $19.99/yr,
  Tody $9.99/yr, Spotless $49.99 lifetime, Nipto $12.99/yr) — our six prices
  (1.99 / 3.99 / 19.99 / 12.99 / 49.99 / 29.99) stay unchanged.

## Our idea (what 1.1.0 ships)
"15 minutes is enough — and guests never surprise you."
Open → pick your time (5/15/30) → ONE task from the dirtiest room with a big
timer → Done → home cleanliness % visibly rises.
- Local engine: per task interval days + minutes + effort/points + last done;
  dirtiness = elapsed ÷ interval; pick the dirtiest task that fits time/energy.
- "Guests are coming" (in an hour / tomorrow): focused entry → living →
  guest bath → kitchen plan, one task at a time, until "your home is ready".
- Family without a backend: local names, today's turn, points + weekly race
  on this device, share today's plan as text via the share sheet.
- Forgiving streak (one frozen day per week), one local daily reminder at the
  user's chosen time. No account, no server, no sync promise.
- Free core loop inside the 35% rule (4 rooms + 2 checklists, rewarded opens
  one more zone for a day). Pro = every room/plan, unlimited members, detailed
  stats, remove all ads.

## Decisions recorded
- Feedback is lightweight mailto/WhatsApp (no Firebase/Firestore), so Data
  Safety / App Privacy do not change.
- Native ads are DEFERRED: they need platform native-ad factories on both
  Android and iOS; iOS factory code cannot be verified without a Mac, and a
  broken factory risks the iOS build. Banner + interstitial + app-open +
  rewarded (all wired, preloaded, capped) ship in 1.1.0; the native unit ids
  stay in AdConfig for a later, verified addition. Not claimed as shipped.
- Unity mediation adapter (`gma_mediation_unity`) is included per ads.md;
  whether Unity is configured as a bidding source in the AdMob dashboard is an
  account-side setting, not something code can prove.

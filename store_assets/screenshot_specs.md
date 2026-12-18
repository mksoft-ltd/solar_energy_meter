# Solar Energy Meter — Screenshot specs

Owner: ui-designer (stage 2), 2026-12-18. Capture: store-publisher via the
integration-test harness with `--dart-define=SCREENSHOT_MODE=true` (debug/profile only;
compiled out of release). Colours and fonts come from `store_assets/BRAND.md`.

**Real captures only.** Never generate, redraw or retouch app UI. OpenArt may only make a
decorative plate behind a capture, and this set does not use one.

## Demo state (already seeded by `lib/core/screenshot/screenshot_mode.dart`)

- Bristol, UK (51.4545, −2.5879), clock frozen-start **21 Jun 2026 11:40 UTC**, sky factor
  94%, phone aimed tilt 34° / facing 172°.
- Panels: **House roof** (10 × 430 W, 35°/180°, active), Garden shed (2 × 200 W),
  Camper van (1 × 175 W).
- Sessions: "South roof, before the new panels" (1 day ago, 45 min), "Shed roof vs. the
  fence corner" (3 days), "Campsite pitch 14" (6 days). Readings: 3.
- Onboarding already done; no permission banners should show. **If any banner (location,
  compass, camera) is visible in a capture, the shot is invalid**: fix the fakes, don't crop.

## Capture settings

- Appearance: **dark** for all six shots (Meter Ink UI on a Meter Ink frame reads as one
  piece). Status bar: 9:41, full battery, no carrier clutter (`xcrun simctl status_bar
  override`, Android demo mode).
- iOS device: iPhone 6.9" simulator (440×956 pt, 3x → **1320×2868** raw). Android: a
  1080×2400-class phone emulator.
- **Full-screen captures, not element crops** (Aug 2026 lesson: an element-framing harness
  silently drops a second element). Each shot names ONE required element; the harness scrolls
  until that element is fully on screen, then captures the whole screen. If the element can't
  be fully visible on the iPhone viewport, re-scope the headline to what is visible. Do not
  reorder the app's screens to suit a shot.
- Wait ≥ 1.5 s on the meter after navigation so the 2 s sky smoothing and the gauge settle.

## Frame (scripted, identical every release)

| | iOS 6.9" | Google Play phone |
|---|---|---|
| Canvas | 1320 × 2868 | 1080 × 1920 |
| Background | flat Meter Ink `#17140F`, plus a soft radial Sun Gold `#FFB21E` glow at 12% opacity centred at top-right (radius 60% of width) | same |
| Headline | Inter Bold 92 px, Daylight `#FFF4E0`, centred, top margin 150 px, max 2 lines | Inter Bold 68 px, top margin 96 px |
| Subheadline | Inter Medium 46 px, Sun Disc `#FFD46B`, 28 px below headline, max 2 lines | Inter Medium 34 px, 20 px below |
| Capture | scaled to 1080 px wide, centred, top at 560 px, 56 px corner radius, bottom bleeds off canvas | scaled to 800 px wide, top at 400 px, 40 px radius, bleeds off |
| Device frame | **none** (no bezels; avoids implying a specific device) | none |
| Hairline | 2 px `#4A3F30` outline around the capture so dark UI separates from the dark ground | same |

Text is rendered in code (Inter from `store_assets/fonts/Inter.ttf`). No currency figures,
no ticks, badges, stars or laurels (§29), no accuracy claims, no country-specific claims.

## The set (same order on both stores, by marketing priority)

| # | Screen + state | Required element (scroll until fully visible) | Headline | Subheadline |
|---|---|---|---|---|
| 1 | **Meter** (`/meter`), Phone (live) · Aim the back, House roof active, list scrolled to top | `_PowerCard`: the gauge with its "≈ … W" readout (semantics label starts "Estimated output") | Your panel's output, estimated live | From the sun's position, your angle and the sky |
| 2 | **Meter**, scrolled so the Panel angle card is in view | `_PlaneCard` ("Panel angle"), showing Tilt / Facing / Off the sun and the alignment hint | Find the best angle | Tilt and turn hints line it up with the sun |
| 3 | **Day forecast** (`/day`), from the meter's "Day forecast" button, today | "Best fixed angle for this day" card, with the power curve above it if it fits | Plan the whole sunny day | Clear-sky curve and the best fixed angle |
| 4 | **Session detail** (`/history/session/demo-s1`), "South roof, before the new panels" | "Estimated power" curve card | Keep a record of each spot | Estimated energy, peak and the power curve |
| 5 | **Panels** (`/panels`), 3 seeded profiles, House roof active | the profile list (all three rows) | Roof, shed or camper van | Save each array, switch in one tap |
| 6 | **How the estimate works** (`/how-it-works`), from the meter's info button, scrolled to top | the first section title | Honest about every number | Shows how each estimate is made, and its limits |

Shot 6 is the honesty shot. It stays in the set because the listing must not imply
measurement-grade accuracy, and this is the screen that says so.

### Copy checks (rerun before every release)

- Headlines ≤ 6 words, one idea each, outcome first. Every figure the screenshots show
  carries "≈" or the word "estimated" in the UI itself.
- Banned words in store art: accurate, precise, exact, measure(s) (as a claim about watts),
  calibrated, professional, lab, guaranteed, save £/$, free, #1, best-selling.
  "Meter" in the app name is the product name, not a claim.
- The same copy ships to every storefront. Nothing in it depends on UK or US law, tariffs or
  grid rules.

## Optional sets

- **iPad:** none. The app is iPhone only (TARGETED_DEVICE_FAMILY = 1).
- **Play 7"/10" tablet:** not needed. Phones only.
- **Light-theme variant:** the same six shots in light appearance on a Paper `#FFFBF4` frame
  (headline Ink Text `#1C1813`, subheadline Amber Ink `#9C4A00`, hairline `#E6DCCB`). Use it
  only if the dark set tests poorly; never mix appearances within one storefront's set.

## Feature graphic (Google Play, 1024 × 500)

`store_assets/feature_graphic/feature_graphic_1024x500.png` is built by
`store_assets/icon/build_icon.py`. It shows the OpenArt background (sun over fields and
rooftops), the app mark, the title "Solar Energy Meter" and the tagline "Estimate the solar
output at any spot and angle". No UI and no device. Key content sits inside the central
safe area; Play may overlay a play button only if a promo video is added (none planned).

## Preview video storyboard (optional, not budgeted)

15–20 s, real screen recording in screenshot mode, no voice:
1. (0–4 s) Meter: the gauge settles on its estimate. Caption: "Your panel's output, estimated live".
2. (4–9 s) Panel angle card: the hint updates as the (faked) aim settles. Caption: "Find the best angle".
3. (9–14 s) Day forecast curve with the "now" marker. Caption: "Plan the whole sunny day".
4. (14–18 s) How the estimate works. Caption: "Honest about every number". End on the app icon over Meter Ink.

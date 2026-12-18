# Solar Energy Meter — Brand

Owner: ui-designer (ship-app stage 2). Created 2026-12-18. This file is the source of
truth for colour, type, icon and store art. Theme tokens live in
`lib/core/theme/app_theme.dart` and must match the hex values here.

## Idea: "Daylight Instrument"

A pocket instrument for reading the sun: a dial and a sun disc on warm meter ink.
Calm, precise and honest. It looks like a well-made light meter, not a sales brochure.

**Distinct from SolarWise** (the studio's live solar *planning calculator*, whose icon is
a bright sky-blue scene with a rayed orange sun, a panel, a rising arrow and a wordmark).
Solar Energy Meter therefore uses:
- **no blue anywhere**: warm near-black ink plus gold;
- **no solar panel, no rays, no arrow, no battery** in the icon or feature graphic;
- one flat geometric mark (a gauge arc around a sun disc) taken from the app's own
  240° power gauge, so the icon is the product's hero element.

## Palette

The app is used **in direct sunlight**. Every foreground colour clears WCAG AA 4.5:1
on the surface it sits on (measured 2026-12-18, including Material's derived
`onSurfaceVariant`, `surfaceContainer` and `secondaryContainer`).

### Brand / dark theme

| Token | Hex | Use | Contrast |
|---|---|---|---|
| Meter Ink | `#17140F` | dark surface, icon ground, store-art ground, adaptive-icon background | — |
| Ink Card | `#25201A` | dark cards | — |
| Sun Gold | `#FFB21E` | dark primary, gauge fill, icon arc | 10.2:1 on ink |
| Sun Disc | `#FFD46B` | icon disc, store subheadlines | 13+:1 on ink |
| Daylight | `#F5EEE3` | dark on-surface text, store headlines (`#FFF4E0` in store art) | 15.9:1 |
| Ink Track | `#4A3F30` | dark gauge track, icon's unlit quarter | decorative |
| Good / Warn | `#5CCB8A` / `#F2C14E` | status icons and text | 9.1 / 10.9:1 |
| Bad (fill) | `#D9483F` | swipe-to-delete fill under a white icon | white 4.2:1 (icon ≥3:1) |
| Error (text) | `#FF8A80` | error text | 8.1:1 |

### Light theme (outdoor default when the phone is in light mode)

| Token | Hex | Use | Contrast |
|---|---|---|---|
| Paper | `#FFFBF4` | light surface | — |
| Paper Card | `#F3ECE0` | light cards | — |
| Amber Ink | `#9C4A00` | light primary, gauge fill, links | 6.0:1 paper, 5.3:1 card; white on it 6.2:1 |
| Ink Text | `#1C1813` | light on-surface | 17:1 |
| Paper Track | `#E6DCCB` | light gauge track | decorative |
| Good / Warn / Bad | `#1E7A46` / `#8A5800` / `#B3261E` | status | 5.2 / 5.9 / 6.3:1 |

The pre-design theme used `#E07B00` as the light primary (2.9:1) and `#E0A100` as warn
(2.2:1). Both fail AA and would wash out in sun; they were replaced.

## Typography

- **In app: platform fonts** (SF Pro on iOS, Roboto on Android). They are the most legible
  faces on each OS in glare, and they add no bundle weight. **Tabular figures are on for
  every text style** (`AppTheme._textTheme`), so the 4 Hz live readouts don't jitter
  sideways as digits change.
- **Store art: Inter** (variable, SIL OFL; `store_assets/fonts/Inter.ttf`). Bold for
  titles and headlines, Medium for taglines and subheadlines. The model never draws text.

## Iconography and shape

- App icon: a 240° gauge arc open at the bottom, three quarters Sun Gold and one quarter Ink
  Track, around a solid Sun Disc, on flat Meter Ink. No rays, no needle, no tick marks.
- In-app icons: Material Symbols outlined (the existing set). Card radius 20, chip radius 12.
- **Store-art bans** (house-facts §29): no tick, badge, seal, rosette, laurel, ribbon or star.
  No third-party logos or trademarks, no device bezels, no fabricated UI. Ticks inside genuine
  app screenshots are fine.

## Tone

Plain, friendly and honest, like a knowledgeable friend with a light meter.
- Lead with what the user finds out ("Find the best angle"), not with the maths.
- **Every number is an estimate.** Never "accurate", "precise", "measures exactly",
  "professional-grade", "calibrated" (as a claim) or "lab". Say "estimate", "about"
  and "≈". Comparing spots, angles and times is the honest promise.
- No savings, payback or currency figures in store art. No "free" (the app is paid).
- No claims that depend on one country's law, grid or tariffs.

## Generated artwork

Generated with the OpenArt CLI 0.1.1 (`~/.local/bin/openart`), account Pro, on 2026-12-18.
Credits: 24000 before, 23840 after, so **160 used** (4 generations × 40). Finished in code
by `store_assets/icon/build_icon.py` (run with `/opt/homebrew/bin/python3.14`: Pillow is not
installed for the default `python3` 3.15).

| Asset | Model | Creation id | Credits | File | Status |
|---|---|---|---|---|---|
| Icon mark v1 | nano-banana-pro (1:1) | `COOnvdWnAfUPjO3xjQnI` | 40 | `icon/openart/V35Vav8OtjKP5MWLWd1X.png` | rejected: thin arc, weak at 48 px |
| **Icon mark v2** | nano-banana-pro (1:1) | `SrEVkMnsEmyxsq5WE6ru` | 40 | `icon/openart/FpjlTHlg8H7iLxunhDXz.png` | **chosen** |
| Feature bg v1 | gpt-image-2 (4:3) | `TzmoINtqKGApG9pNQfjr` | 40 | `feature_graphic/openart/vJ52epbzPVjuDhiAYaoG.png` | rejected: setting sun reads as dusk, not daytime |
| **Feature bg v2** | gpt-image-2 (4:3) | `YuqrfyoFRbOezXKATI3v` | 40 | `feature_graphic/openart/o16Qr5F6OC90CGbkmQLb.png` | **chosen** |

### Full prompts

**Icon v1:**
> App icon artwork, flat vector style. A single symbolic mark centred with generous margins (the mark spans about 60% of the canvas): a thick rounded meter arc sweeping 240 degrees, open at the bottom like a speedometer dial; the first two thirds of the arc is solid warm sun gold #FFB21E and the remaining third is a dim muted brown track #4A3F30; inside the arc, centred, a solid flat round sun disc in pale gold #FFD46B with no rays. Entire background is one perfectly flat solid colour #17140F, edge to edge, no gradient, no vignette, no texture, no border, no rounded tile. Crisp geometric shapes, no shading, no glow, no 3D. No text, no letters, no numbers, no tick marks, no needle, no badges, no stars, no ribbons, no logos, no device frame.

**Icon v2 (chosen):**
> App icon artwork, flat vector style, bold and simple so it reads at very small sizes. One symbolic mark centred with generous margins (the mark spans about 62% of the canvas): a very thick rounded meter arc sweeping 240 degrees, open at the bottom like a gauge dial, stroke width about one eighth of the canvas; the arc runs from its lower-left end clockwise, solid warm sun gold #FFB21E for the first three quarters and dim muted brown #4A3F30 for the last quarter. Centred inside the arc, a large solid flat round sun disc in pale gold #FFD46B with no rays, diameter about 30% of the canvas. Entire background is one perfectly flat solid colour #17140F, edge to edge, no gradient, no vignette, no texture, no border, no rounded tile. Crisp geometric shapes, no shading, no glow, no 3D. No text, no letters, no numbers, no tick marks, no needle, no badges, no stars, no ribbons, no logos, no device frame.

**Feature bg v1:**
> Wide flat vector illustration for an app store banner, calm and premium. A low solid round sun disc in pale gold #FFD46B, with no rays, sits just above a simple horizon on the right third of the frame; below the horizon, gentle layered silhouettes of rolling fields and two or three simple pitched rooftops in deep warm browns #2A231B and #3A3026. The sky is a smooth flat-banded dusk gradient from near-black warm ink #17140F across the whole top half down to warm amber #C9711A and sun gold #FFB21E just at the horizon. The upper half and the left side are calm, empty dark sky with nothing in them. Minimal geometric shapes, no texture, no people. No text, no letters, no numbers, no solar panels, no stars, no birds, no logos, no badges, no device, no user interface.

**Feature bg v2 (chosen):**
> Wide flat vector illustration for an app store banner, calm and premium, late morning light. A solid round sun disc in pale gold #FFD46B with no rays sits high in the right third of the sky. Below, a low horizon across the bottom quarter: gentle layered silhouettes of rolling fields and two or three simple pitched rooftops in deep warm browns #2A231B and #3A3026. The sky is a smooth flat-banded gradient from near-black warm ink #17140F along the top and left down to warm amber #C9711A and sun gold #FFB21E around the sun and near the horizon. The left half of the sky is calm and empty. Minimal geometric shapes, no texture, no people. No text, no letters, no numbers, no solar panels, no stars, no birds, no logos, no badges, no device, no user interface.

### Finishing (build_icon.py)

- Mark keyed off the model's ink (ink noise is ±3 RGB; the dim track sits ~67 RGB from the
  ink, so the alpha ramp is 8→40, not the 24→80 used for higher-contrast marks), then
  re-laid on exact `#17140F`.
- `icon/app_icon_1024.png`: iOS/master, RGB, no alpha, mark at 68% of the canvas.
  `icon/play_icon_512.png`: Play hi-res icon.
- `icon/adaptive_foreground.png`: farthest drawn pixel at radius 0.40 of the canvas, inside
  the 66 dp safe circle (0.449) after flutter_launcher_icons' 16% inset.
  `icon/monochrome.png`: white silhouette, track at 45% alpha so the themed icon still reads
  as a part-filled dial.
- Proofs: `icon/proofs/icon_{180,120,48}.png`, `round_mask_288.png`,
  `round_mask_288_safe_zone.png` (magenta = 66 dp safe circle), `round_mask_48.png`,
  `monochrome_288.png`, `contact_sheet.png` (light and dark grounds).
- `feature_graphic/feature_graphic_1024x500.png`: bg width-fit, 500 px band from 25.5% of
  the height (whole sun disc and rooftops), Meter Ink scrim flat to x=360 then a smoothstep
  fade to x=800. Title "Solar Energy Meter" Inter Bold 58 in `#FFF4E0`, tagline "Estimate
  the solar output / at any spot and angle" Inter Medium 27 in Sun Disc. Worst-case
  contrast on the bare background is 7.4:1 (title) and 10.5:1 (tagline); without the scrim
  they would be 2.6 and 2.2.

### Wiring

`flutter_launcher_icons` config is in `pubspec.yaml` (adaptive background `#17140F`,
foreground and monochrome from `store_assets/icon/`, `remove_alpha_ios: true`). To rerun:

```
/opt/homebrew/bin/python3.14 store_assets/icon/build_icon.py
dart run flutter_launcher_icons
git checkout -- ios/Runner.xcodeproj/project.pbxproj
```

The last step undoes a 0.14.4 bug: the package rewrites the project-level
`ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` to `AppIcon`.

## Screen design notes (applies to every screen)

- **Glare first.** Body text never below `bodySmall`; status always pairs colour with an
  icon and words (location, compass, camera banners), never colour alone.
- **Meter hero:** the 240° gauge (Sun Gold / Amber Ink fill, ghost arc = clear-sky value)
  carries one number, the estimated output with "≈". Supporting stats sit below in cards.
- **Estimates are labelled** wherever a figure appears (the "≈" prefix and the EstimateNote
  widget). Design changes must never remove them.
- **States:** location needed / locating, compass needs calibration, magnetic-north
  fallback, camera off (manual sky), empty History and Panels lists, a deleted session.
  Each uses the NoticeBanner (icon + text + one action) or a centred empty message. The
  app has no network features, so it needs no offline state.
- **Accessibility:** 48 dp touch targets (Material defaults); the gauge exposes a semantics
  label "Estimated output …"; Dynamic Type / font scale respected (no fixed-height text
  boxes in the theme); dark and light both AA.

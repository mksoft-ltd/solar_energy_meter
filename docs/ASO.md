# Solar Energy Meter: ASO and store metadata brief

Stage 5a (growth-monetization), 2026-12-18. The release-manager uses this file to write the
listings. The pricing decision comes from `docs/audits/monetisation.md` and is not reopened here.

Evidence: iTunes Search/Lookup API (country=gb and us) and Google Play GB listing pages
(JSON-LD price and category, install band, ads/IAP markers, "Updated on"). All pulled 2026-12-18.
Own listing check: `lookup?id=6848908797` returns 0 results in GB and US, so the app is not live.
Play `4973277611096602321` is an unpublished stub, created as Paid. Nothing has been sold yet.

---

## 0. Positioning (read first)

**Solar Energy Meter is an on-the-spot meter. SolarWise is a before-you-buy calculator.**

| | Solar Energy Meter (this app) | SolarWise - Solar Calculator (live, id 6761774468) |
|---|---|---|
| Question it answers | "What would a panel here, at this angle, produce **right now**?" | "What system should I buy, and what will it cost and save?" |
| Input | The phone: where it points, how it's tilted, how bright the sky is | Typed inputs: address, roof, bills, plus NASA POWER satellite data |
| Output | Live estimated W and W/m², session Wh, clear-sky day kWh, best fixed angle | System configurations, financial projections |
| Model | Paid £2.99, no IAP | Free + IAP |
| Look | Warm ink and gold gauge, no blue | Sky-blue scene |

Rules that keep the two listings apart:
- This app never uses **calculator**, **savings**, **payback**, **cost**, **bill** or **quote** in its
  title, subtitle, keywords, short description or screenshots. Those words belong to SolarWise's shelf.
  The two apps should not compete for the same search.
- Lead every surface with the verbs **point, aim, compare, estimate** and the noun **live**.
- Cross-promotion ("More from Froggy Eye") is a post-launch in-app link (monetisation audit, decision 3).
  It is not part of the v1 description.

---

## 1. Keyword research

### How the shelves were graded
I pulled page one of each query on both App Store storefronts and on Play GB. A shelf counts as
**winnable** when page one is full of apps with few ratings or apps that do a different job
(the "empty-shelf" test). A query is an **intent trap** when the people searching it want a
different product. Ranking for a trap brings no sales and invites 1-star reviews.

### Head terms

| Query | Store | Page-one holders | Verdict |
|---|---|---|---|
| solar meter / solar energy meter / solar power meter | iOS GB+US | Mostly **inverter-monitoring apps**: mySolarEdge 4,226 (GB) / 18,988 (US), SOLARMAN, SolaXCloud, Octopus, Fronius. One true analogue: VisTech "Solar Meter" (1 GB rating, last updated 2021) | **Brand term, partly a trap.** We will rank because the words are in our name. Many searchers want their own inverter's app, so the title must not be the only thing doing the work |
| solar panel output | iOS GB+US | Sun Hours (29), PV Optimizer (49 GB / 253 US), Solar Energy Forecast (161), Igor Ilijovski apps (16 to 170). No sensor meter | **Primary target. Winnable.** Right intent, weak holders |
| solar panel angle / tilt | iOS GB+US | PV Solar Tilt (16 GB / 170 US), SenserAlign (0 to 5), Daily Angle (0), Sun position and path (702 / 1,843) | **Primary target. Winnable** apart from one mid-size app |
| solar irradiance / irradiance meter | iOS | "solar irradiance": weak solar apps (0 to 161). "irradiance meter": **lux/light-meter apps** (Photone 4,985 US, LM-3000 2,649 US) | "irradiance" as a keyword: **yes**. "Meter" next to it pulls in light-meter apps, so it's a partial trap |
| solar meter / solar irradiance meter | Play GB | Smart Solar Meter (1K+), Sun Irradiance Meter (1K+, ads), Solar Radiation (5K+, ads+IAP), Solar Calibrator (1M+), Solar Spotter (500K+) | Contested by free apps. Play volume for a paid app will be small whatever the copy says (monetisation audit) |
| portable solar panel / balcony solar / campervan solar | iOS GB | "portable": PV Optimizer, Camping Solar (0), Solar Spotter (0). "balcony": Balcony Solar (0), SolarSnap (2). "campervan solar": van-life travel apps plus Solar Spotter (0) and Solar Outlook (0) | **Long-tail, winnable.** Portable, van and balcony panel owners are the users who move panels around, and they get the most from a live meter |
| rv solar | iOS US | Big RV travel apps, plus SunRig (0), OhMyVan (0), Solar Tilt: RV & Off-Grid (1) | **Long-tail, winnable** on US once combined with "panel" or "tilt" |

### Long-tail phrases the metadata is built to cover
Apple combines words across title, subtitle and keywords, so these phrases rank without being written out in full:
solar panel output · solar panel angle · solar panel tilt · solar irradiance · pv output (as separate words) ·
sun angle solar panel · solar power estimate · solar kwh · portable solar panel angle · campervan solar panel ·
caravan solar · balcony solar · rv solar panel tilt · off grid solar · roof solar estimate.

### Words deliberately left out

| Word | Why |
|---|---|
| calculator, savings, cost, payback | SolarWise's territory (section 0) |
| tester, measure, accurate, precise, exact, calibrated, professional, pyranometer | Each implies measurement-grade accuracy. "Pyranometer" in a hidden field would also aim the app at exactly the buyers it says it is not built for |
| lux, light meter | Intent trap: photographers and grow-light owners. Those shelves are held by 2,600 to 5,000-rating apps |
| forecast | Intent trap: "solar forecast" means a cloud/weather forecast (Solar Energy Forecast, Volcast, Sun Hours). Our day view is **clear-sky only**. A weather-forecast promise invites "it was cloudy" 1-star reviews |
| tracker, seeker, surveyor, compass | AR sun-path shelf, led by brands (Sun Seeker, Sun Surveyor, Sun Tracker, Sunlitt). This is a different job |
| shade, horizon | The shade sweep is a "Later" item in the spec, not a built feature |
| free, best, #1 | Paid app, and no superlatives (BRAND.md) |

### Trademarks and other developers' brands: never in our metadata, keywords included
- **Sun-path apps:** Sun Seeker (Ajnaware), Sun Surveyor, Sunlitt, SunCalc, Sun Tracker / SunQuest / SunCast.
- **Solar-tool names that are other developers' brands:** **PVOutput** (pvoutput.org; a "MyPVOutput" app exists, so never write
  "PV Output" as a phrase in the title, subtitle or short description), Solar Spotter (two different developers), Check My Solar,
  **Smart Solar Meter** (Play), SolarMeter / Solar Meter (VisTech), Energy Meter (Heiko Pruessing),
  Solar Calibrator, SolarPowerTester, SolarSnap, RoofSnoop, Volcast.
- **Hardware and inverter brands:** SolarEdge, Enphase, Fronius, SMA, Huawei FusionSolar, SolaX, SOLARMAN, Victron, Renogy,
  EcoFlow, Jackery, Anker SOLIX, Bluetti, Octopus. Describe panels generically ("portable panels", "balcony panels").

### §31 / 4.3(a) collision check on the recommended strings
- **"Solar Energy Meter"** (name, already accepted on both stores): no other app uses this name on iOS GB/US. Nearest neighbours
  are "Energy Meter - Solar PV" (SMA inverter monitor, Heiko Pruessing), "Solar Meter solar power tool" / "SolarMeter sun energy planner"
  (VisTech, last updated 2021) and "Smart Solar Meter" (Play, installer inspection tool). These are generic descriptive words in a
  different order, and each app does a different job. **Risk: low.** To keep it low, **do not** add "Smart", "Solar PV",
  "sun energy" or "power tool" to the name.
- **"Estimate panel output & angle"** (subtitle): the query "estimate panel output" / "panel output estimator" returns only
  unrelated quote and estimate apps plus generic solar apps. **No collision.**
- **Play short description:** generic, descriptive sentence. No brand terms.

---

## 2. Recommended strings (exact)

### App Store, en-GB (primary locale)

| Field | String | Chars |
|---|---|---|
| Name | `Solar Energy Meter` | 18 / 30 |
| Subtitle | `Estimate panel output & angle` | 29 / 30 |
| Keywords | `irradiance,pv,tilt,sun,watt,kwh,power,roof,campervan,caravan,motorhome,balcony,portable,offgrid` | 95 / 100 |
| Promotional text (170, can be changed without review) | `Point your phone the way a panel faces and see what it could produce right now. Compare spots, angles and times of day before you fix a panel in place.` | 151 / 170 |

Why the name has no descriptor: on iOS the subtitle is indexed for search too, so it carries the descriptor at no cost to
the name. A "Name: descriptor" title would dilute the brand term and drift towards the 4.3(a) neighbour pattern above.

Keyword field checks: no spaces after commas; it repeats none of the title or subtitle words (solar, energy, meter, estimate,
panel, output, angle); no plurals of words already present; no brands; no competitor names.

### App Store, en-US (recommended: add it)
The US storefront indexes the **en-US** localisation (plus es-MX), and the UK storefront indexes en-GB. Without en-US, the US
store shows the en-GB fallback and US-only vocabulary (RV) is never indexed. **It earns its keep** for a 2-minute copy job: same
name, subtitle, promo text and description, but a US-tuned keyword field:

| Field | String | Chars |
|---|---|---|
| Name | `Solar Energy Meter` | 18 / 30 |
| Subtitle | `Estimate panel output & angle` | 29 / 30 |
| Keywords | `irradiance,pv,tilt,sun,sunlight,watt,kwh,power,roof,rv,camper,van,balcony,portable,offgrid` | 90 / 100 |

Description en-US: the same text, with US spelling if any British spelling appears (e.g. "colour"). It should be spelling-neutral anyway.

### Google Play, en-GB (default language; no en-US needed)
Play has no keyword field, and a duplicate en-US listing would add nothing.

| Field | String | Chars |
|---|---|---|
| App name | `Solar Energy Meter` | 18 / 30 |
| Short description | `Estimate solar panel output live from the sun, your panel angle and the sky` | 75 / 80 |

Play ranks heavily on the title and the short and full descriptions. The full description (section 4) must therefore use these
phrases naturally, once or twice each and never in lists: solar panel output, irradiance (W/m²), tilt angle, kWh, portable panels,
campervan / RV, balcony panels, off-grid. Do not repeat keywords in blocks: Play's metadata policy treats that as spam.

**Store names diverge? No.** Both stores use the bare `Solar Energy Meter`. I considered a Play-only descriptor
("Solar Energy Meter: PV Output") and rejected it because it collides with the PVOutput brand. Every other 30-character variant
read as keyword stuffing.

---

## 3. Categories and age rating

### App Store
- **Primary: Utilities.** This is where the target shelf lives: VisTech, PV Optimizer, Sun position and path, SolarPowerTester
  and the inverter apps are all in Utilities. It also matches what the app is (a sensor tool).
- **Secondary: Productivity.** Several direct rivals are filed there (PV Solar Tilt, My Solar Panel, VisTech), and it is a safe,
  accurate second home for a planning tool.
- Rejected: **Weather.** Solar forecast apps sit there, and the category implies cloud forecasts this app doesn't make (the day
  view is clear-sky only). The wrong expectation costs ratings. Also rejected: **Education** (students are a secondary audience
  only) and **Navigation** (Sun Seeker's home; a different job).
- SolarWise is filed Utilities + Finance. Sharing Utilities is fine: the keywords keep the two apps apart.

### Google Play
- **Category: Tools.** Every direct Android rival with real reach is filed in Tools (Solar Calibrator 1M+, Sun Irradiance Meter,
  Smart Solar Meter, Solar Spotter, Solar & Sun Position Tracker). Weather (Solar Radiation) has the same expectation problem as on iOS.
- Tags (Play Console "Store settings → Tags", pick the closest available): energy / solar related tools, utilities. Avoid weather tags.

### Age rating expectation
- **iOS: 4+.** Answer "None" to every content descriptor. No user-generated content, no chat, no gambling, no in-app web browsing:
  links open in the external browser (`LaunchMode.externalApplication`, `settings_screen.dart:259`). No medical claims.
- **Play (IARC): Everyone / PEGI 3 / USK 0.** Questionnaire: category "Utility, Productivity, Communication or Other". No violence
  or sexual content. Users do **not** interact. Location is **not** shared with other users. No digital purchases (the app is paid
  upfront, there is no IAP).

---

## 4. Description outline (release-manager writes the final copy)

**Rules:** no price, and never the word "free" (monetisation audit §3). None of these words: accurate, precise, exact,
calibrated, professional, lab, guaranteed, best-selling, #1. Do not say "measure(s)" about watts: say **estimate** or **about**,
and use "≈" where figures appear. "Best fixed angle" is a feature name, not a superlative about the app. Proofread for leaked
AI-conversation lines (house-facts §24). No country-specific claims (tariffs, grants, grid rules). Do not mention SolarWise in v1.

### Benefit order
1. **Hook (first 2 lines, visible before "more"):** point the phone the way a panel faces (or lay it on the panel) and see an
   estimate of what it would produce right now, at this spot and this angle.
   Example: *"Point your phone the way a solar panel faces and Solar Energy Meter estimates what that panel would produce right
   now: here, at this angle, under this sky."*
2. **Find the angle:** how many degrees the panel is off the sun, with a hint to tilt and turn it into line.
3. **Plan the day:** clear-sky power curve and kWh for the day, sunrise and sunset, and the best fixed angle for that day.
4. **Compare spots and keep a record:** record a session at each spot, save one-tap readings with a note, and compare later.
5. **Your own panels:** profiles for each array (roof, shed, camper van) so the estimate uses your panels' rated watts.
6. **Honest-accuracy paragraph** (below, required).
7. **Privacy and permissions paragraph** (below, required).
8. **Who it's for (one line):** homeowners comparing roof faces or garden spots, owners of portable, campervan, caravan, boat or
   balcony panels deciding where to put them, and anyone curious about sun angle and irradiance.

### "What's in it" bullets (each is verified in the code; nothing invented)
- **Live estimate.** Estimated output in watts, irradiance on the panel in W/m², sun elevation and direction, and how much of a
  clear sky's light is reaching the panel. Aim the back of the phone, or lay it flat on the panel.
  (`meter_screen.dart`: "Aim the back" / "Lay on panel", "Off the sun")
- **Angle hints and a day plan.** See how far the panel is off the sun, with tilt and turn hints. The day view shows a clear-sky
  power curve, kWh for the day and the best fixed angle for that day. (`day_forecast_screen.dart:213` "Best fixed angle for this day")
- **Sessions and readings.** Record a session to get estimated energy (Wh), peak, average and a power curve, then save it with a
  note. Or save a one-tap reading of a spot. (`meter_screen.dart:352` "Save reading", `:646` "Start session")
- **Panel profiles.** Rated watts, panel count, temperature coefficient and system losses for each array. Hold the phone on a
  mounted panel to capture its tilt and direction. (`panel_edit_screen.dart:339` "Measure with the phone" captures the angle, not watts)

Optional fifth line, if there is room: settings for a manual location, a manual sky condition, air temperature and ground
reflectance, and an optional way to tune the sky reading in clear sun or against a reference W/m² value. **Do not** call
it "calibrated"; the feature can be named "calibration" in the UI sense only.

**Not to be mentioned (not built):** CSV export, shade or horizon sweep, monthly or annual yield, widgets, Live Activities,
iPad, Android camera sky reading, weather/cloud forecasts.

### Honest-accuracy paragraph (required; keep the meaning, wording may be polished)
> Every number is an estimate. The app combines a standard sun-position and clear-sky model with your phone's motion sensors and
> a brightness reading. A phone is not a pyranometer: its sensors are uncalibrated, they don't see light the way a solar cell does,
> they can be shaded by your hand, and they max out in direct sun. A compass near metal (including a panel frame) can be tens of
> degrees out. Use the readings to compare spots, angles and times of day, not to design or certify a system. The "How the
> estimate works" screen in the app shows each step and its limits.

(The word "pyranometer" is allowed here only as the negative statement. It stays out of every keyword surface.)

### Permissions and privacy paragraph
Store-specific wording, because the sky reading uses different hardware on each platform:
- **Both:** *"Location is used only to work out where the sun is, and approximate location is enough. You can type a location in
  instead. There is no account, no tracking and no ads. Your panels, sessions and readings stay on your phone. Nothing is sent to
  us or anyone else."*
- **iOS only:** *"On iPhone, the camera is used only to read its automatic exposure settings, which show how bright the sky is. No
  photo or video is taken, shown or saved. If you turn camera access off, you can set the sky condition by hand."*
- **Play only:** *"On Android, sky brightness comes from the phone's light sensor. It needs no permission. Phones without a light
  sensor use a sky condition you set by hand."* (Do **not** mention the camera on Play: the Android camera fallback is not built.)
- Do not write "works offline" as a blanket claim. The core function needs no network (the release APK has no INTERNET permission),
  but the review sheet and support links do. "No internet connection needed to use the meter" is accurate.

---

## 5. Screenshot headlines: confirmed

All six headlines in `store_assets/screenshot_specs.md` are **confirmed as written**. They are 6 words or fewer, lead with the
outcome, contain no banned words, show no currency, and make no claim of measurement accuracy. The order is right: the live
estimate (the thing SolarWise cannot do) comes first, and the honesty shot comes last.

| # | Headline | Subheadline | Verdict |
|---|---|---|---|
| 1 | Your panel's output, estimated live | From the sun's position, your angle and the sky | Keep. Its "live" and "estimated" separate it from SolarWise and stay honest |
| 2 | Find the best angle | Tilt and turn hints line it up with the sun | Keep. "Best" refers to the angle, not the app |
| 3 | Plan the whole sunny day | Clear-sky curve and the best fixed angle | Keep. "Sunny" and "clear-sky" set the no-clouds expectation correctly |
| 4 | Keep a record of each spot | Estimated energy, peak and the power curve | Keep |
| 5 | Roof, shed or camper van | Save each array, switch in one tap | Keep. It speaks to the portable and van long tail, which suits the "campervan" and "rv" keywords |
| 6 | Honest about every number | Shows how each estimate is made, and its limits | Keep. It is the listing's proof of the honesty paragraph |

One refinement, for Play only and optional: Play shows the first three shots large in search results on some devices, so shots
1 to 3 have to carry the pitch on their own. They already do. **No change needed.** Use the same set on both stores. The feature
graphic tagline "Estimate the solar output at any spot and angle" is also consistent with these strings.

---

## 6. Pricing (decision already made; see `docs/audits/monetisation.md`)

**Paid upfront £2.99, no IAP, no ads, no tip jar.** The niche's paid band is £1.69 to £4.99, and the closest analogue (VisTech
SolarMeter) is £2.99 on iOS and £4.99 on Play. Expect iOS to carry revenue; Play faces a free, no-ads rival with 1M+ installs.
A later price **decrease** (a launch promotion) is safe on both stores. A Play paid→free switch is irreversible and needs founder
sign-off plus a licensing-based grandfathering mechanism shipped first.

### Exact console entries

**App Store Connect → Pricing and Availability**
- Base country/region: **United Kingdom**. Price: **£2.99** (VAT-inclusive customer price).
  API: `appPriceSchedule` with `baseTerritory = GBR` and the GBR `appPricePoint` whose `customerPrice` = `2.99`.
- Other storefronts: leave Apple's automatic equalisation on. **Read back** the US price (expected **$2.99**) and the eurozone price
  after saving; don't assume them.
- Availability: all countries and regions.
- Family Sharing: automatic for paid apps. Nothing to set (it is an IAP-only toggle).
- In-app purchases: **none**. Do not create any products.

**Google Play Console → Monetise → App pricing** (record is already Paid)
- United Kingdom: **£2.99** buyer price. Console UI fields are tax-inclusive here, so enter £2.99. If set via the API, the input is
  tax-exclusive: **£2.49**. Read back and confirm the UK buyer price shows £2.99.
- United States: set explicitly to **$2.99** (US Play prices exclude sales tax, so the buyer sees $2.99 plus any local tax, the same
  as Apple).
- Eurozone countries: set explicitly to **€2.99** buyer price.
- Every other country: let Play auto-convert from the default.
- Google Play Family Library: **leave enabled**, to match iOS.
- In-app products / subscriptions: **none**.

The description and screenshots must not state a price on either store.

---

## 7. Competitor table

| App (developer) | Store | Price | Reach | Last update | What it does |
|---|---|---|---|---|---|
| SolarPowerTester (文钊 龚, id 6760303235) | iOS US | $4.99 | 0 ratings | 2026-03-12 | **Closest iOS analogue:** camera light reading → panel power. Copy claims "professional" and "measure" (we differ on honesty) |
| Solar Meter solar power tool / SolarMeter (VisTech, id 1047880363; `com.vistechprojects.solarmeter`) | iOS + Play | £2.99 iOS / £4.99 Play | 1 GB, 9 US ratings / 1K+ installs, 100 ratings | iOS 2021-08-22 / Play 2016-07-04 | Location-based solar power and energy estimate for a panel. Abandoned |
| Sun Irradiance Meter (`com.sombitpramanik.sunirreadencemeater`) | Play | Free, ads | 1K+ | 2026-05-22 | **Closest Android analogue:** light sensor lux → W/m² with tilt correction. No panel output, sessions or profiles |
| Solar Radiation / Pro (microsys) | Play | Free + ads + IAP / £1.29 Pro | 5K+ / 5+ | 2026-11-21 | Light-sensor irradiance indices. Calls itself an "accurate measuring tool". Filed under Weather |
| Solar Calibrator: PV Installer (`dev.fawzi.solar`) | Play | Free, no ads, no IAP | 1M+, 1,651 ratings | 2026-11-23 | Installer toolkit: tilt and direction, array and cable sizing, PDF quotes. **The Play ceiling** |
| PV Optimizer & Solar compass (Joao Caetano, id 971828374) | iOS | Free + IAP £0.99 | 49 GB / 253 US ratings | 2022-07-12 | Panel orientation and angle helper. Leads the "solar panel output/angle" shelves on iOS despite being stale |

Name neighbour, not a competitor: **Energy Meter - Solar PV** (Heiko Pruessing, £3.99 iOS). It is a live monitor for SMA inverters on the home network.

**Takeaway:** iOS has no maintained, well-rated sensor meter. The two direct analogues have 0 to 9 ratings, and one has been
abandoned since 2021. The honest, maintained, sensor-plus-model product is the open position. On Play, the sensor-estimator
shelf holds only small free apps with ads, but Solar Calibrator's free 1M+ toolkit caps paid demand.

---

## Hand-off checklist for release-manager
- [ ] Name / subtitle / keywords / promo text above, en-GB **and** en-US on ASC (en-US keywords differ).
- [ ] Play: name + short description above, en-GB only.
- [ ] Description written to the section 4 outline. iOS and Play differ in the sensor/permission sentence. Proofread for banned
      words, price, "free", and leaked AI lines.
- [ ] Categories: iOS Utilities / Productivity. Play Tools.
- [ ] Age rating: iOS 4+. IARC Everyone.
- [ ] Pricing entries per section 6, with read-back of US and EU prices on both stores.

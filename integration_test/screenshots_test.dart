// Store-screenshot journey, in the marketing order of
// store_assets/screenshot_specs.md (01–06). Runs the real app on its own
// SCREENSHOT_MODE seed: Bristol, 21 Jun 2026 11:40 UTC, three panels, three
// sessions, steady fake sensors (aim 34°/172°, sky 94%).
//
// Each shot asserts its required element is fully on screen and that no
// permission/compass banner is showing (the spec makes such a shot invalid),
// so the run doubles as an on-device journey test of the main routes.
//
// Run (full recipe in docs/TEST_PLAN.md):
//   Android:  flutter drive -d <emulator> --driver=test_driver/integration_test.dart \
//               --target=integration_test/screenshots_test.dart \
//               --dart-define=SCREENSHOT_MODE=true
//             -> $SCREENSHOT_OUT (default build/screenshots/<name>.png)
//   iOS sim:  integration_test/capture_ios.sh <udid> [out-dir]
//             (in-app capture can return the launch screen on the simulator,
//             so the test prints a marker per shot and holds the frame while
//             the host runs `xcrun simctl io <udid> screenshot`;
//             --dart-define=HOST_CAPTURE=true)
// Appearance: dark by default (spec); --dart-define=APPEARANCE=light for the
// optional light set.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solar_energy_meter/app/app.dart';
import 'package:solar_energy_meter/app/router.dart';
import 'package:solar_energy_meter/core/screenshot/screenshot_mode.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/shared/widgets/common.dart';

/// Host-side capture (iOS simulator): print a marker and hold the frame.
const bool hostCapture = bool.fromEnvironment('HOST_CAPTURE');
const int holdSeconds = int.fromEnvironment('HOLD_SECONDS', defaultValue: 4);
const String appearance = String.fromEnvironment(
  'APPEARANCE',
  defaultValue: 'dark',
);

/// Marketing order (store_assets/screenshot_specs.md).
const List<String> shotNames = <String>[
  '01_meter',
  '02_angle',
  '03_forecast',
  '04_session',
  '05_panels',
  '06_how_it_works',
];

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late WidgetTester t;
  bool surfaceConverted = false;
  final Set<String> taken = <String>{};

  /// Pumps for a while in real time. Never pumpAndSettle: the meter ticks
  /// four times a second and never goes idle.
  Future<void> idle([int ms = 600]) async {
    final DateTime end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> waitFor(Finder f, {int seconds = 60}) async {
    final DateTime end = DateTime.now().add(Duration(seconds: seconds));
    while (f.evaluate().isEmpty) {
      if (DateTime.now().isAfter(end)) fail('Timed out waiting for $f');
      await t.pump(const Duration(milliseconds: 100));
    }
    await idle(400);
  }

  Rect screen() =>
      Offset.zero & (t.view.physicalSize / t.view.devicePixelRatio);

  /// The required element must be entirely inside the screen (above the
  /// bottom navigation bar when there is one).
  void expectFullyVisible(Finder f, String what) {
    expect(f, findsOneWidget, reason: what);
    Rect area = screen();
    final Finder nav = find.byType(NavigationBar);
    if (nav.evaluate().isNotEmpty) {
      area = Rect.fromLTRB(area.left, area.top, area.right, t.getRect(nav).top);
    }
    final Rect r = t.getRect(f);
    expect(
      area.contains(r.topLeft) &&
          area.contains(r.bottomRight - const Offset(0.5, 0.5)),
      isTrue,
      reason: '$what must be fully visible: $r not inside $area',
    );
  }

  Future<void> shot(String name) async {
    expect(shotNames, contains(name));
    expect(taken, isNot(contains(name)));
    await idle();
    expect(
      find.byType(NoticeBanner),
      findsNothing,
      reason: 'a location/compass/camera banner makes $name invalid (spec)',
    );
    // No capture may name the other platform or its sensor (audit B-1/H-1).
    final String onScreen = t
        .widgetList<Text>(find.byType(Text))
        .map((Text w) => w.data ?? w.textSpan?.toPlainText() ?? '')
        .join('\n');
    final List<Pattern> foreign = Platform.isIOS
        ? <Pattern>[
            'Android',
            'Google',
            RegExp('light sensor', caseSensitive: false),
          ]
        : <Pattern>[
            'iPhone',
            'iOS',
            'Apple',
            RegExp('camera', caseSensitive: false),
          ];
    for (final Pattern p in foreign) {
      expect(
        onScreen.contains(p),
        isFalse,
        reason: '$name shows "$p" on ${Platform.operatingSystem}',
      );
    }
    if (hostCapture) {
      // ignore: avoid_print
      print('SOLAR_SHOT $name');
      await Future<void>.delayed(const Duration(seconds: holdSeconds));
    } else {
      if (Platform.isAndroid && !surfaceConverted) {
        // Once per test only (a second call throws).
        await binding.convertFlutterSurfaceToImage();
        surfaceConverted = true;
        await idle(300);
      }
      await binding.takeScreenshot(name);
    }
    taken.add(name);
  }

  /// Scrolls the first Scrollable until [f] is built and on screen.
  Future<void> scrollTo(Finder f, {Finder? scrollable}) async {
    await t.scrollUntilVisible(
      f,
      200,
      scrollable: scrollable ?? find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await idle(300);
  }

  /// Ensures the whole of [card] is on screen, nudging it fully into view.
  Future<void> bringFullyIntoView(Finder card) async {
    await t.ensureVisible(card);
    await idle(400);
  }

  Future<void> top() async {
    final Finder s = find.byType(Scrollable).first;
    for (int i = 0; i < 10; i++) {
      await t.drag(s, const Offset(0, 600));
      await t.pump(const Duration(milliseconds: 30));
    }
    await idle(400);
  }

  setUp(() => surfaceConverted = false);

  testWidgets('store screenshot journey (01–06)', (WidgetTester tester) async {
    t = tester;
    expect(
      screenshotModeEnabled,
      isTrue,
      reason: 'Run with --dart-define=SCREENSHOT_MODE=true (debug or profile).',
    );
    tester.platformDispatcher.platformBrightnessTestValue =
        appearance == 'light' ? Brightness.light : Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    // Same wiring as main() in screenshot mode, on a clean store.
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    final LocalStore store = LocalStore(prefs);
    final DateTime Function() clock = ScreenshotMode.clock();
    await ScreenshotMode.seed(store, clock());
    final ProviderContainer c = ProviderContainer(
      overrides: <Override>[
        localStoreProvider.overrideWithValue(store),
        ...ScreenshotMode.overrides(clock),
      ],
      retry: (int count, Object error) => null,
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const SolarApp()),
    );
    await waitFor(find.text('ESTIMATED OUTPUT'), seconds: 300);

    // 01 Meter, top: the gauge and its "≈ … kW" readout. The spec asks for
    // ≥ 1.5 s so the 2 s sky smoothing and the gauge settle.
    await top();
    await idle(2500);
    expect(find.text('House roof · 10 × 430 W (4.30 kWp)'), findsOneWidget);
    // The chip the real phone on this platform shows (audit H-1): the
    // label comes from the Meter's own label function, and is pinned here.
    expect(
      ScreenshotMode.liveSkyLabel,
      Platform.isIOS ? 'Camera live' : 'Light sensor live',
    );
    expect(find.text(ScreenshotMode.liveSkyLabel), findsOneWidget);
    expectFullyVisible(
      find.bySemanticsLabel(RegExp('^Estimated output')),
      'the power gauge',
    );
    expect(find.textContaining('≈ '), findsWidgets);
    await shot('01_meter');

    // 02 Meter scrolled so the whole Panel angle card is in view.
    final Finder planeCard = find.ancestor(
      of: find.text('Panel angle'),
      matching: find.byType(Card),
    );
    await scrollTo(find.text('Panel angle'));
    await bringFullyIntoView(planeCard);
    expect(find.text('Aim the back'), findsOneWidget);
    expect(find.textContaining('face the sun'), findsOneWidget);
    expectFullyVisible(planeCard, 'the Panel angle card');
    await shot('02_angle');

    // 03 Day forecast, via the meter's button, best-angle card in view.
    await top();
    await tester.tap(find.text('Day forecast'));
    await waitFor(find.text('Clear-sky day at this angle'));
    final Finder bestCard = find.ancestor(
      of: find.text('Best fixed angle for this day'),
      matching: find.byType(Card),
    );
    await scrollTo(find.text('Best fixed angle for this day'));
    await bringFullyIntoView(bestCard);
    expectFullyVisible(bestCard, 'the best-angle card');
    await shot('03_forecast');

    // 04 Session detail: "South roof, before the new panels".
    c.read(routerProvider).go(Routes.history);
    await waitFor(find.textContaining('South roof, before the new panels'));
    await tester.tap(find.textContaining('South roof, before the new panels'));
    await waitFor(find.text('Estimated power'));
    final Finder curveCard = find.ancestor(
      of: find.text('Estimated power'),
      matching: find.byType(Card),
    );
    await bringFullyIntoView(curveCard);
    expectFullyVisible(curveCard, 'the power curve card');
    await shot('04_session');

    // 05 Panels: all three profiles.
    c.read(routerProvider).go(Routes.panels);
    await waitFor(find.text('Camper van'));
    await top();
    for (final String name in <String>[
      'House roof',
      'Garden shed',
      'Camper van',
    ]) {
      expectFullyVisible(
        find.ancestor(of: find.text(name), matching: find.byType(ListTile)),
        'the $name row',
      );
    }
    await shot('05_panels');

    // 06 How the estimate works, from the meter's info button, at the top.
    c.read(routerProvider).go(Routes.meter);
    await waitFor(find.text('ESTIMATED OUTPUT'));
    await tester.tap(find.byTooltip('How the estimate works'));
    await waitFor(find.text('1. Where is the sun?'));
    await top();
    expectFullyVisible(find.text('1. Where is the sun?'), 'the first section');
    await shot('06_how_it_works');

    expect(taken, hasLength(shotNames.length));
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}

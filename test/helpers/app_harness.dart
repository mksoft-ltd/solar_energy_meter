// Full-app widget harness: the real SolarApp (router, theme, every screen)
// on fake sensors, GPS, clock and store reviewer, at iPhone width.
//
// Text metrics: flutter_test's default font draws every glyph one em wide,
// roughly twice real width, so Row overflows at phone width would be
// artefacts. [loadRealFonts] registers the Roboto that ships with the
// Flutter SDK under the family Material uses, so an overflow reported here
// is a real one. Without FLUTTER_ROOT the tests still run on the test font.
//
// Rules learnt the hard way (see docs/TEST_PLAN.md):
//  - never pumpAndSettle with the meter open: its 4 Hz tick never settles;
//  - always [unmount] at the end of a test that opened a sensor screen, or
//    the meter's periodic timer trips "A Timer is still pending";
//  - prefs writes go through tester.runAsync.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/app/app.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';

import 'fakes.dart';

bool realFontsLoaded = false;

Future<void> loadRealFonts() async {
  final String? root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final String dir = '$root/engine/src/flutter/txt/third_party/fonts';
  const List<String> files = <String>['Roboto-Regular.ttf', 'Roboto-Medium.ttf'];
  if (!files.every((String f) => File('$dir/$f').existsSync())) return;
  final FontLoader roboto = FontLoader('Roboto');
  for (final String f in files) {
    roboto.addFont(
      Future<ByteData>.value(
        ByteData.sublistView(File('$dir/$f').readAsBytesSync()),
      ),
    );
  }
  await roboto.load();
  realFontsLoaded = true;
}

/// A wall clock the test moves by hand.
class TestClock {
  TestClock(this.now);
  DateTime now;
  DateTime call() => now;
}

/// iPhone 15-class width. Height is generous so lazy lists build their
/// lower rows; [phoneScreen] uses the real height for layout checks.
void tallPhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(390 * 3, 1500 * 3);
  addTearDown(tester.view.reset);
}

void phoneScreen(WidgetTester tester, {double width = 390, double height = 844}) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = Size(width * 3, height * 3);
  addTearDown(tester.view.reset);
}

class AppHarness {
  AppHarness({
    required this.store,
    DateTime? start,
    FakeSensors? sensors,
    FakeLocation? location,
    FakeReviewer? reviewer,
    this.offline = false,
  }) : clock = TestClock(start ?? midsummerNoon),
       sensors = sensors ?? FakeSensors(),
       location = location ?? FakeLocation(),
       reviewer = reviewer ?? FakeReviewer() {
    this.location.fix ??= bristol(clock.now);
  }

  final LocalStore store;
  final TestClock clock;
  final FakeSensors sensors;
  final FakeLocation location;
  final FakeReviewer reviewer;
  final bool offline;

  Future<void> writeSettings(WidgetTester tester, AppSettings s) =>
      tester.runAsync(() => store.writeJson(StoreKeys.settings, s.toJson()));

  Future<void> pump(WidgetTester tester, {bool tall = true}) async {
    if (tall) tallPhone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: baseOverrides(
          store: store,
          clock: clock.call,
          sensors: sensors,
          location: location,
          reviewer: reviewer,
          offline: offline,
        ),
        retry: (int count, Object error) => null,
        child: const SolarApp(),
      ),
    );
    await steps(tester, const Duration(seconds: 1));
  }

  /// Advances fake time and the app clock together, in meter ticks.
  Future<void> steps(WidgetTester tester, Duration total) async {
    const Duration tick = Duration(milliseconds: 250);
    for (Duration d = Duration.zero; d < total; d += tick) {
      clock.now = clock.now.add(tick);
      await tester.pump(tick);
    }
  }

  /// Taps and lets the result render (no pumpAndSettle: the meter ticks).
  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await steps(tester, const Duration(milliseconds: 750));
  }

  Future<void> tab(WidgetTester tester, IconData icon) =>
      tap(tester, find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(icon),
      ));
}

/// Disposes the scope (cancels the meter timer and sensor streams).
Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

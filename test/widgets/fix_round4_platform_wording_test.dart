// Store-compliance fix round 4 (docs/audits/store-compliance.md).
//
// B-1 / P-L1: "How the estimate works" named the other platform's sensor on
// both platforms ("The light sensor (Android) or the camera's automatic
// exposure (iPhone)"), which is an Apple 2.3.10 rejection and screenshot 6.
//
// H-1: the screenshot-mode fakes were Android-shaped on every platform, so
// the first iOS screenshot showed "Light sensor live", a chip a real iPhone
// never shows. The fakes must look like the platform they run on, with the
// demo sky factor unchanged.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solar_energy_meter/app/app.dart';
import 'package:solar_energy_meter/core/screenshot/screenshot_mode.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/meter/data/meter_controller.dart';
import 'package:solar_energy_meter/features/meter/domain/meter_engine.dart';
import 'package:solar_energy_meter/features/meter/presentation/meter_screen.dart';
import 'package:solar_energy_meter/features/sensors/data/sensor_source.dart';
import 'package:solar_energy_meter/features/sensors/presentation/sensor_providers.dart';
import 'package:solar_energy_meter/features/sessions/domain/records.dart';
import 'package:solar_energy_meter/features/settings/presentation/how_it_works_screen.dart';
import 'package:solar_energy_meter/features/settings/presentation/settings_screen.dart';
import 'package:solar_energy_meter/features/solar/domain/sky_factor.dart';

import '../helpers/fakes.dart';

/// Every string the screen renders. The viewport is made tall enough that
/// the lazy ListView builds every section, so nothing escapes the check.
Future<String> _howItWorksText(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 12000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: HowItWorksScreen()));
  await tester.pump();
  return tester
      .widgetList<Text>(find.byType(Text))
      .map((Text t) => t.data ?? t.textSpan?.toPlainText() ?? '')
      .join('\n');
}

void main() {
  group('B-1 / P-L1: How the estimate works names only this platform', () {
    testWidgets(
      'iPhone: the camera exposure, never Android or a light sensor',
      (WidgetTester tester) async {
        final String text = await _howItWorksText(tester);
        expect(text, isNot(contains('Android')));
        expect(text.toLowerCase(), isNot(contains('light sensor')));
        expect(text, isNot(contains('Google')));
        expect(text, contains('camera\'s automatic exposure'));
        // The manual fallback still exists on iOS (camera off or refused).
        expect(text, contains('sky condition by hand'));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'Android: the light sensor, never iPhone or the camera',
      (WidgetTester tester) async {
        final String text = await _howItWorksText(tester);
        expect(text, isNot(contains('iPhone')));
        expect(text, isNot(contains('iOS')));
        expect(text, isNot(contains('Apple')));
        expect(text.toLowerCase(), isNot(contains('camera')));
        expect(text, contains('light sensor'));
        expect(text, contains('sky condition by hand'));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  });

  group('H-1: screenshot fakes look like the platform they run on', () {
    final DateTime now = ScreenshotMode.startUtc.toLocal();

    Future<LocalStore> seeded() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final LocalStore store = LocalStore(
        await SharedPreferences.getInstance(),
      );
      await ScreenshotMode.seed(store, now);
      return store;
    }

    List<String> seededLabels(LocalStore store) =>
        (store.readJson(StoreKeys.readings)! as List<Object?>)
            .map((Object? j) => SavedReading.fromJson(j)!.skyLabel)
            .toList();

    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('iPhone: camera only, permission granted, rear-camera samples, '
        'and seeded readings carry the real iPhone label', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final ProviderContainer c = ProviderContainer(
        overrides: ScreenshotMode.overrides(() => now),
      );
      addTearDown(c.dispose);
      final SensorSource src = c.read(sensorSourceProvider);
      final SensorCapabilities caps = await src.capabilities();
      expect(caps.camera, isTrue);
      expect(caps.lightSensor, isFalse);
      expect(caps.cameraPermission, 'granted');
      expect(caps.cameraBlocked, isFalse);
      final BrightnessSample back = await src.brightness(camera: 'back').first;
      expect(back.kind, BrightnessSensorKind.cameraBack);
      final BrightnessSample front = await src
          .brightness(camera: 'front')
          .first;
      expect(front.kind, BrightnessSensorKind.cameraFront);

      final String live = skyStatusLabel(SkyStatus.sensor, caps, '');
      expect(live, 'Camera live');
      final List<String> labels = seededLabels(await seeded());
      expect(labels, isNotEmpty);
      expect(labels, everyElement(live));
    });

    test('Android: light sensor only, and seeded readings say so', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final ProviderContainer c = ProviderContainer(
        overrides: ScreenshotMode.overrides(() => now),
      );
      addTearDown(c.dispose);
      final SensorSource src = c.read(sensorSourceProvider);
      final SensorCapabilities caps = await src.capabilities();
      expect(caps.lightSensor, isTrue);
      expect(caps.camera, isFalse);
      final BrightnessSample s = await src.brightness(camera: 'back').first;
      expect(s.kind, BrightnessSensorKind.lightSensor);
      final List<String> labels = seededLabels(await seeded());
      expect(labels, everyElement('Light sensor live'));
    });
  });

  group('H-1: the demo Meter (screenshot 1) on each platform', () {
    final DateTime now = ScreenshotMode.startUtc.toLocal();
    late LocalStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      store = LocalStore(await SharedPreferences.getInstance());
      await ScreenshotMode.seed(store, now);
    });

    Future<MeterReading> pumpMeter(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            localStoreProvider.overrideWithValue(store),
            ...ScreenshotMode.overrides(() => now),
          ],
          retry: (int count, Object error) => null,
          child: const SolarApp(),
        ),
      );
      // Well past the 2 s sky smoothing.
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      final ProviderContainer c = ProviderScope.containerOf(
        tester.element(find.byType(SolarApp)),
      );
      return c.read(meterProvider);
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets(
      'iPhone shows "Camera live" at the same 94% sky factor',
      (WidgetTester tester) async {
        final MeterReading r = await pumpMeter(tester);
        expect(find.text('Camera live'), findsOneWidget);
        expect(find.textContaining('Light sensor'), findsNothing);
        expect(find.textContaining('Android'), findsNothing);
        expect(r.skyStatus, SkyStatus.sensor);
        expect(r.skyFactor, closeTo(ScreenshotMode.skyFactor, 0.02));
        await unmount(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'Android shows "Light sensor live" at the same 94% sky factor',
      (WidgetTester tester) async {
        final MeterReading r = await pumpMeter(tester);
        expect(find.text('Light sensor live'), findsOneWidget);
        expect(find.textContaining('Camera'), findsNothing);
        expect(r.skyStatus, SkyStatus.sensor);
        expect(r.skyFactor, closeTo(ScreenshotMode.skyFactor, 0.02));
        await unmount(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  });

  // The sweep found two labels chosen by `caps.camera` alone, so an iPhone
  // reporting no camera (or capabilities still loading) fell through to the
  // Android wording. An iPhone has no light-sensor path at all.
  group('sensor names follow the platform, not just the capability flag', () {
    testWidgets('iPhone with no camera reported: Settings never says light '
        'sensor', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      late LocalStore store;
      await tester.runAsync(
        () async => store = LocalStore(await SharedPreferences.getInstance()),
      );
      tester.view.physicalSize = const Size(1200, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: baseOverrides(
            store: store,
            clock: () => ScreenshotMode.startUtc,
            sensors: FakeSensors(caps: SensorCapabilities.none),
          ),
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('light sensor'), findsNothing);
      expect(find.text('Measure with the camera'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets(
      'iPhone sky chip before capabilities load names the camera',
      (WidgetTester tester) async {
        expect(skyStatusLabel(SkyStatus.sensor, null, ''), 'Camera live');
        expect(
          skyStatusLabel(
            SkyStatus.sensorSaturated,
            SensorCapabilities.none,
            '',
          ),
          'Camera at max',
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'Android keeps the light sensor wording',
      (WidgetTester tester) async {
        expect(skyStatusLabel(SkyStatus.sensor, null, ''), 'Light sensor live');
        expect(
          skyStatusLabel(SkyStatus.sensor, SensorCapabilities.none, ''),
          'Light sensor live',
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  });
}

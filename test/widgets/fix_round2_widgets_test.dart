// Stage-4 review fix round, through the real SolarApp (router, shell,
// SensorHold, lifecycle): the wiring the container tests cannot see.
// Each test was seen to fail on the unfixed code first.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/app/app.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/meter/data/meter_controller.dart';
import 'package:solar_energy_meter/features/meter/data/recording_controller.dart';
import 'package:solar_energy_meter/features/meter/domain/meter_engine.dart';
import 'package:solar_energy_meter/features/sensors/data/sensor_source.dart';
import 'package:solar_energy_meter/features/sensors/presentation/sensor_providers.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

void main() {
  late LocalStore store;
  const AppSettings onboarded = AppSettings(onboarded: true);

  setUpAll(loadRealFonts);
  setUp(() async => store = await freshStore());

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(SolarApp)));

  group('Major-1 through the app', () {
    testWidgets('a session recorded on the History tab follows the phone '
        'turned after the switch', (WidgetTester tester) async {
      final AppHarness h = AppHarness(store: store);
      await h.writeSettings(tester, onboarded);
      await h.pump(tester);
      h.sensors.emitAttitude(
        androidAttitude(
          poseWithScreen(const PlaneOrientation(tiltDeg: 150, azimuthDeg: 0)),
        ),
      );
      await h.steps(tester, const Duration(seconds: 1));
      await h.tap(tester, find.text('Start session'));
      final ProviderContainer c = containerOf(tester);
      final double southWatts = c.read(meterProvider).output.acWatts;

      await h.tab(tester, Icons.history);
      final int delivered0 = h.sensors.orientationDelivered;
      for (int i = 0; i < 40; i++) {
        h.sensors.emitAttitude(
          androidAttitude(
            poseWithScreen(
              const PlaneOrientation(tiltDeg: 110, azimuthDeg: 180),
            ),
          ),
        );
        await h.steps(tester, const Duration(milliseconds: 250));
      }
      expect(c.read(meterProvider).plane.tiltDeg, closeTo(70, 0.5));
      expect(c.read(meterProvider).output.acWatts, lessThan(southWatts * 0.5));
      expect(
        h.sensors.orientationDelivered - delivered0,
        40,
        reason: 'consumed live on the other tab, not buffered',
      );
      expect(c.read(recordingProvider), isNotNull);
      await unmount(tester);
    });
  });

  group('a covered meter lets go of the sensors', () {
    testWidgets('"How it works" pushed over the meter stops the sensors; '
        'back on the meter they restart', (WidgetTester tester) async {
      final AppHarness h = AppHarness(store: store);
      await h.writeSettings(tester, onboarded);
      await h.pump(tester);
      final ProviderContainer c = containerOf(tester);
      expect(c.read(sensorsOnProvider), isTrue);
      await h.tap(tester, find.byTooltip('How the estimate works'));
      await h.steps(tester, const Duration(seconds: 1));
      expect(c.read(sensorDemandProvider), isEmpty);
      expect(c.read(sensorsOnProvider), isFalse);
      await tester.pageBack();
      await h.steps(tester, const Duration(seconds: 1));
      expect(c.read(sensorsOnProvider), isTrue);
      await unmount(tester);
    });

    testWidgets('...unless a session is recording underneath', (
      WidgetTester tester,
    ) async {
      final AppHarness h = AppHarness(store: store);
      await h.writeSettings(tester, onboarded);
      await h.pump(tester);
      await h.tap(tester, find.text('Start session'));
      final ProviderContainer c = containerOf(tester);
      await h.tap(tester, find.byTooltip('How the estimate works'));
      await h.steps(tester, const Duration(seconds: 1));
      expect(c.read(sensorDemandProvider), <String>{
        RecordingController.holder,
      });
      expect(c.read(sensorsOnProvider), isTrue);
      await unmount(tester);
    });
  });

  group('Major-2: camera access already off on iPhone', () {
    FakeSensors iphone(String permission) => FakeSensors(
      caps: SensorCapabilities(
        orientation: true,
        lightSensor: false,
        camera: true,
        cameraPermission: permission,
      ),
      // What the real channel does when native fails the listen: nothing.
      brightnessSilent: true,
    );

    testWidgets('the banner shows, with the manual condition, not '
        '"Reading sky…"', (WidgetTester tester) async {
      final AppHarness h = AppHarness(store: store, sensors: iphone('denied'));
      await h.writeSettings(tester, onboarded);
      await h.pump(tester);
      await h.steps(tester, const Duration(seconds: 1));
      expect(find.textContaining('Camera access is off'), findsOneWidget);
      expect(find.text('Reading sky…'), findsNothing);
      await unmount(tester);
    });

    testWidgets('allowing it in Settings and coming back starts the camera', (
      WidgetTester tester,
    ) async {
      final AppHarness h = AppHarness(store: store, sensors: iphone('denied'));
      await h.writeSettings(tester, onboarded);
      await h.pump(tester);
      expect(find.textContaining('Camera access is off'), findsOneWidget);
      final TestWidgetsFlutterBinding b = tester.binding;
      for (final AppLifecycleState s in <AppLifecycleState>[
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        b.handleAppLifecycleStateChanged(s);
      }
      await h.steps(tester, const Duration(milliseconds: 500));
      // The user flips the switch in iOS Settings; iOS does not relaunch.
      h.sensors
        ..caps = const SensorCapabilities(
          orientation: true,
          lightSensor: false,
          camera: true,
        )
        ..brightnessSilent = false;
      for (final AppLifecycleState s in <AppLifecycleState>[
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        b.handleAppLifecycleStateChanged(s);
      }
      await h.steps(tester, const Duration(seconds: 1));
      expect(find.textContaining('Camera access is off'), findsNothing);
      expect(h.sensors.brightnessListens, greaterThanOrEqualTo(1));
      await unmount(tester);
    });

    testWidgets('a camera that never answers: after the timeout, a banner '
        'says the sky is set by hand', (WidgetTester tester) async {
      final AppHarness h = AppHarness(store: store, sensors: iphone('granted'));
      await h.writeSettings(tester, onboarded);
      await h.pump(tester);
      expect(find.text('Reading sky…'), findsOneWidget);
      await h.steps(tester, MeterController.sensorTimeout);
      expect(
        containerOf(tester).read(meterProvider).skyStatus,
        SkyStatus.sensorFailed,
      );
      expect(find.text('Reading sky…'), findsNothing);
      expect(find.textContaining('not responding'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('Rate the app', () {
    testWidgets('a store page that will not open says so instead of failing '
        'silently', (WidgetTester tester) async {
      final AppHarness h = AppHarness(
        store: store,
        reviewer: FakeReviewer(
          listingError: PlatformException(code: 'error', message: 'no store'),
        ),
      );
      await h.writeSettings(tester, onboarded);
      await h.pump(tester);
      await h.tab(tester, Icons.settings_outlined);
      await h.tap(tester, find.text('Rate the app'));
      expect(h.reviewer.listings, 1);
      expect(find.textContaining('Couldn\'t open the store'), findsOneWidget);
      await unmount(tester);
    });
  });
}

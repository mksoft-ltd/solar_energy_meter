// First launch, the location permission flow, and every state the Meter can
// be in: no location (each reason), compass trouble, magnetic north, camera
// denied, no orientation sensor, night; plus saving readings and a full
// measuring session with the review prompt at its value moment.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/meter/presentation/session_summary_sheet.dart';
import 'package:solar_energy_meter/features/onboarding/presentation/onboarding_screen.dart';
import 'package:solar_energy_meter/features/panels/domain/panel_profile.dart';
import 'package:solar_energy_meter/features/sensors/data/location_service.dart';
import 'package:solar_energy_meter/features/sensors/data/sensor_source.dart';
import 'package:solar_energy_meter/features/sessions/domain/records.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';
import 'package:solar_energy_meter/features/settings/presentation/settings_screen.dart';
import 'package:solar_energy_meter/features/solar/domain/device_attitude.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/panel_output.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

void main() {
  late LocalStore store;
  const AppSettings onboarded = AppSettings(onboarded: true);

  setUpAll(loadRealFonts);
  setUp(() async => store = await freshStore());

  group('onboarding', () {
    testWidgets('three honest pages, then Continue asks for location once and '
        'lands on the meter', (WidgetTester tester) async {
      final AppHarness h = AppHarness(
        store: store,
        location: FakeLocation(
          state: LocationPermissionState.notDetermined,
          afterRequest: LocationPermissionState.granted,
        ),
      );
      await h.pump(tester);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.text('How much sun does this spot get?'), findsOneWidget);
      expect(h.location.requests, 0, reason: 'no prompt before Continue');

      await h.tap(tester, find.text('Next'));
      expect(find.text('An honest estimate'), findsOneWidget);
      expect(find.textContaining('not a calibrated solar meter'), findsOneWidget);
      await h.tap(tester, find.text('Next'));
      expect(find.text('What it uses'), findsOneWidget);
      // Android (the test platform) uses the light sensor.
      expect(find.textContaining('The light sensor'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);

      await h.tap(tester, find.text('Continue'));
      await h.steps(tester, const Duration(seconds: 1));
      expect(h.location.requests, 1);
      expect(find.text('ESTIMATED OUTPUT'), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(
        AppSettings.fromJson(store.readJson(StoreKeys.settings)).onboarded,
        isTrue,
      );
      await unmount(tester);
    });

    testWidgets('on iPhone the last page names the camera exposure',
        (WidgetTester tester) async {
      final AppHarness h = AppHarness(store: store);
      await h.pump(tester);
      await h.tap(tester, find.text('Next'));
      await h.tap(tester, find.text('Next'));
      expect(find.textContaining('camera\'s exposure settings'), findsOneWidget);
      expect(find.textContaining('no photos are taken'), findsOneWidget);
      await unmount(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('declining location still reaches the meter, which explains '
        'how to fix it', (WidgetTester tester) async {
      final AppHarness h = AppHarness(
        store: store,
        location: FakeLocation(
          state: LocationPermissionState.notDetermined,
          afterRequest: LocationPermissionState.deniedForever,
        ),
      );
      await h.pump(tester);
      await h.tap(tester, find.text('Next'));
      await h.tap(tester, find.text('Next'));
      await h.tap(tester, find.text('Continue'));
      await h.steps(tester, const Duration(seconds: 1));
      expect(find.text('ESTIMATED OUTPUT'), findsOneWidget);
      expect(find.textContaining('needs your location'), findsOneWidget);
      await h.tap(tester, find.widgetWithText(TextButton, 'Settings'));
      expect(h.location.settingsOpened, 1);
      await unmount(tester);
    });
  });

  group('meter without a location', () {
    Future<AppHarness> boot(
      WidgetTester tester,
      LocationPermissionState p, {
      AppSettings settings = onboarded,
    }) async {
      final AppHarness h = AppHarness(
        store: store,
        location: FakeLocation(
          state: p,
          afterRequest: LocationPermissionState.granted,
        ),
      );
      await h.writeSettings(tester, settings);
      await h.pump(tester);
      return h;
    }

    testWidgets('never asked: "Allow" prompts, and the estimate appears',
        (WidgetTester tester) async {
      final AppHarness h = await boot(
        tester,
        LocationPermissionState.notDetermined,
      );
      expect(find.text('–'), findsWidgets);
      expect(find.text('Waiting for location'), findsOneWidget);
      final Finder save = find.widgetWithText(OutlinedButton, 'Save reading');
      expect(tester.widget<OutlinedButton>(save).onPressed, isNull);
      expect(
        tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Day forecast'),
        ).onPressed,
        isNull,
      );
      await h.tap(tester, find.widgetWithText(TextButton, 'Allow'));
      await h.steps(tester, const Duration(seconds: 1));
      expect(h.location.requests, 1);
      expect(find.text('Waiting for location'), findsNothing);
      expect(find.textContaining('W/m² on the panel'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('location services off: "Settings" opens the OS settings',
        (WidgetTester tester) async {
      final AppHarness h = await boot(tester, LocationPermissionState.serviceOff);
      expect(find.textContaining('needs your location'), findsOneWidget);
      await h.tap(tester, find.widgetWithText(TextButton, 'Settings'));
      expect(h.location.settingsOpened, 1);
      expect(h.location.requests, 0);
      await unmount(tester);
    });

    testWidgets('manual location chosen but empty: "Enter" goes to Settings',
        (WidgetTester tester) async {
      final AppHarness h = await boot(
        tester,
        LocationPermissionState.granted,
        settings: const AppSettings(
          onboarded: true,
          locationMode: LocationMode.manual,
        ),
      );
      await h.tap(tester, find.widgetWithText(TextButton, 'Enter'));
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Not set'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('meter warnings', () {
    testWidgets('weak compass: calibrate banner and "Compass weak" chip',
        (WidgetTester tester) async {
      final AppHarness h = AppHarness(store: store, sensors: FakeSensors(declinationDeg: 0.5));
      await h.writeSettings(tester, onboarded);
      h.sensors.emitAttitude(
        androidAttitude(
          poseWithScreen(const PlaneOrientation(tiltDeg: 145, azimuthDeg: 0)),
          accuracy: CompassAccuracy.low,
        ),
      );
      await h.pump(tester);
      expect(find.textContaining('Compass needs calibrating'), findsOneWidget);
      expect(find.text('Compass weak'), findsOneWidget);
      expect(find.textContaining('magnetic, not true north'), findsNothing);
      await unmount(tester);
    });

    testWidgets('no declination known: the magnetic-north banner shows',
        (WidgetTester tester) async {
      final AppHarness h = AppHarness(store: store);
      await h.writeSettings(tester, onboarded);
      h.sensors.emitAttitude(
        androidAttitude(
          poseWithScreen(const PlaneOrientation(tiltDeg: 145, azimuthDeg: 0)),
        ),
      );
      await h.pump(tester);
      expect(find.textContaining('magnetic, not true north'), findsOneWidget);
      expect(find.text('Compass good'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('camera access off: manual sky, banner says which condition',
        (WidgetTester tester) async {
      final AppHarness h = AppHarness(
        store: store,
        sensors: FakeSensors(
          caps: const SensorCapabilities(
            orientation: true,
            lightSensor: false,
            camera: true,
            cameraPermission: 'denied',
          ),
          // Already denied: native fails the listen, so the real channel
          // never emits (not even an error).
          brightnessSilent: true,
        ),
      );
      await h.writeSettings(tester, onboarded);
      await h.pump(tester);
      await h.steps(tester, const Duration(seconds: 1));
      expect(find.textContaining('Camera access is off'), findsOneWidget);
      expect(find.textContaining('(Clear sun)'), findsOneWidget);
      expect(find.text('Set by hand in Settings'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('no orientation sensor and no saved angle: flat is assumed '
        'and said so', (WidgetTester tester) async {
      final AppHarness h = AppHarness(
        store: store,
        sensors: FakeSensors(
          caps: const SensorCapabilities(
            orientation: false,
            lightSensor: true,
            camera: false,
          ),
        ),
      );
      await h.writeSettings(tester, onboarded);
      await h.pump(tester);
      expect(find.textContaining('a flat panel is assumed'), findsOneWidget);
      expect(find.text('Flat'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('at night: zero, and a pointer to tomorrow\'s forecast',
        (WidgetTester tester) async {
      final AppHarness h = AppHarness(
        store: store,
        start: DateTime.utc(2026, 12, 21, 23),
      );
      await h.writeSettings(tester, onboarded);
      await h.pump(tester);
      expect(find.textContaining('below the horizon'), findsOneWidget);
      expect(find.text('≈ 0.0 W'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('"Saved panel" is only offered when the panel has an angle',
        (WidgetTester tester) async {
      final AppHarness h = AppHarness(store: store);
      await h.writeSettings(tester, onboarded);
      h.sensors.emitAttitude(
        androidAttitude(
          poseWithScreen(const PlaneOrientation(tiltDeg: 145, azimuthDeg: 0)),
        ),
      );
      await h.pump(tester);
      final Finder saved = find.text('Saved panel');
      expect(find.text('Aim the back'), findsOneWidget);
      await h.tap(tester, saved);
      expect(find.text('Aim the back'), findsOneWidget, reason: 'still live');
      await unmount(tester);

      await tester.runAsync(() async {
        await store.writeJson(StoreKeys.profiles, <Object?>[
          const PanelProfile(
            id: 'roof',
            name: 'Roof',
            spec: PanelSpec(),
            orientation: PlaneOrientation(tiltDeg: 35, azimuthDeg: 180),
          ).toJson(),
        ]);
      });
      await h.pump(tester);
      await h.tap(tester, saved);
      expect(find.text('Aim the back'), findsNothing);
      expect(find.text('35°'), findsOneWidget);
      expect(find.text('180° S'), findsWidgets);
      expect(
        AppSettings.fromJson(store.readJson(StoreKeys.settings)).planeSource,
        PlaneSource.saved,
      );
      await unmount(tester);
    });
  });

  group('readings and sessions', () {
    testWidgets('Save reading keeps a snapshot in History',
        (WidgetTester tester) async {
      final AppHarness h = AppHarness(store: store);
      await h.writeSettings(tester, onboarded);
      await h.pump(tester);
      await h.tap(tester, find.text('Save reading'));
      expect(find.text('Reading saved to History'), findsOneWidget);
      final List<Object?> saved = store.readJson(StoreKeys.readings)! as List<Object?>;
      expect(saved, hasLength(1));
      final SavedReading r = SavedReading.fromJson(saved.single)!;
      expect(r.watts, greaterThan(0));
      expect(r.profileName, PanelProfile.fallback.name);
      await unmount(tester);
    });

    Future<AppHarness> recordFor(
      WidgetTester tester,
      Duration d, {
      Map<String, int> reviewPrefs = const <String, int>{},
    }) async {
      final AppHarness h = AppHarness(store: store);
      await h.writeSettings(tester, onboarded);
      await tester.runAsync(() async {
        for (final MapEntry<String, int> e in reviewPrefs.entries) {
          await store.setInt(e.key, e.value);
        }
      });
      await h.pump(tester);
      await h.tap(tester, find.text('Start session'));
      expect(find.text('Recording…'), findsOneWidget);
      // The REC badge rides on the unselected Meter icon: visible from the
      // other tabs, and the session keeps running there.
      await h.tab(tester, Icons.history);
      expect(find.text('REC'), findsOneWidget);
      await h.steps(tester, d);
      await h.tab(tester, Icons.wb_sunny_outlined);
      expect(find.text('Recording…'), findsOneWidget);
      await h.tap(tester, find.text('Stop'));
      expect(find.byType(SessionSummarySheet), findsOneWidget);
      return h;
    }

    testWidgets('Discard asks first; "Keep" returns to the summary, '
        '"Discard" throws it away', (WidgetTester tester) async {
      final AppHarness h = await recordFor(tester, const Duration(seconds: 20));
      await h.tap(tester, find.widgetWithText(OutlinedButton, 'Discard'));
      expect(find.text('Discard this session?'), findsOneWidget);
      await h.tap(tester, find.text('Keep'));
      expect(find.byType(SessionSummarySheet), findsOneWidget);
      await h.tap(tester, find.widgetWithText(OutlinedButton, 'Discard'));
      await h.tap(tester, find.widgetWithText(TextButton, 'Discard'));
      expect(find.byType(SessionSummarySheet), findsNothing);
      expect(find.text('Start session'), findsOneWidget);
      expect(store.readJson(StoreKeys.sessions), isNull);
      await unmount(tester);
    });

    testWidgets('Save keeps the session with its note; an established user '
        'is asked for a review once', (WidgetTester tester) async {
      final DateTime first = midsummerNoon.subtract(const Duration(days: 10));
      final AppHarness h = await recordFor(
        tester,
        const Duration(seconds: 30),
        reviewPrefs: <String, int>{
          StoreKeys.reviewFirstUse: first.millisecondsSinceEpoch,
          StoreKeys.reviewLaunches: 5,
        },
      );
      expect(find.text('Session finished'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '  back garden  ');
      await h.tap(tester, find.widgetWithText(FilledButton, 'Save'));
      await h.steps(tester, const Duration(seconds: 1));
      expect(find.text('Session saved to History'), findsOneWidget);
      final MeasurementSession s = MeasurementSession.fromJson(
        (store.readJson(StoreKeys.sessions)! as List<Object?>).single,
      )!;
      expect(s.note, 'back garden');
      expect(s.measuredSeconds, inInclusiveRange(28, 32));
      expect(s.wattHours, greaterThan(0));
      expect(h.reviewer.requests, 1);
      await unmount(tester);
    });

    testWidgets('a brand-new user saving a session is not asked for a review',
        (WidgetTester tester) async {
      final AppHarness h = await recordFor(tester, const Duration(seconds: 10));
      await h.tap(tester, find.widgetWithText(FilledButton, 'Save'));
      await h.steps(tester, const Duration(seconds: 1));
      expect(h.reviewer.requests, 0);
      await unmount(tester);
    });
  });
}

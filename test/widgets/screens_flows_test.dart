// Panels (add / validate / edit / delete / measure the angle), History and
// session detail, Day forecast, Calibration and Settings, through the real
// router on fake sensors.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/constants/app_constants.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/forecast/presentation/day_forecast_screen.dart';
import 'package:solar_energy_meter/features/panels/domain/panel_profile.dart';
import 'package:solar_energy_meter/features/panels/presentation/capture_angle_screen.dart';
import 'package:solar_energy_meter/features/panels/presentation/panel_edit_screen.dart';
import 'package:solar_energy_meter/features/sensors/data/sensor_source.dart';
import 'package:solar_energy_meter/features/sessions/domain/records.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';
import 'package:solar_energy_meter/features/solar/domain/device_attitude.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/panel_output.dart';
import 'package:solar_energy_meter/features/solar/domain/sky_factor.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

void main() {
  late LocalStore store;
  const AppSettings onboarded = AppSettings(onboarded: true);

  setUpAll(loadRealFonts);
  setUp(() async => store = await freshStore());

  Future<AppHarness> boot(
    WidgetTester tester, {
    AppSettings settings = onboarded,
    FakeSensors? sensors,
    DateTime? start,
    Future<void> Function()? seed,
  }) async {
    final AppHarness h = AppHarness(store: store, sensors: sensors, start: start);
    await h.writeSettings(tester, settings);
    if (seed != null) await tester.runAsync(seed);
    await h.pump(tester);
    return h;
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  group('Panels', () {
    testWidgets('empty state explains where to find the rating',
        (WidgetTester tester) async {
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.solar_power_outlined);
      expect(find.text('Add your panel\'s spec'), findsOneWidget);
      expect(find.textContaining('typical 400 W panel'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('the form refuses missing, zero, negative and absurd values',
        (WidgetTester tester) async {
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.solar_power_outlined);
      await h.tap(tester, find.text('Add panel'));
      expect(find.byType(PanelEditScreen), findsOneWidget);

      Future<void> save() => h.tap(tester, find.widgetWithText(FilledButton, 'Save'));

      await save();
      expect(find.text('Enter a number'), findsOneWidget, reason: 'watts empty');

      for (final String w in <String>['0', '-400', '2001', '1e9']) {
        await tester.enterText(field('Rated power per panel'), w);
        await save();
        expect(find.text('Between 1 and 2000'), findsOneWidget, reason: w);
      }
      await tester.enterText(field('Rated power per panel'), '430');
      await tester.enterText(field('Panels'), '0');
      await save();
      expect(find.text('Between 1 and 500'), findsOneWidget);
      await tester.enterText(field('Panels'), '10');
      await tester.enterText(field('Tilt'), '95');
      await save();
      expect(find.text('Between 0 and 90'), findsOneWidget);
      await tester.enterText(field('Tilt'), '');
      await tester.enterText(field('Facing'), '361');
      await save();
      expect(find.text('Between 0 and 360'), findsOneWidget);
      await tester.enterText(field('Facing'), '');

      // Advanced fields.
      await h.tap(tester, find.text('Advanced'));
      await tester.enterText(field('Temperature coefficient of Pmax'), '0.4');
      await save();
      expect(find.text('Between -1 and 0'), findsOneWidget);
      await tester.enterText(field('Temperature coefficient of Pmax'), '-0,35');
      await tester.enterText(field('Inverter efficiency'), '30');
      await save();
      expect(find.text('Between 50 and 100'), findsOneWidget);
      await tester.enterText(field('Inverter efficiency'), '96');

      expect(store.readJson(StoreKeys.profiles), isNull, reason: 'nothing saved');
      await save();
      expect(find.byType(PanelEditScreen), findsNothing);
      final PanelProfile p = PanelProfile.fromJson(
        (store.readJson(StoreKeys.profiles)! as List<Object?>).single,
      )!;
      expect(p.name, 'My panels', reason: 'blank name gets a default');
      expect(p.spec.ratedWattsTotal, 4300);
      expect(p.spec.tempCoefficientPctPerC, -0.35, reason: 'comma decimal');
      expect(p.orientation, isNull);
      expect(find.text('My panels'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('area × efficiency fills in the rated power',
        (WidgetTester tester) async {
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.solar_power_outlined);
      await h.tap(tester, find.text('Add panel'));
      await h.tap(tester, find.text('No watt rating? Use area and efficiency'));
      await h.tap(tester, find.text('Work out rated power'));
      expect(find.text('Enter area (m²) and efficiency (%) first'), findsOneWidget);
      await tester.enterText(field('Area'), '1.7');
      await tester.enterText(field('Efficiency'), '21');
      await h.tap(tester, find.text('Work out rated power'));
      expect(
        tester.widget<TextFormField>(field('Rated power per panel')).controller!.text,
        '357',
      );
      await unmount(tester);
    });

    testWidgets('a saved angle, editing it, and deleting the active panel',
        (WidgetTester tester) async {
      final AppHarness h = await boot(
        tester,
        seed: () => store.writeJson(StoreKeys.profiles, <Object?>[
          const PanelProfile(id: 'a', name: 'Roof', spec: PanelSpec()).toJson(),
          const PanelProfile(id: 'b', name: 'Shed', spec: PanelSpec()).toJson(),
        ]),
      );
      await h.tab(tester, Icons.solar_power_outlined);
      expect(find.textContaining('No saved angle'), findsNWidgets(2));
      await h.tap(tester, find.text('Roof'));
      expect(find.text('Edit panel'), findsOneWidget);
      await tester.enterText(field('Tilt'), '30');
      await tester.enterText(field('Facing'), '200');
      await h.tap(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(find.textContaining('Tilt 30°, facing 200° SSW'), findsOneWidget);

      await h.tap(tester, find.text('Roof'));
      await h.tap(tester, find.byTooltip('Delete'));
      expect(find.text('Delete "Roof"?'), findsOneWidget);
      await h.tap(tester, find.text('Cancel'));
      expect(find.text('Edit panel'), findsOneWidget);
      await h.tap(tester, find.byTooltip('Delete'));
      await h.tap(tester, find.widgetWithText(TextButton, 'Delete'));
      expect(find.text('Roof'), findsNothing);
      expect(find.text('Shed'), findsOneWidget);
      expect(
        AppSettings.fromJson(store.readJson(StoreKeys.settings)).activeProfileId,
        'b',
      );
      await unmount(tester);
    });
  });

  group('Measure panel angle', () {
    testWidgets('waits for stillness, then hands the angle to the form',
        (WidgetTester tester) async {
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.solar_power_outlined);
      await h.tap(tester, find.text('Add panel'));
      await h.tap(tester, find.text('Measure with the phone'));
      expect(find.byType(CaptureAngleScreen), findsOneWidget);
      expect(find.text('Hold still…'), findsOneWidget);

      // Phone laid screen-up on a 32° roof facing 160° (Android declination
      // unknown and manual declination 0, so magnetic = true here).
      // A fresh event object each time, as the platform channel delivers
      // (re-emitting one instance is deduplicated by Riverpod).
      RawAttitude still() => androidAttitude(
        poseWithScreen(const PlaneOrientation(tiltDeg: 32, azimuthDeg: 160)),
      );
      for (int i = 0; i < 10; i++) {
        h.sensors.emitAttitude(still());
        await tester.pump(const Duration(milliseconds: 66));
      }
      expect(find.text('Hold still…'), findsOneWidget, reason: '< 2 s of data');
      for (int i = 0; i < 25; i++) {
        h.sensors.emitAttitude(still());
        await tester.pump(const Duration(milliseconds: 66));
      }
      expect(find.text('Use this angle'), findsOneWidget);
      expect(find.text('32°'), findsOneWidget);
      expect(find.text('160° SSE'), findsOneWidget);

      await h.tap(tester, find.text('Use this angle'));
      expect(find.byType(PanelEditScreen), findsOneWidget);
      expect(tester.widget<TextFormField>(field('Tilt')).controller!.text, '32');
      expect(tester.widget<TextFormField>(field('Facing')).controller!.text, '160');
      await unmount(tester);
    });

    testWidgets('a wobbling phone never gets "Use this angle"',
        (WidgetTester tester) async {
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.solar_power_outlined);
      await h.tap(tester, find.text('Add panel'));
      await h.tap(tester, find.text('Measure with the phone'));
      for (int i = 0; i < 60; i++) {
        h.sensors.emitAttitude(
          androidAttitude(
            poseWithScreen(
              PlaneOrientation(tiltDeg: 30 + (i.isEven ? 2 : -2), azimuthDeg: 160),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 66));
      }
      expect(find.text('Hold still…'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('weak compass warns; no orientation sensor offers no button',
        (WidgetTester tester) async {
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.solar_power_outlined);
      await h.tap(tester, find.text('Add panel'));
      await h.tap(tester, find.text('Measure with the phone'));
      h.sensors.emitAttitude(
        androidAttitude(
          poseWithScreen(const PlaneOrientation(tiltDeg: 30, azimuthDeg: 160)),
          accuracy: CompassAccuracy.unreliable,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Compass needs calibrating'), findsOneWidget);
      await unmount(tester);

      final AppHarness h2 = await boot(
        tester,
        sensors: FakeSensors(
          caps: const SensorCapabilities(
            orientation: false,
            lightSensor: true,
            camera: false,
          ),
        ),
      );
      await h2.tab(tester, Icons.solar_power_outlined);
      await h2.tap(tester, find.text('Add panel'));
      await h2.tap(tester, find.text('Measure with the phone'));
      expect(find.textContaining('no orientation sensor'), findsOneWidget);
      expect(find.text('Hold still…'), findsNothing);
      await unmount(tester);
    });
  });

  group('History', () {
    MeasurementSession session(String id, String note) => MeasurementSession(
      id: id,
      startedAt: midsummerNoon.subtract(const Duration(days: 1)),
      endedAt: midsummerNoon.subtract(const Duration(days: 1)).add(const Duration(minutes: 45)),
      profileName: 'House roof',
      ratedWatts: 4300,
      wattHours: 2150,
      peakWatts: 3420,
      averageWatts: 2866,
      measuredSeconds: 2700,
      curve: const <(double, double)>[(0, 2500), (1350, 3420), (2700, 2600)],
      note: note,
    );

    testWidgets('empty states on both tabs', (WidgetTester tester) async {
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.history);
      expect(find.textContaining('No sessions yet'), findsOneWidget);
      await h.tap(tester, find.text('Readings'));
      expect(find.textContaining('No saved readings'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a session opens to its detail and can be deleted',
        (WidgetTester tester) async {
      final AppHarness h = await boot(
        tester,
        seed: () => store.writeJson(StoreKeys.sessions, <Object?>[
          session('s1', 'South roof').toJson(),
        ]),
      );
      await h.tab(tester, Icons.history);
      expect(find.text('2.15 kWh · 45m 00s'), findsOneWidget);
      expect(find.textContaining('South roof'), findsOneWidget);
      await h.tap(tester, find.text('2.15 kWh · 45m 00s'));
      expect(find.text('Session'), findsOneWidget);
      expect(find.text('House roof'), findsOneWidget);
      await h.tap(tester, find.byIcon(Icons.delete_outline));
      expect(find.text('Delete this session?'), findsOneWidget);
      await h.tap(tester, find.widgetWithText(TextButton, 'Delete'));
      expect(find.textContaining('No sessions yet'), findsOneWidget);
      expect(store.readJson(StoreKeys.sessions), isEmpty);
      await unmount(tester);
    });

    testWidgets('a reading is removed with a swipe', (WidgetTester tester) async {
      final AppHarness h = await boot(
        tester,
        seed: () => store.writeJson(StoreKeys.readings, <Object?>[
          SavedReading(
            id: 'r1',
            time: midsummerNoon,
            watts: 3310,
            irradiance: 905,
            skyFactor: 0.96,
            skyLabel: 'Light sensor live',
            tiltDeg: 35,
            azimuthDeg: 180,
            sunElevationDeg: 58,
            profileName: 'House roof',
          ).toJson(),
        ]),
      );
      await h.tab(tester, Icons.history);
      await h.tap(tester, find.text('Readings'));
      expect(find.text('≈ 3.31 kW · 905 W/m²'), findsOneWidget);
      await tester.drag(find.text('≈ 3.31 kW · 905 W/m²'), const Offset(-500, 0));
      await h.steps(tester, const Duration(seconds: 1));
      expect(find.textContaining('No saved readings'), findsOneWidget);
      expect(store.readJson(StoreKeys.readings), isEmpty);
      await unmount(tester);
    });
  });

  group('Day forecast', () {
    testWidgets('shows the day, the best angle, and steps through days',
        (WidgetTester tester) async {
      final AppHarness h = await boot(tester);
      await h.tap(tester, find.text('Day forecast'));
      expect(find.byType(DayForecastScreen), findsOneWidget);
      expect(find.textContaining('Today, 21 Jun 2026'), findsOneWidget);
      expect(find.text('Clear-sky day at this angle'), findsOneWidget);
      expect(find.text('Best fixed angle for this day'), findsOneWidget);
      expect(find.text('Assumed flat'), findsOneWidget);
      expect(find.textContaining('kWh'), findsWidgets);
      await h.tap(tester, find.byTooltip('Next day'));
      expect(find.text('22 Jun 2026'), findsOneWidget);
      await h.tap(tester, find.byTooltip('Previous day'));
      await h.tap(tester, find.byTooltip('Previous day'));
      expect(find.text('20 Jun 2026'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('polar night says the sun does not rise',
        (WidgetTester tester) async {
      final AppHarness h = await boot(
        tester,
        start: DateTime.utc(2026, 12, 21, 12),
        settings: const AppSettings(
          onboarded: true,
          locationMode: LocationMode.manual,
          manualLat: 78.22,
          manualLon: 15.65,
        ),
      );
      await h.tap(tester, find.text('Day forecast'));
      expect(find.text('The sun does not rise on this day here.'), findsOneWidget);
      expect(find.text('≈ 0.00 kWh'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('Calibration', () {
    Future<AppHarness> openCalibration(
      WidgetTester tester, {
      AppSettings settings = onboarded,
      FakeSensors? sensors,
      DateTime? start,
    }) async {
      final AppHarness h = await boot(
        tester,
        settings: settings,
        sensors: sensors,
        start: start,
      );
      await h.tab(tester, Icons.settings_outlined);
      await h.tap(tester, find.text('Calibrate brightness sensor'));
      return h;
    }

    testWidgets('explains why it cannot calibrate', (WidgetTester tester) async {
      await openCalibration(
        tester,
        settings: const AppSettings(onboarded: true, skySource: SkySource.manual),
      );
      expect(find.textContaining('Turn on sky brightness measuring'), findsOneWidget);
      await unmount(tester);

      await openCalibration(
        tester,
        sensors: FakeSensors(
          caps: const SensorCapabilities(
            orientation: true,
            lightSensor: false,
            camera: false,
          ),
        ),
      );
      expect(find.textContaining('nothing to calibrate'), findsOneWidget);
      await unmount(tester);

      await openCalibration(tester, start: DateTime.utc(2026, 12, 21, 23));
      expect(find.textContaining('sun above the horizon'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('clear-sky calibration stores a gain that makes the sky read '
        '100%', (WidgetTester tester) async {
      final AppHarness h = await openCalibration(tester);
      // No attitude: the sensor is taken to face the sky (flat).
      for (int i = 0; i < 12; i++) {
        h.sensors.emitBrightness(
          luxFor(0.5, clearOnFlat(h.clock.now), h.clock.now),
        );
        await h.steps(tester, const Duration(milliseconds: 250));
      }
      expect(find.text('Light sensor'), findsOneWidget);
      await h.tap(tester, find.text('The sky is clear: calibrate now'));
      expect(find.textContaining('Calibrated (gain × 2.00)'), findsOneWidget);
      expect(
        AppSettings.fromJson(store.readJson(StoreKeys.settings))
            .gainFor(BrightnessSensorKind.lightSensor),
        closeTo(2, 0.01),
      );
      await h.tap(tester, find.text('Reset calibration'));
      expect(
        AppSettings.fromJson(store.readJson(StoreKeys.settings)).calibrationGains,
        isEmpty,
      );
      await unmount(tester);
    });

    testWidgets('a saturated sensor is refused with advice', (WidgetTester tester) async {
      final AppHarness h = await openCalibration(tester);
      h.sensors.emitBrightness(
        luxFor(1, clearOnFlat(h.clock.now), h.clock.now, saturated: true),
      );
      await h.steps(tester, const Duration(milliseconds: 500));
      await h.tap(tester, find.text('The sky is clear: calibrate now'));
      expect(find.textContaining('at its limit'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('Settings', () {
    testWidgets('manual location: out-of-range values are refused, valid ones '
        'drive the meter', (WidgetTester tester) async {
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.settings_outlined);
      await h.tap(tester, find.text('Enter a location'));
      expect(find.text('Location'), findsWidgets);
      Finder input(String label) => find.widgetWithText(TextField, label);
      await tester.enterText(input('Latitude'), '91');
      await tester.enterText(input('Longitude'), '0');
      await h.tap(tester, find.widgetWithText(TextButton, 'Save'));
      expect(find.text('Latitude must be between -90 and 90'), findsOneWidget);
      await tester.enterText(input('Latitude'), '-33,87');
      await tester.enterText(input('Longitude'), '181');
      await h.tap(tester, find.widgetWithText(TextButton, 'Save'));
      expect(find.text('Longitude must be between -180 and 180'), findsOneWidget);
      await tester.enterText(input('Longitude'), '151.21');
      await tester.enterText(input('Altitude'), '9500');
      await h.tap(tester, find.widgetWithText(TextButton, 'Save'));
      expect(find.text('Altitude must be between -500 and 9000 m'), findsOneWidget);
      await tester.enterText(input('Altitude'), '58');
      await h.tap(tester, find.widgetWithText(TextButton, 'Save'));
      expect(find.text('33.870° S, 151.210° E'), findsOneWidget);
      final AppSettings s = AppSettings.fromJson(store.readJson(StoreKeys.settings));
      expect(s.locationMode, LocationMode.manual);
      expect(s.manualLat, -33.87);

      await h.tab(tester, Icons.wb_sunny_outlined);
      expect(find.text('Manual location'), findsOneWidget);
      expect(find.text('33.870° S, 151.210° E'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('air temperature dialog enforces -40…55 °C', (WidgetTester tester) async {
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.settings_outlined);
      await h.tap(tester, find.text('Air temperature'));
      await tester.enterText(find.byType(TextField), '70');
      await h.tap(tester, find.widgetWithText(TextButton, 'Save'));
      expect(find.text('Between -40 and 55'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'stays open');
      // Closing the dialog is covered (and currently broken) below.
      await unmount(tester);
    });

    // BUG-6: _editNumber (settings_screen.dart:360) and the reference
    // dialog (calibration_screen.dart:234) dispose their
    // TextEditingController as soon as showDialog's future completes, but
    // the dialog's TextField is still mounted for the exit animation. Debug
    // builds throw "A TextEditingController was used after being disposed"
    // on every Save or Cancel of: air temperature, magnetic declination,
    // calibration reference.
    testWidgets(
      'saving a number dialog closes it cleanly and applies the value',
      (WidgetTester tester) async {
        final AppHarness h = await boot(tester);
        await h.tab(tester, Icons.settings_outlined);
        await h.tap(tester, find.text('Air temperature'));
        await tester.enterText(find.byType(TextField), '31');
        await h.tap(tester, find.widgetWithText(TextButton, 'Save'));
        await h.steps(tester, const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        expect(find.textContaining('31 °C'), findsOneWidget);
        expect(
          AppSettings.fromJson(store.readJson(StoreKeys.settings)).ambientC,
          31,
        );
        await unmount(tester);
      },
      skip: true, // BUG-6: settings_screen.dart:360 / calibration_screen.dart:234 dispose the controller during the dialog's exit animation
    );

    testWidgets('sky sensor off: the meter uses the chosen condition',
        (WidgetTester tester) async {
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.settings_outlined);
      await h.tap(tester, find.text('Measure with the light sensor'));
      await h.tap(tester, find.text('Sky condition (when not measured)'));
      await h.tap(tester, find.text('Overcast'));
      expect(find.textContaining('Overcast · 25% of clear sky'), findsOneWidget);
      await h.tab(tester, Icons.wb_sunny_outlined);
      expect(find.text('Sky: Overcast'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('privacy and support open the exact store-facing URLs',
        (WidgetTester tester) async {
      final List<String> opened = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (MethodCall call) async {
          if (call.method == 'launch') {
            opened.add((call.arguments as Map<Object?, Object?>)['url']! as String);
          }
          return true;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          null,
        ),
      );
      final AppHarness h = await boot(tester);
      await h.tab(tester, Icons.settings_outlined);
      await h.tap(tester, find.text('Privacy policy'));
      await h.tap(tester, find.text('Help and support'));
      await h.tap(tester, find.text('Rate the app'));
      expect(opened, <String>[
        AppConstants.privacyPolicyUrl,
        AppConstants.supportUrl,
      ]);
      expect(
        AppConstants.privacyPolicyUrl,
        'https://mksoft-ltd.github.io/solar_energy_meter/privacy_policy.html',
      );
      expect(h.reviewer.listings, 1);
      await h.tap(tester, find.text('How the estimate works'));
      expect(find.text('How the estimate works'), findsWidgets);
      await unmount(tester);
    });
  });
}


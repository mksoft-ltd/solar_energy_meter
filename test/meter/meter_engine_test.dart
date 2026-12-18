// Combining the model, the phone's attitude and the sky factor.

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/features/meter/domain/meter_engine.dart';
import 'package:solar_energy_meter/features/panels/domain/panel_profile.dart';
import 'package:solar_energy_meter/features/sensors/data/location_service.dart';
import 'package:solar_energy_meter/features/settings/domain/app_settings.dart';
import 'package:solar_energy_meter/features/solar/domain/device_attitude.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/panel_output.dart';
import 'package:solar_energy_meter/features/solar/domain/sky_factor.dart';
import 'package:solar_energy_meter/features/solar/domain/vec3.dart';

/// Phone upright, screen facing south, back facing north (ENU, magnetic).
DeviceAttitude uprightScreenSouth({bool trueNorth = false}) => DeviceAttitude(
  // Columns: x -> east, y -> up, z -> south.
  deviceToEnu: const Mat3(<double>[1, 0, 0, 0, 0, -1, 0, 1, 0]),
  trueNorth: trueNorth,
  accuracy: CompassAccuracy.high,
);

void main() {
  final DateTime noon = DateTime.utc(2026, 6, 21, 12, 10);
  final GeoFix london = GeoFix(lat: 51.5, lon: -0.12, altM: 0, time: noon);
  const PanelProfile roof = PanelProfile(
    id: 'r',
    name: 'Roof',
    spec: PanelSpec(ratedWattsPerPanel: 400, panelCount: 10),
    orientation: PlaneOrientation(tiltDeg: 35, azimuthDeg: 180),
  );

  MeterReading run({
    AppSettings settings = const AppSettings(),
    PanelProfile profile = roof,
    DeviceAttitude? attitude,
    double? platformDecl,
    GeoFix? fix,
    double factor = 1,
    bool noFix = false,
  }) => MeterEngine.compute(
    now: noon,
    fix: noFix ? null : (fix ?? london),
    settings: settings,
    profile: profile,
    attitude: attitude,
    platformDeclination: platformDecl,
    skyFactor: factor,
    skyStatus: SkyStatus.sensor,
  );

  test('saved panel angle is used when chosen', () {
    final MeterReading r = run(
      settings: const AppSettings(planeSource: PlaneSource.saved),
      attitude: uprightScreenSouth(),
    );
    expect(r.planeOrigin, PlaneOrigin.saved);
    expect(r.plane.tiltDeg, 35);
    expect(r.compass, isNull, reason: 'compass is irrelevant to a saved angle');
  });

  test('live angle follows the chosen face of the phone', () {
    final MeterReading screen = run(
      settings: const AppSettings(panelFace: PanelFace.screen),
      attitude: uprightScreenSouth(trueNorth: true),
    );
    expect(screen.planeOrigin, PlaneOrigin.live);
    expect(screen.plane.tiltDeg, closeTo(90, 1e-9));
    expect(screen.plane.azimuthDeg, closeTo(180, 1e-9));
    final MeterReading back = run(attitude: uprightScreenSouth(trueNorth: true));
    expect(back.plane.azimuthDeg, closeTo(0, 1e-9));
    // At UK midsummer noon a south-facing wall gets far more than a north one.
    expect(screen.irradiance, greaterThan(back.irradiance * 2));
  });

  test('no sensors and no saved angle: a flat panel is assumed', () {
    final MeterReading r = run(profile: PanelProfile.fallback);
    expect(r.planeOrigin, PlaneOrigin.assumedFlat);
    expect(r.plane.tiltDeg, 0);
    expect(r.clearPlane.total, closeTo(r.clearSky.ghi, 1e-6));
  });

  test('without sensors a saved angle is used even in live mode', () {
    expect(run().planeOrigin, PlaneOrigin.saved);
  });

  test('irradiance is clear-sky on the plane times the sky factor, and power follows', () {
    final MeterReading clear = run(settings: const AppSettings(planeSource: PlaneSource.saved));
    final MeterReading cloudy = run(settings: const AppSettings(planeSource: PlaneSource.saved), factor: 0.3);
    expect(cloudy.irradiance, closeTo(clear.clearPlane.total * 0.3, 1e-9));
    expect(clear.irradiance, closeTo(clear.clearPlane.total, 1e-9));
    expect(cloudy.output.acWatts, lessThan(clear.output.acWatts * 0.35));
    expect(clear.output.acWatts, inInclusiveRange(2500, 4000), reason: '4 kWp roof at UK midsummer noon');
  });

  test('no location: no sun, no estimate', () {
    final MeterReading r = run(noFix: true);
    expect(r.hasLocation, isFalse);
    expect(r.output.acWatts, 0);
    expect(r.sun, isNull);
  });

  test('night: zero output and the sun is reported down', () {
    final MeterReading r = MeterEngine.compute(
      now: DateTime.utc(2026, 6, 21, 23, 30),
      fix: london,
      settings: const AppSettings(),
      profile: roof,
      attitude: null,
      platformDeclination: null,
      skyFactor: 1,
      skyStatus: SkyStatus.manual,
    );
    expect(r.isNight, isTrue);
    expect(r.output.acWatts, 0);
    expect(r.alignment, isNull);
  });

  group('declination', () {
    test('true-north attitude needs none', () {
      expect(MeterEngine.declination(uprightScreenSouth(trueNorth: true), 5, const AppSettings()), 0);
    });
    test('the platform value wins over the manual one', () {
      expect(MeterEngine.declination(uprightScreenSouth(), -1.5, const AppSettings(manualDeclinationDeg: 3)), -1.5);
    });
    test('manual value when the platform has none', () {
      expect(MeterEngine.declination(uprightScreenSouth(), null, const AppSettings(manualDeclinationDeg: 3)), 3);
    });
    test('uncorrected magnetic azimuth is flagged', () {
      expect(run(attitude: uprightScreenSouth()).azimuthUncorrected, isTrue);
      expect(run(attitude: uprightScreenSouth(), platformDecl: -0.8).azimuthUncorrected, isFalse);
      expect(run(attitude: uprightScreenSouth(trueNorth: true)).azimuthUncorrected, isFalse);
    });
  });

  test('sensor faces: light sensor and front camera face out of the screen, rear camera out of the back', () {
    final DeviceAttitude a = uprightScreenSouth(trueNorth: true);
    expect(MeterEngine.sensorPlane(BrightnessSensorKind.lightSensor, a, 0).azimuthDeg, closeTo(180, 1e-9));
    expect(MeterEngine.sensorPlane(BrightnessSensorKind.cameraFront, a, 0).azimuthDeg, closeTo(180, 1e-9));
    expect(MeterEngine.sensorPlane(BrightnessSensorKind.cameraBack, a, 0).azimuthDeg, closeTo(0, 1e-9));
    expect(MeterEngine.sensorPlane(BrightnessSensorKind.lightSensor, null, 0).tiltDeg, 0);
  });

  test('raw sky factor compares the sensor with a clear sky on its own face', () {
    final MeterReading r = run(settings: const AppSettings(planeSource: PlaneSource.saved));
    final DeviceAttitude a = uprightScreenSouth(trueNorth: true);
    final double clearOnScreen = PlaneOfArray.compute(
      sun: r.sun!,
      sky: r.clearSky,
      plane: MeterEngine.sensorPlane(BrightnessSensorKind.lightSensor, a, 0),
    ).total;
    final BrightnessSample half = BrightnessSample(
      kind: BrightnessSensorKind.lightSensor,
      lux: SkyFactorModel.expectedClearLux(clearOnScreen) / 2,
      saturated: false,
      time: noon,
    );
    final double? k = MeterEngine.rawSkyFactor(
      sample: half,
      sun: r.sun!,
      clearSky: r.clearSky,
      attitude: a,
      declinationDeg: 0,
      settings: const AppSettings(),
    );
    expect(k, closeTo(0.5, 1e-9));
  });
}

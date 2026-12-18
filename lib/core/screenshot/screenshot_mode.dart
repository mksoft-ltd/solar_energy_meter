import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/meter/domain/meter_engine.dart' show SkyStatus;
import '../../features/meter/presentation/meter_screen.dart'
    show skyStatusLabel;
import '../../features/panels/domain/panel_profile.dart';
import '../../features/sensors/data/location_service.dart';
import '../../features/sensors/data/sensor_source.dart';
import '../../features/sensors/presentation/sensor_providers.dart';
import '../../features/sessions/domain/records.dart';
import '../../features/settings/domain/app_settings.dart';
import '../../features/solar/domain/device_attitude.dart';
import '../../features/solar/domain/irradiance.dart';
import '../../features/solar/domain/panel_output.dart';
import '../../features/solar/domain/sky_factor.dart';
import '../../features/solar/domain/solar_position.dart';
import '../../features/solar/domain/vec3.dart';
import '../storage/local_store.dart';

/// `--dart-define=SCREENSHOT_MODE=true` seeds attractive demo data and
/// replaces the sensors with steady fakes, for the store screenshot
/// harness. Compiled out of release builds.
const bool _requested = bool.fromEnvironment('SCREENSHOT_MODE');
bool get screenshotModeEnabled => _requested && !kReleaseMode;

abstract final class ScreenshotMode {
  /// A sunny midsummer lunchtime in Bristol, UK.
  static const double lat = 51.4545;
  static const double lon = -2.5879;
  static final DateTime startUtc = DateTime.utc(2026, 6, 21, 11, 40);

  /// The phone, back aimed like a panel: 34° tilt, facing 172° (S by E).
  static const PlaneOrientation aim = PlaneOrientation(
    tiltDeg: 34,
    azimuthDeg: 172,
  );
  static const double skyFactor = 0.94;

  /// The fake phone has the brightness sensor the real one on this platform
  /// has, so every capture shows what that store's users will see: an
  /// iPhone meters with the camera (permission already granted) and has no
  /// light-sensor path; an Android phone has the light sensor and no camera
  /// path (Apple 2.3.3 / 2.3.10, audit H-1).
  static SensorCapabilities get capabilities =>
      defaultTargetPlatform == TargetPlatform.iOS
      ? const SensorCapabilities(
          orientation: true,
          lightSensor: false,
          camera: true,
          cameraPermission: 'granted',
        )
      : const SensorCapabilities(
          orientation: true,
          lightSensor: true,
          camera: false,
        );

  /// The sky chip the Meter shows for a live sensor on this platform, from
  /// the Meter's own label function, so seeded readings match it.
  static String get liveSkyLabel =>
      skyStatusLabel(SkyStatus.sensor, capabilities, '');

  static DateTime Function() clock() {
    final Stopwatch sw = Stopwatch()..start();
    return () => startUtc.add(sw.elapsed).toLocal();
  }

  static List<Override> overrides(DateTime Function() clock) => <Override>[
    clockProvider.overrideWithValue(clock),
    sensorSourceProvider.overrideWithValue(_FakeSensors(clock)),
    locationServiceProvider.overrideWithValue(_FakeLocation(clock)),
  ];

  static Future<void> seed(LocalStore store, DateTime now) async {
    const PanelProfile roof = PanelProfile(
      id: 'demo-roof',
      name: 'House roof',
      spec: PanelSpec(ratedWattsPerPanel: 430, panelCount: 10),
      orientation: PlaneOrientation(tiltDeg: 35, azimuthDeg: 180),
    );
    const PanelProfile shed = PanelProfile(
      id: 'demo-shed',
      name: 'Garden shed',
      spec: PanelSpec(ratedWattsPerPanel: 200, panelCount: 2),
      orientation: PlaneOrientation(tiltDeg: 20, azimuthDeg: 205),
    );
    const PanelProfile van = PanelProfile(
      id: 'demo-van',
      name: 'Camper van',
      spec: PanelSpec(
        ratedWattsPerPanel: 175,
        panelCount: 1,
        inverterEfficiencyPct: 100,
      ),
      orientation: PlaneOrientation(tiltDeg: 0, azimuthDeg: 180),
    );
    await store.writeJson(StoreKeys.profiles, <Object?>[
      roof.toJson(),
      shed.toJson(),
      van.toJson(),
    ]);
    await store.writeJson(
      StoreKeys.settings,
      const AppSettings(onboarded: true, activeProfileId: 'demo-roof').toJson(),
    );
    await store.writeJson(
      StoreKeys.lastFix,
      GeoFix(lat: lat, lon: lon, altM: 20, time: now).toJson(),
    );

    MeasurementSession session(
      int daysAgo,
      int minutes,
      double peak,
      String note,
      String profile,
      double rated,
    ) {
      final DateTime start = now.subtract(Duration(days: daysAgo, hours: 1));
      final List<(double, double)> curve = <(double, double)>[
        for (int i = 0; i <= 60; i++)
          (
            i * minutes * 60 / 60,
            peak * (0.82 + 0.12 * math.sin(i / 6) + (i % 7 == 0 ? -0.25 : 0)),
          ),
      ];
      double wh = 0;
      for (int i = 1; i < curve.length; i++) {
        wh +=
            (curve[i].$2 + curve[i - 1].$2) /
            2 *
            (curve[i].$1 - curve[i - 1].$1) /
            3600;
      }
      return MeasurementSession(
        id: 'demo-s$daysAgo',
        startedAt: start,
        endedAt: start.add(Duration(minutes: minutes)),
        profileName: profile,
        ratedWatts: rated,
        wattHours: wh,
        peakWatts: peak,
        averageWatts: wh / (minutes / 60),
        measuredSeconds: minutes * 60,
        curve: curve,
        note: note,
      );
    }

    await store.writeJson(StoreKeys.sessions, <Object?>[
      session(
        1,
        45,
        3420,
        'South roof, before the new panels',
        'House roof',
        4300,
      ).toJson(),
      session(
        3,
        20,
        310,
        'Shed roof vs. the fence corner',
        'Garden shed',
        400,
      ).toJson(),
      session(6, 30, 152, 'Campsite pitch 14', 'Camper van', 175).toJson(),
    ]);
    SavedReading reading(
      int hoursAgo,
      double w,
      double g,
      double k,
      String sky,
      double tilt,
      double az,
      String p,
    ) => SavedReading(
      id: 'demo-r$hoursAgo',
      time: now.subtract(Duration(hours: hoursAgo)),
      watts: w,
      irradiance: g,
      skyFactor: k,
      skyLabel: sky,
      tiltDeg: tilt,
      azimuthDeg: az,
      sunElevationDeg: 58,
      profileName: p,
    );
    final String live = liveSkyLabel;
    await store.writeJson(StoreKeys.readings, <Object?>[
      reading(2, 3310, 905, 0.96, live, 35, 180, 'House roof').toJson(),
      reading(26, 2280, 640, 0.71, live, 35, 240, 'House roof').toJson(),
      reading(50, 268, 790, 0.9, live, 20, 205, 'Garden shed').toJson(),
    ]);
  }
}

class _FakeLocation implements LocationService {
  _FakeLocation(this._clock);
  final DateTime Function() _clock;

  @override
  Future<LocationPermissionState> permission() async =>
      LocationPermissionState.granted;
  @override
  Future<LocationPermissionState> requestPermission() async =>
      LocationPermissionState.granted;
  @override
  Future<GeoFix?> currentFix() async => GeoFix(
    lat: ScreenshotMode.lat,
    lon: ScreenshotMode.lon,
    altM: 20,
    time: _clock(),
  );
  @override
  Future<void> openSettings() async {}
}

/// Steady sensors: a phone aimed at [ScreenshotMode.aim] with a slight
/// hand wobble, under a sky [ScreenshotMode.skyFactor] as bright as clear.
class _FakeSensors implements SensorSource {
  _FakeSensors(this._clock);
  final DateTime Function() _clock;

  @override
  Future<SensorCapabilities> capabilities() async =>
      ScreenshotMode.capabilities;

  /// Device->ENU matrix whose back (-z) points along [n], top up-slope.
  static Mat3 _poseForBack(Vec3 n) {
    final Vec3 z = -n.normalized();
    // Top of the phone: world up, made perpendicular to z.
    final Vec3 up = Vec3.up - z.scale(Vec3.up.dot(z));
    final Vec3 y = up.normalized();
    final Vec3 x = Vec3(
      y.y * z.z - y.z * z.y,
      y.z * z.x - y.x * z.z,
      y.x * z.y - y.y * z.x,
    );
    return Mat3(<double>[x.x, y.x, z.x, x.y, y.y, z.y, x.z, y.z, z.z]);
  }

  @override
  Stream<RawAttitude> orientation() =>
      Stream<int>.periodic(const Duration(milliseconds: 100), (int i) => i).map(
        (int i) {
          final double wob = math.sin(i / 9) * 0.6;
          final PlaneOrientation p = PlaneOrientation(
            tiltDeg: ScreenshotMode.aim.tiltDeg + wob,
            azimuthDeg: ScreenshotMode.aim.azimuthDeg + wob * 1.5,
          );
          final Mat3 m = _poseForBack(p.normal);
          final Vec3 g = m.transpose().apply(Vec3.down);
          return RawAttitude(
            matrix: m,
            gravity: g,
            worldFrame: 'ENU',
            trueNorth: true,
            accuracy: CompassAccuracy.high,
          );
        },
      );

  @override
  Stream<BrightnessSample> brightness({required String camera}) =>
      Stream<int>.periodic(
        const Duration(milliseconds: 250),
        (int i) => i,
      ).map((int i) {
        final DateTime now = _clock();
        final SunPosition sun = SolarPositionCalculator.compute(
          time: now,
          latitudeDeg: ScreenshotMode.lat,
          longitudeDeg: ScreenshotMode.lon,
        );
        // The light sensor and the front camera face out of the screen (the
        // opposite of the aim); the rear camera faces along the aim. Each
        // is lit at the same fraction of its own clear sky, so the demo
        // sky factor is the same on both platforms and both faces.
        final BrightnessSensorKind kind = !ScreenshotMode.capabilities.camera
            ? BrightnessSensorKind.lightSensor
            : camera == 'front'
            ? BrightnessSensorKind.cameraFront
            : BrightnessSensorKind.cameraBack;
        final PlaneOrientation face = kind == BrightnessSensorKind.cameraBack
            ? ScreenshotMode.aim
            : PlaneOrientation.fromNormal(-ScreenshotMode.aim.normal);
        final double clear = PlaneOfArray.compute(
          sun: sun,
          sky: ClearSkyModel.compute(sun, altitudeM: 20),
          plane: face,
        ).total;
        return BrightnessSample(
          kind: kind,
          lux:
              SkyFactorModel.expectedClearLux(clear) * ScreenshotMode.skyFactor,
          saturated: false,
          time: now,
        );
      });

  @override
  Future<double?> declination({
    required double lat,
    required double lon,
    required double altM,
    required DateTime time,
  }) async => null;
}

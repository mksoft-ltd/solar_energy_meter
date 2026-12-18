// Shared fakes for controller and widget tests: controllable sensors, a
// scriptable location service, a counting store reviewer and pose builders.
//
// Nothing here touches a platform channel. An unmocked channel hangs a
// flutter_test file silently, so every seam the provider graph can reach
// (sensors, location, review, connectivity) is overridden by [baseOverrides].

import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart' as fake_time;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solar_energy_meter/core/storage/local_store.dart';
import 'package:solar_energy_meter/features/review/review_prompter.dart';
import 'package:solar_energy_meter/features/sensors/data/location_service.dart';
import 'package:solar_energy_meter/features/sensors/data/sensor_source.dart';
import 'package:solar_energy_meter/features/sensors/presentation/sensor_providers.dart';
import 'package:solar_energy_meter/features/solar/domain/device_attitude.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/sky_factor.dart';
import 'package:solar_energy_meter/features/solar/domain/solar_position.dart';
import 'package:solar_energy_meter/features/solar/domain/vec3.dart';

/// Bristol, UK (the screenshot-mode site), at sea level.
GeoFix bristol(DateTime t) =>
    GeoFix(lat: 51.4545, lon: -2.5879, altM: 0, time: t);

/// Midsummer, 11:40 UTC: sun high in the south-south-east.
final DateTime midsummerNoon = DateTime.utc(2026, 6, 21, 11, 40);

/// Device x/y/z axes (as ENU vectors) -> device-to-ENU matrix.
Mat3 fromAxes(Vec3 x, Vec3 y, Vec3 z) =>
    Mat3(<double>[x.x, y.x, z.x, x.y, y.y, z.y, x.z, y.z, z.z]);

Vec3 cross(Vec3 a, Vec3 b) =>
    Vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);

/// A device-to-ENU pose whose SCREEN normal is [screen], with the top of the
/// phone pointing up the slope (or north when the screen faces straight up
/// or down). [rollDeg] spins the phone about its screen normal.
Mat3 poseWithScreen(PlaneOrientation screen, {double rollDeg = 0}) {
  final Vec3 z = screen.normal;
  final Vec3 ref = z.z.abs() > 0.999 ? const Vec3(0, 1, 0) : Vec3.up;
  final Vec3 y0 = (ref - z.scale(ref.dot(z))).normalized();
  final Vec3 x0 = cross(y0, z);
  final double r = deg2rad(rollDeg);
  final Vec3 y = (y0.scale(math.cos(r)) + x0.scale(math.sin(r))).normalized();
  return fromAxes(cross(y, z), y, z);
}

/// The event an Android phone would send for [deviceToEnu]: the matrix as
/// `getRotationMatrixFromVector` fills it, and gravity computed exactly the
/// way SensorsBridge.kt does (minus the matrix's third row).
RawAttitude androidAttitude(
  Mat3 deviceToEnu, {
  CompassAccuracy accuracy = CompassAccuracy.high,
}) {
  final List<double> r = deviceToEnu.m;
  return RawAttitude.fromChannel(<String, Object>{
    'm': r,
    'g': <double>[-r[6], -r[7], -r[8]],
    'frame': 'ENU',
    'north': 'magnetic',
    'accuracy': accuracy.index,
  })!;
}

/// The event an iPhone would send for the same pose: CoreMotion's
/// x-north/z-up frame (NWU), the matrix in the transposed (world -> device)
/// sense, gravity in device coordinates.
RawAttitude iosAttitude(
  Mat3 deviceToEnu, {
  bool trueNorth = true,
  CompassAccuracy accuracy = CompassAccuracy.high,
}) {
  // ENU -> NWU: N = y, W = -x, U = z.
  const Mat3 enuToNwu = Mat3(<double>[0, 1, 0, -1, 0, 0, 0, 0, 1]);
  final Mat3 deviceToNwu = enuToNwu.multiply(deviceToEnu);
  final Vec3 g = deviceToNwu.transpose().apply(Vec3.down);
  return RawAttitude.fromChannel(<String, Object>{
    'm': deviceToNwu.transpose().m,
    'g': <double>[g.x, g.y, g.z],
    'frame': 'NWU',
    'north': trueNorth ? 'true' : 'magnetic',
    'accuracy': accuracy.index,
  })!;
}

/// Sensors driven by the test. Streams replay the latest value to a new
/// listener, so the order of "emit" and "subscribe" does not matter.
///
/// How this maps onto the real EventChannel (keep it honest: two Major
/// review findings came from a fake kinder than the platform):
///  - an error the native side pushes through the EVENT SINK once the stream
///    is live reaches the Dart stream: that is [brightnessError];
///  - an error native RETURNS from `onListen` never reaches the stream
///    (Flutter reports it via FlutterError.reportError) - Dart just sees a
///    stream that never emits: that is [brightnessSilent];
///  - a paused subscription buffers native events (broadcast controller):
///    [orientationDelivered] counts events actually consumed, so a test can
///    tell "consumed live" from "replayed in a burst later".
class FakeSensors implements SensorSource {
  FakeSensors({
    this.caps = const SensorCapabilities(
      orientation: true,
      lightSensor: true,
      camera: false,
    ),
    this.declinationDeg,
    this.brightnessError,
    this.brightnessSilent = false,
  });

  SensorCapabilities caps;
  double? declinationDeg;

  /// When set, the brightness stream delivers this error as soon as it is
  /// listened to - a native `sink(FlutterError)` (e.g. the iOS first-run
  /// camera prompt declined, or a camera that cannot start).
  Object? brightnessError;

  /// The brightness stream opens but never emits anything - what Dart sees
  /// when native returns an error from `onListen`, or a camera that never
  /// delivers a frame.
  bool brightnessSilent;

  /// Orientation events actually pulled through by a subscriber.
  int orientationDelivered = 0;

  final StreamController<RawAttitude> _att =
      StreamController<RawAttitude>.broadcast();
  final StreamController<BrightnessSample> _light =
      StreamController<BrightnessSample>.broadcast();
  RawAttitude? _lastAtt;
  BrightnessSample? _lastLight;

  final List<String> cameraRequests = <String>[];
  int orientationListens = 0;
  int brightnessListens = 0;

  void emitAttitude(RawAttitude a) {
    _lastAtt = a;
    _att.add(a);
  }

  void emitBrightness(BrightnessSample s) {
    _lastLight = s;
    _light.add(s);
  }

  @override
  Future<SensorCapabilities> capabilities() async => caps;

  @override
  Stream<RawAttitude> orientation() async* {
    orientationListens++;
    if (_lastAtt != null) yield _lastAtt!;
    // Counted at delivery: a paused downstream leaves events buffered in
    // the broadcast subscription, uncounted, exactly like the real channel.
    yield* _att.stream.map((RawAttitude a) {
      orientationDelivered++;
      return a;
    });
  }

  @override
  Stream<BrightnessSample> brightness({required String camera}) async* {
    brightnessListens++;
    cameraRequests.add(camera);
    if (brightnessSilent) {
      // Open, never emits, never closes; cancels cleanly.
      yield* StreamController<BrightnessSample>().stream;
      return;
    }
    if (brightnessError != null) throw brightnessError!;
    if (_lastLight != null) yield _lastLight!;
    yield* _light.stream;
  }

  @override
  Future<double?> declination({
    required double lat,
    required double lon,
    required double altM,
    required DateTime time,
  }) async => declinationDeg;
}

/// A location service whose answers the test sets.
class FakeLocation implements LocationService {
  FakeLocation({
    this.state = LocationPermissionState.granted,
    this.afterRequest,
    this.fix,
  });

  LocationPermissionState state;

  /// What the OS prompt resolves to (defaults to [state]).
  LocationPermissionState? afterRequest;
  GeoFix? fix;

  /// When set, currentFix() waits for it (a GPS fix that takes a while).
  Completer<void>? fixGate;

  int permissionChecks = 0;
  int requests = 0;
  int fixes = 0;
  int settingsOpened = 0;

  @override
  Future<LocationPermissionState> permission() async {
    permissionChecks++;
    return state;
  }

  @override
  Future<LocationPermissionState> requestPermission() async {
    requests++;
    state = afterRequest ?? state;
    return state;
  }

  @override
  Future<GeoFix?> currentFix() async {
    fixes++;
    if (fixGate != null) await fixGate!.future;
    return fix;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

class FakeReviewer implements StoreReviewer {
  FakeReviewer({this.available = true, this.onRequest, this.listingError});
  bool available;
  int requests = 0;
  int listings = 0;

  /// Runs inside requestReview(), before it returns: lets a test look at
  /// what had already been persisted when the OS sheet was asked for.
  void Function()? onRequest;

  /// When set, openStoreListing() fails with this (no store app, say).
  Object? listingError;

  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<void> requestReview() async {
    onRequest?.call();
    requests++;
  }

  @override
  Future<void> openStoreListing() async {
    listings++;
    if (listingError != null) throw listingError!;
  }
}

/// A fresh SharedPreferences-backed store. Call outside the testWidgets
/// fake-async zone (in setUp or a plain test).
Future<LocalStore> freshStore([
  Map<String, Object> values = const <String, Object>{},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return LocalStore(await SharedPreferences.getInstance());
}

/// Every seam the provider graph can reach, faked.
List<Override> baseOverrides({
  required LocalStore store,
  required DateTime Function() clock,
  FakeSensors? sensors,
  FakeLocation? location,
  FakeReviewer? reviewer,
  bool offline = false,
  Duration Function()? monotonic,
}) => <Override>[
  localStoreProvider.overrideWithValue(store),
  clockProvider.overrideWithValue(clock),
  // package:clock's stopwatch follows fake time inside fakeAsync/testWidgets
  // (a real Stopwatch would not advance there). A wall-clock skew never
  // moves it. [monotonic] replaces it (e.g. to model deep sleep, during
  // which Android's CLOCK_MONOTONIC stops).
  monotonicClockProvider.overrideWith((Ref ref) {
    if (monotonic != null) return monotonic;
    final Stopwatch sw = fake_time.clock.stopwatch()..start();
    return () => sw.elapsed;
  }),
  sensorSourceProvider.overrideWithValue(sensors ?? FakeSensors()),
  locationServiceProvider.overrideWithValue(location ?? FakeLocation()),
  storeReviewerProvider.overrideWithValue(reviewer ?? FakeReviewer()),
  offlineProvider.overrideWith((Ref ref) => Stream<bool>.value(offline)),
];

/// A light-sensor sample worth [factor] of a clear sky on a face receiving
/// [clearOnFace] W/m².
BrightnessSample luxFor(
  double factor,
  double clearOnFace,
  DateTime t, {
  bool saturated = false,
  BrightnessSensorKind kind = BrightnessSensorKind.lightSensor,
}) => BrightnessSample(
  kind: kind,
  lux: SkyFactorModel.expectedClearLux(clearOnFace) * factor,
  saturated: saturated,
  time: t,
);

/// Clear-sky irradiance on a horizontal face in Bristol (sea level) at [t]:
/// the face a brightness sensor is assumed to have when there is no
/// attitude.
double clearOnFlat(DateTime t) {
  final SunPosition s = SolarPositionCalculator.compute(
    time: t,
    latitudeDeg: 51.4545,
    longitudeDeg: -2.5879,
  );
  return PlaneOfArray.compute(
    sun: s,
    sky: ClearSkyModel.compute(s),
    plane: const PlaneOrientation(tiltDeg: 0, azimuthDeg: 180),
  ).total;
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_store.dart';
import '../../settings/data/settings_controller.dart';
import '../../settings/domain/app_settings.dart';
import '../../solar/domain/device_attitude.dart';
import '../../solar/domain/sky_factor.dart';
import '../data/location_service.dart';
import '../data/sensor_source.dart';

final Provider<SensorSource> sensorSourceProvider = Provider<SensorSource>(
  (Ref ref) => NativeSensorSource(clock: ref.read(clockProvider)),
);

final Provider<LocationService> locationServiceProvider =
    Provider<LocationService>((Ref ref) => const GeolocatorLocationService());

final FutureProvider<SensorCapabilities> capabilitiesProvider =
    FutureProvider<SensorCapabilities>(
      (Ref ref) => ref.watch(sensorSourceProvider).capabilities(),
    );

/// Screens and the recorder "hold" the sensors while they need them, so the
/// camera and compass run only while a measuring screen is open (or a
/// session is recording) and the app is in the foreground.
class SensorDemand extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  // Holders acquire/release from widget lifecycles, which can outlive the
  // provider scope (e.g. on app teardown): ignore calls once disposed.
  void acquire(String holder) {
    if (ref.mounted) state = <String>{...state, holder};
  }

  void release(String holder) {
    if (ref.mounted) state = <String>{...state}..remove(holder);
  }
}

final NotifierProvider<SensorDemand, Set<String>> sensorDemandProvider =
    NotifierProvider<SensorDemand, Set<String>>(SensorDemand.new);

class AppForeground extends Notifier<bool> {
  @override
  bool build() => true;
  void set(bool v) => state = v;
}

final NotifierProvider<AppForeground, bool> appForegroundProvider =
    NotifierProvider<AppForeground, bool>(AppForeground.new);

final Provider<bool> sensorsOnProvider = Provider<bool>(
  (Ref ref) =>
      ref.watch(appForegroundProvider) &&
      ref.watch(sensorDemandProvider).isNotEmpty,
);

/// Live attitude, or null when sensors are off or the phone has none.
final StreamProvider<RawAttitude?> orientationProvider =
    StreamProvider<RawAttitude?>((Ref ref) async* {
      final bool on = ref.watch(sensorsOnProvider);
      // Re-subscribe when location access changes: iOS can only use its
      // true-north frame once location is allowed.
      ref.watch(locationProvider.select((LocationInfo l) => l.permission));
      if (!on) {
        yield null;
        return;
      }
      final SensorCapabilities caps = await ref.watch(
        capabilitiesProvider.future,
      );
      if (!caps.orientation) {
        yield null;
        return;
      }
      yield* ref.watch(sensorSourceProvider).orientation();
    }, retry: (int count, Object error) => null);

/// Which iPhone camera faces the same way as the chosen panel face.
String cameraForFace(PanelFace face) =>
    face == PanelFace.back ? 'back' : 'front';

/// Live brightness, or null when not wanted / not available. Errors
/// (camera access denied) surface as AsyncError and are not retried.
///
/// Rules learnt from the stage-4 review, kept here so they are not undone:
///  1. Under Riverpod 3 a stream feeding a background process (recording)
///     needs a listener that is never paused - see keepMeterLive.
///  2. Native stream errors must travel through the EVENT SINK, never the
///     `onListen` return value: Flutter reports the latter through
///     FlutterError.reportError and the stream simply never emits. Hence
///     the permission check below, before subscribing, and the meter's
///     timeout on a stream that never answers.
final StreamProvider<BrightnessSample?> brightnessProvider =
    StreamProvider<BrightnessSample?>((Ref ref) async* {
      final bool on = ref.watch(sensorsOnProvider);
      final SkySource source = ref.watch(
        settingsProvider.select((AppSettings s) => s.skySource),
      );
      final PanelFace face = ref.watch(
        settingsProvider.select((AppSettings s) => s.panelFace),
      );
      if (!on || source != SkySource.sensor) {
        yield null;
        return;
      }
      final SensorCapabilities caps = await ref.watch(
        capabilitiesProvider.future,
      );
      if (!caps.anyBrightness) {
        yield null;
        return;
      }
      if (caps.cameraBlocked) {
        throw const SensorDeniedException('Camera access is off');
      }
      yield* ref
          .watch(sensorSourceProvider)
          .brightness(camera: cameraForFace(face));
    }, retry: (int count, Object error) => null);

enum LocationStatus {
  locating,
  ok,
  manual,
  manualMissing,
  needsPermission,
  denied,
  serviceOff,
  failed,
}

class LocationInfo {
  const LocationInfo({
    required this.status,
    this.fix,
    this.permission,
    this.cached = false,
  });
  final LocationStatus status;
  final GeoFix? fix;
  final LocationPermissionState? permission;

  /// The fix is the last one saved, still being refreshed.
  final bool cached;

  bool get usable => fix != null;
}

class LocationController extends Notifier<LocationInfo> {
  @override
  LocationInfo build() {
    // Only the location fields: watching the whole settings object re-ran a
    // GPS fix on EVERY settings write (each tap on the meter's mode buttons).
    // A record compares by value, so unrelated writes do not rebuild this.
    final ({
      LocationMode mode,
      double? lat,
      double? lon,
      double altM,
      bool onboarded,
    })
    s = ref.watch(
      settingsProvider.select(
        (AppSettings s) => (
          mode: s.locationMode,
          lat: s.manualLat,
          lon: s.manualLon,
          altM: s.manualAltM,
          onboarded: s.onboarded,
        ),
      ),
    );
    if (s.mode == LocationMode.manual) {
      final double? lat = s.lat;
      final double? lon = s.lon;
      if (lat == null || lon == null) {
        return const LocationInfo(status: LocationStatus.manualMissing);
      }
      return LocationInfo(
        status: LocationStatus.manual,
        fix: GeoFix(
          lat: lat,
          lon: lon,
          altM: s.altM,
          time: ref.read(clockProvider)(),
        ),
      );
    }
    final GeoFix? cached = GeoFix.fromJson(
      ref.read(localStoreProvider).readJson(StoreKeys.lastFix),
    );
    if (s.onboarded) Future<void>.microtask(refresh);
    return LocationInfo(
      status: LocationStatus.locating,
      fix: cached,
      cached: cached != null,
    );
  }

  bool _busy = false;

  Future<void> refresh() async {
    if (ref.read(settingsProvider).locationMode == LocationMode.manual ||
        _busy) {
      return;
    }
    _busy = true;
    try {
      final LocationService svc = ref.read(locationServiceProvider);
      final LocationPermissionState p = await svc.permission();
      await _apply(p, svc);
    } finally {
      _busy = false;
    }
  }

  Future<void> request() async {
    final LocationService svc = ref.read(locationServiceProvider);
    final LocationPermissionState p = await svc.requestPermission();
    await _apply(p, svc);
  }

  Future<void> _apply(LocationPermissionState p, LocationService svc) async {
    final GeoFix? previous = state.fix;
    LocationStatus failure(LocationPermissionState p) => switch (p) {
      LocationPermissionState.notDetermined => LocationStatus.needsPermission,
      LocationPermissionState.serviceOff => LocationStatus.serviceOff,
      _ => LocationStatus.denied,
    };
    if (p != LocationPermissionState.granted) {
      // A previously saved fix is still good for the sun's position.
      state = LocationInfo(
        status: failure(p),
        fix: previous,
        permission: p,
        cached: previous != null,
      );
      return;
    }
    state = LocationInfo(
      status: LocationStatus.locating,
      fix: previous,
      permission: p,
      cached: previous != null,
    );
    final GeoFix? fix = await svc.currentFix();
    if (ref.read(settingsProvider).locationMode == LocationMode.manual) return;
    if (fix == null) {
      state = LocationInfo(
        status: LocationStatus.failed,
        fix: previous,
        permission: p,
        cached: previous != null,
      );
      return;
    }
    state = LocationInfo(status: LocationStatus.ok, fix: fix, permission: p);
    await ref
        .read(localStoreProvider)
        .writeJson(StoreKeys.lastFix, fix.toJson());
  }

  Future<void> openSettings() =>
      ref.read(locationServiceProvider).openSettings();
}

final NotifierProvider<LocationController, LocationInfo> locationProvider =
    NotifierProvider<LocationController, LocationInfo>(LocationController.new);

/// Platform magnetic declination for the current location (Android's World
/// Magnetic Model); null on iOS, where CoreMotion corrects to true north.
final FutureProvider<double?> platformDeclinationProvider =
    FutureProvider<double?>((Ref ref) async {
      // Rounded to 0.1° (records compare by value) so GPS jitter does not
      // re-query; declination changes far more slowly than that.
      final (int, int)? cell = ref.watch(
        locationProvider.select((LocationInfo l) {
          final GeoFix? f = l.fix;
          return f == null
              ? null
              : ((f.lat * 10).round(), (f.lon * 10).round());
        }),
      );
      if (cell == null) return null;
      return ref
          .watch(sensorSourceProvider)
          .declination(
            lat: cell.$1 / 10,
            lon: cell.$2 / 10,
            altM: 0,
            time: ref.read(clockProvider)(),
          );
    });

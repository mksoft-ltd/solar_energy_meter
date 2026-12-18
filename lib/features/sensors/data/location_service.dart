import 'package:geolocator/geolocator.dart';

import '../../../core/utils/app_log.dart';

enum LocationPermissionState {
  granted,
  notDetermined,
  denied,
  deniedForever,
  serviceOff,
}

class GeoFix {
  const GeoFix({
    required this.lat,
    required this.lon,
    required this.altM,
    required this.time,
  });
  final double lat;
  final double lon;
  final double altM;
  final DateTime time;

  /// What is stored is coarsened to 0.01° (~1.1 km) and the nearest metre,
  /// so a device backup never holds a precise home position (an iPhone can
  /// hand over a GPS-precise cached fix). That moves the sun by under 0.01°,
  /// far inside the model's error. Only the saved fix: the live one, and a
  /// location the user typed (kept in settings), are not touched.
  Map<String, Object> toJson() => <String, Object>{
    'lat': _coarse(lat),
    'lon': _coarse(lon),
    'alt': altM.roundToDouble(),
    't': time.millisecondsSinceEpoch,
  };

  static double _coarse(double deg) => (deg * 100).roundToDouble() / 100;

  static GeoFix? fromJson(Object? j) {
    if (j is! Map) return null;
    final Object? lat = j['lat'];
    final Object? lon = j['lon'];
    final Object? t = j['t'];
    if (lat is! num || lon is! num || t is! num) return null;
    return GeoFix(
      lat: lat.toDouble(),
      lon: lon.toDouble(),
      altM: (j['alt'] as num?)?.toDouble() ?? 0,
      time: DateTime.fromMillisecondsSinceEpoch(t.toInt()),
    );
  }
}

/// One-off, approximate, foreground location fixes. Nothing tracks the
/// user and nothing leaves the phone.
abstract class LocationService {
  Future<LocationPermissionState> permission();
  Future<LocationPermissionState> requestPermission();
  Future<GeoFix?> currentFix();
  Future<void> openSettings();
}

class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  LocationPermissionState _map(LocationPermission p) => switch (p) {
    LocationPermission.always ||
    LocationPermission.whileInUse => LocationPermissionState.granted,
    LocationPermission.denied => LocationPermissionState.notDetermined,
    LocationPermission.deniedForever => LocationPermissionState.deniedForever,
    LocationPermission.unableToDetermine =>
      LocationPermissionState.notDetermined,
  };

  @override
  Future<LocationPermissionState> permission() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocationPermissionState.serviceOff;
      }
      return _map(await Geolocator.checkPermission());
    } on Object catch (e) {
      appLog('location permission check failed: $e');
      return LocationPermissionState.denied;
    }
  }

  @override
  Future<LocationPermissionState> requestPermission() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocationPermissionState.serviceOff;
      }
      final LocationPermission p = await Geolocator.requestPermission();
      return p == LocationPermission.denied
          ? LocationPermissionState.denied
          : _map(p);
    } on Object catch (e) {
      appLog('location permission request failed: $e');
      return LocationPermissionState.denied;
    }
  }

  @override
  Future<GeoFix?> currentFix() async {
    try {
      final Position p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 20),
        ),
      );
      return GeoFix(
        lat: p.latitude,
        lon: p.longitude,
        altM: p.altitude,
        time: p.timestamp,
      );
    } on Object catch (e) {
      appLog('current fix failed ($e), trying last known');
      try {
        final Position? p = await Geolocator.getLastKnownPosition();
        if (p == null) return null;
        return GeoFix(
          lat: p.latitude,
          lon: p.longitude,
          altM: p.altitude,
          time: p.timestamp,
        );
      } on Object {
        return null;
      }
    }
  }

  @override
  Future<void> openSettings() async {
    try {
      await Geolocator.openAppSettings();
    } on Object catch (e) {
      appLog('open settings failed: $e');
    }
  }
}

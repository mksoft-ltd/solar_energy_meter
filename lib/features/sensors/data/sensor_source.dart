import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/utils/app_log.dart';
import '../../solar/domain/device_attitude.dart';
import '../../solar/domain/sky_factor.dart';

class SensorCapabilities {
  const SensorCapabilities({
    required this.orientation,
    required this.lightSensor,
    required this.camera,
    this.cameraPermission = 'granted',
  });

  /// Fused orientation (accelerometer + magnetometer [+ gyro]).
  final bool orientation;

  /// Android ambient light sensor.
  final bool lightSensor;

  /// iPhone camera exposure metering.
  final bool camera;

  /// 'granted' | 'notDetermined' | 'denied' | 'restricted' (iOS only).
  final String cameraPermission;

  bool get anyBrightness => lightSensor || camera;

  /// The camera is the only brightness sensor and the user (or Screen Time)
  /// has already said no: opening it can only fail.
  bool get cameraBlocked =>
      camera &&
      !lightSensor &&
      (cameraPermission == 'denied' || cameraPermission == 'restricted');

  static const SensorCapabilities none = SensorCapabilities(
    orientation: false,
    lightSensor: false,
    camera: false,
  );
}

/// Whether the brightness sensor to name in the UI is the camera. An
/// iPhone meters only with the camera (iOS has no ambient-light API) and
/// the Android build never opens the camera, so the platform decides even
/// when [caps] is still loading or reports no usable sensor. Text built
/// from this never names the other platform's sensor.
bool brightnessSensorIsCamera(SensorCapabilities? caps) =>
    defaultTargetPlatform == TargetPlatform.iOS || (caps?.camera ?? false);

/// Thrown into a brightness stream when the camera may not be used.
class SensorDeniedException implements Exception {
  const SensorDeniedException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The phone's sensors, behind an interface so tests and the screenshot
/// mode can substitute deterministic data.
abstract class SensorSource {
  Future<SensorCapabilities> capabilities();
  Stream<RawAttitude> orientation();

  /// [camera] is 'back' or 'front' (iPhone only; Android ignores it).
  Stream<BrightnessSample> brightness({required String camera});

  /// Magnetic declination in degrees east, or null when the platform
  /// cannot compute it (iOS: CoreMotion corrects to true north instead).
  Future<double?> declination({
    required double lat,
    required double lon,
    required double altM,
    required DateTime time,
  });
}

class NativeSensorSource implements SensorSource {
  NativeSensorSource({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;

  static const String _base = 'com.froggyeye.solarenergymeter';
  static const MethodChannel _methods = MethodChannel('$_base/sensors');
  static const EventChannel _orientation = EventChannel('$_base/orientation');
  static const EventChannel _brightness = EventChannel('$_base/brightness');

  @override
  Future<SensorCapabilities> capabilities() async {
    try {
      final Map<dynamic, dynamic>? c = await _methods
          .invokeMapMethod<dynamic, dynamic>('capabilities');
      if (c == null) return SensorCapabilities.none;
      return SensorCapabilities(
        orientation: c['rotation'] == true,
        lightSensor: c['light'] == true,
        camera: c['camera'] == true,
        cameraPermission: c['cameraAuth'] as String? ?? 'granted',
      );
    } on Object catch (e) {
      appLog('capabilities failed: $e');
      return SensorCapabilities.none;
    }
  }

  @override
  Stream<RawAttitude> orientation() => _orientation
      .receiveBroadcastStream()
      .map(RawAttitude.fromChannel)
      .where((RawAttitude? a) => a != null)
      .cast<RawAttitude>();

  @override
  Stream<BrightnessSample> brightness({required String camera}) => _brightness
      .receiveBroadcastStream(<String, String>{'camera': camera})
      .handleError((Object e) {
        if (e is PlatformException && e.code == 'denied') {
          throw SensorDeniedException(e.message ?? 'denied');
        }
        throw e;
      })
      .map((dynamic e) {
        if (e is! Map) return null;
        final DateTime now = _clock();
        return e['kind'] == 'camera'
            ? BrightnessSample.fromCamera(e, now)
            : BrightnessSample.fromLux(e, now);
      })
      .where((BrightnessSample? s) => s != null)
      .cast<BrightnessSample>();

  @override
  Future<double?> declination({
    required double lat,
    required double lon,
    required double altM,
    required DateTime time,
  }) async {
    try {
      final Object? d = await _methods.invokeMethod<Object?>(
        'declination',
        <String, Object>{
          'lat': lat,
          'lon': lon,
          'alt': altM,
          'time': time.millisecondsSinceEpoch,
        },
      );
      return d is num ? d.toDouble() : null;
    } on Object catch (e) {
      appLog('declination failed: $e');
      return null;
    }
  }
}

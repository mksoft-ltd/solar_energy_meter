import '../../panels/domain/panel_profile.dart';
import '../../sensors/data/location_service.dart';
import '../../settings/domain/app_settings.dart';
import '../../solar/domain/device_attitude.dart';
import '../../solar/domain/irradiance.dart';
import '../../solar/domain/panel_output.dart';
import '../../solar/domain/sky_factor.dart';
import '../../solar/domain/solar_position.dart';

/// Where the sky factor in a reading came from.
enum SkyStatus {
  /// Live sensor reading.
  sensor,

  /// Sensor at its ceiling: treated as clear sun.
  sensorSaturated,

  /// Sensor faces away from the sky; holding the last good value.
  sensorHolding,

  /// Waiting for the first sensor reading.
  waiting,

  /// The user chose a sky condition.
  manual,

  /// No sensor on this phone: the chosen sky condition is used.
  noSensor,

  /// Camera access is off: the chosen sky condition is used.
  denied,

  /// The brightness sensor failed or never answered: the chosen sky
  /// condition is used.
  sensorFailed,
}

/// Which plane a reading describes.
enum PlaneOrigin { live, saved, assumedFlat }

/// One computed meter reading. Everything here is an estimate.
class MeterReading {
  const MeterReading({
    required this.time,
    required this.fix,
    required this.sun,
    required this.clearSky,
    required this.plane,
    required this.planeOrigin,
    required this.clearPlane,
    required this.skyFactor,
    required this.skyStatus,
    required this.irradiance,
    required this.output,
    required this.alignment,
    required this.compass,
    required this.azimuthUncorrected,
  });

  final DateTime time;
  final GeoFix? fix;
  final SunPosition? sun;
  final ClearSky clearSky;
  final PlaneOrientation plane;
  final PlaneOrigin planeOrigin;

  /// Clear-sky irradiance on the plane.
  final PlaneIrradiance clearPlane;
  final double skyFactor;
  final SkyStatus skyStatus;

  /// Estimated irradiance on the plane = clear-sky × sky factor, W/m².
  final double irradiance;
  final PanelOutput output;
  final SunAlignment? alignment;

  /// Compass accuracy when the plane comes from the live sensors.
  final CompassAccuracy? compass;

  /// Live azimuth is magnetic and no declination is known.
  final bool azimuthUncorrected;

  bool get hasLocation => fix != null;
  bool get isNight => sun != null && !sun!.isUp;

  static MeterReading empty(DateTime now) => MeterReading(
    time: now,
    fix: null,
    sun: null,
    clearSky: ClearSky.dark,
    plane: const PlaneOrientation(tiltDeg: 0, azimuthDeg: 180),
    planeOrigin: PlaneOrigin.assumedFlat,
    clearPlane: PlaneIrradiance.zero,
    skyFactor: 1,
    skyStatus: SkyStatus.waiting,
    irradiance: 0,
    output: PanelOutput.zero,
    alignment: null,
    compass: null,
    azimuthUncorrected: false,
  );
}

/// Pure combination of model + sensors into a reading (unit-tested).
abstract final class MeterEngine {
  /// Declination to add to a magnetic azimuth: the platform's World
  /// Magnetic Model value when it has one, else the user's manual value.
  static double declination(
    DeviceAttitude? a,
    double? platform,
    AppSettings s,
  ) {
    if (a == null || a.trueNorth) return 0;
    return platform ?? s.manualDeclinationDeg;
  }

  /// Face of the brightness sensor: the Android light sensor and the
  /// iPhone front camera face out of the screen, the rear camera out of
  /// the back. Without attitude the sensor is assumed to face the sky.
  static PlaneOrientation sensorPlane(
    BrightnessSensorKind kind,
    DeviceAttitude? a,
    double declinationDeg,
  ) {
    if (a == null) return const PlaneOrientation(tiltDeg: 0, azimuthDeg: 180);
    final PanelFace face = kind == BrightnessSensorKind.cameraBack
        ? PanelFace.back
        : PanelFace.screen;
    return a.plane(face, declinationDeg: declinationDeg);
  }

  /// Raw (unsmoothed) sky factor from a brightness sample, or null if the
  /// sensor cannot currently be compared with a clear sky.
  static double? rawSkyFactor({
    required BrightnessSample sample,
    required SunPosition sun,
    required ClearSky clearSky,
    required DeviceAttitude? attitude,
    required double declinationDeg,
    required AppSettings settings,
  }) {
    if (!sun.isUp) return null;
    final PlaneOrientation sp = sensorPlane(
      sample.kind,
      attitude,
      declinationDeg,
    );
    final double clearOnSensor = PlaneOfArray.compute(
      sun: sun,
      sky: clearSky,
      plane: sp,
      albedo: settings.albedo,
    ).total;
    return SkyFactorModel.factor(
      sample: sample,
      clearIrradianceOnSensor: clearOnSensor,
      gain: settings.gainFor(sample.kind),
    );
  }

  static MeterReading compute({
    required DateTime now,
    required GeoFix? fix,
    required AppSettings settings,
    required PanelProfile profile,
    required DeviceAttitude? attitude,
    required double? platformDeclination,
    required double skyFactor,
    required SkyStatus skyStatus,
  }) {
    final double decl = declination(attitude, platformDeclination, settings);
    final double fallbackAz =
        profile.orientation?.azimuthDeg ?? ((fix?.lat ?? 1) >= 0 ? 180 : 0);

    PlaneOrientation plane;
    PlaneOrigin origin;
    final PlaneOrientation? saved = profile.orientation;
    if (settings.planeSource == PlaneSource.saved && saved != null) {
      plane = saved;
      origin = PlaneOrigin.saved;
    } else if (attitude != null) {
      plane = attitude.plane(
        settings.panelFace,
        declinationDeg: decl,
        fallbackAzimuth: fallbackAz,
      );
      origin = PlaneOrigin.live;
    } else if (saved != null) {
      plane = saved;
      origin = PlaneOrigin.saved;
    } else {
      plane = PlaneOrientation(tiltDeg: 0, azimuthDeg: fallbackAz);
      origin = PlaneOrigin.assumedFlat;
    }

    final bool uncorrected =
        origin == PlaneOrigin.live &&
        attitude != null &&
        !attitude.trueNorth &&
        platformDeclination == null &&
        settings.manualDeclinationDeg == 0;

    if (fix == null) {
      final MeterReading e = MeterReading.empty(now);
      return MeterReading(
        time: now,
        fix: null,
        sun: null,
        clearSky: e.clearSky,
        plane: plane,
        planeOrigin: origin,
        clearPlane: e.clearPlane,
        skyFactor: skyFactor,
        skyStatus: skyStatus,
        irradiance: 0,
        output: PanelOutput.zero,
        alignment: null,
        compass: origin == PlaneOrigin.live ? attitude?.accuracy : null,
        azimuthUncorrected: uncorrected,
      );
    }

    final SunPosition sun = SolarPositionCalculator.compute(
      time: now,
      latitudeDeg: fix.lat,
      longitudeDeg: fix.lon,
    );
    final ClearSky clear = ClearSkyModel.compute(sun, altitudeM: fix.altM);
    final PlaneIrradiance poa = PlaneOfArray.compute(
      sun: sun,
      sky: clear,
      plane: plane,
      albedo: settings.albedo,
    );
    final double g = poa.total * skyFactor.clamp(0.0, 1.0);
    return MeterReading(
      time: now,
      fix: fix,
      sun: sun,
      clearSky: clear,
      plane: plane,
      planeOrigin: origin,
      clearPlane: poa,
      skyFactor: skyFactor,
      skyStatus: skyStatus,
      irradiance: g,
      output: PanelOutputModel.compute(
        spec: profile.spec,
        irradiance: g,
        ambientC: settings.ambientC,
      ),
      alignment: sun.isUp
          ? SunAlignment.compute(
              plane,
              sunZenithDeg: sun.zenithDeg,
              sunAzimuthDeg: sun.azimuthDeg,
            )
          : null,
      compass: origin == PlaneOrigin.live ? attitude?.accuracy : null,
      azimuthUncorrected: uncorrected,
    );
  }
}

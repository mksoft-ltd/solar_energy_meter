import '../../solar/domain/device_attitude.dart';
import '../../solar/domain/sky_factor.dart';

enum LocationMode { gps, manual }

/// Where the sky factor comes from.
enum SkySource {
  /// Light sensor (Android) or camera exposure (iPhone) when available.
  sensor,

  /// The user's chosen [SkyCondition].
  manual,
}

/// Which plane the meter reports on.
enum PlaneSource {
  /// The phone's live orientation.
  live,

  /// The active panel profile's saved tilt and direction.
  saved,
}

class AppSettings {
  const AppSettings({
    this.onboarded = false,
    this.locationMode = LocationMode.gps,
    this.manualLat,
    this.manualLon,
    this.manualAltM = 0,
    this.skySource = SkySource.sensor,
    this.manualSky = SkyCondition.clear,
    this.panelFace = PanelFace.back,
    this.planeSource = PlaneSource.live,
    this.ambientC = 20,
    this.albedo = 0.2,
    this.manualDeclinationDeg = 0,
    this.calibrationGains = const <BrightnessSensorKind, double>{},
    this.activeProfileId,
  });

  final bool onboarded;
  final LocationMode locationMode;
  final double? manualLat;
  final double? manualLon;
  final double manualAltM;
  final SkySource skySource;
  final SkyCondition manualSky;
  final PanelFace panelFace;
  final PlaneSource planeSource;

  /// Air temperature used for the panel heat loss, °C.
  final double ambientC;

  /// Ground reflectance (0.2 grass, 0.3 concrete, 0.8 fresh snow).
  final double albedo;

  /// Used only when the platform cannot correct the compass to true north.
  final double manualDeclinationDeg;
  final Map<BrightnessSensorKind, double> calibrationGains;
  final String? activeProfileId;

  bool get hasManualLocation => manualLat != null && manualLon != null;

  double gainFor(BrightnessSensorKind k) => calibrationGains[k] ?? 1.0;

  AppSettings copyWith({
    bool? onboarded,
    LocationMode? locationMode,
    double? manualLat,
    double? manualLon,
    double? manualAltM,
    SkySource? skySource,
    SkyCondition? manualSky,
    PanelFace? panelFace,
    PlaneSource? planeSource,
    double? ambientC,
    double? albedo,
    double? manualDeclinationDeg,
    Map<BrightnessSensorKind, double>? calibrationGains,
    String? activeProfileId,
  }) => AppSettings(
    onboarded: onboarded ?? this.onboarded,
    locationMode: locationMode ?? this.locationMode,
    manualLat: manualLat ?? this.manualLat,
    manualLon: manualLon ?? this.manualLon,
    manualAltM: manualAltM ?? this.manualAltM,
    skySource: skySource ?? this.skySource,
    manualSky: manualSky ?? this.manualSky,
    panelFace: panelFace ?? this.panelFace,
    planeSource: planeSource ?? this.planeSource,
    ambientC: ambientC ?? this.ambientC,
    albedo: albedo ?? this.albedo,
    manualDeclinationDeg: manualDeclinationDeg ?? this.manualDeclinationDeg,
    calibrationGains: calibrationGains ?? this.calibrationGains,
    activeProfileId: activeProfileId ?? this.activeProfileId,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'onboarded': onboarded,
    'locationMode': locationMode.name,
    'manualLat': manualLat,
    'manualLon': manualLon,
    'manualAltM': manualAltM,
    'skySource': skySource.name,
    'manualSky': manualSky.name,
    'panelFace': panelFace.name,
    'planeSource': planeSource.name,
    'ambientC': ambientC,
    'albedo': albedo,
    'manualDeclinationDeg': manualDeclinationDeg,
    'gains': <String, double>{
      for (final MapEntry<BrightnessSensorKind, double> e
          in calibrationGains.entries)
        e.key.name: e.value,
    },
    'activeProfileId': activeProfileId,
  };

  static T _enum<T extends Enum>(List<T> values, Object? name, T fallback) {
    for (final T v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }

  static double? _d(Object? v) => v is num ? v.toDouble() : null;

  static AppSettings fromJson(Object? j) {
    if (j is! Map) return const AppSettings();
    const AppSettings d = AppSettings();
    final Map<BrightnessSensorKind, double> gains =
        <BrightnessSensorKind, double>{};
    final Object? g = j['gains'];
    if (g is Map) {
      for (final BrightnessSensorKind k in BrightnessSensorKind.values) {
        final double? v = _d(g[k.name]);
        if (v != null && v > 0) gains[k] = v;
      }
    }
    return AppSettings(
      onboarded: j['onboarded'] == true,
      locationMode: _enum(
        LocationMode.values,
        j['locationMode'],
        d.locationMode,
      ),
      manualLat: _d(j['manualLat']),
      manualLon: _d(j['manualLon']),
      manualAltM: _d(j['manualAltM']) ?? d.manualAltM,
      skySource: _enum(SkySource.values, j['skySource'], d.skySource),
      manualSky: _enum(SkyCondition.values, j['manualSky'], d.manualSky),
      panelFace: _enum(PanelFace.values, j['panelFace'], d.panelFace),
      planeSource: _enum(PlaneSource.values, j['planeSource'], d.planeSource),
      ambientC: _d(j['ambientC']) ?? d.ambientC,
      albedo: _d(j['albedo']) ?? d.albedo,
      manualDeclinationDeg:
          _d(j['manualDeclinationDeg']) ?? d.manualDeclinationDeg,
      calibrationGains: gains,
      activeProfileId: j['activeProfileId'] is String
          ? j['activeProfileId'] as String
          : null,
    );
  }
}

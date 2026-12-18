/// A completed measuring session: energy the estimate says the panel would
/// have produced while the user measured.
class MeasurementSession {
  const MeasurementSession({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.profileName,
    required this.ratedWatts,
    required this.wattHours,
    required this.peakWatts,
    required this.averageWatts,
    required this.measuredSeconds,
    required this.curve,
    this.note = '',
  });

  final String id;
  final DateTime startedAt;
  final DateTime endedAt;
  final String profileName;
  final double ratedWatts;
  final double wattHours;
  final double peakWatts;
  final double averageWatts;

  /// Seconds actually covered by readings (gaps excluded).
  final int measuredSeconds;

  /// (seconds since start, watts), decimated.
  final List<(double, double)> curve;
  final String note;

  MeasurementSession copyWith({String? note}) => MeasurementSession(
    id: id,
    startedAt: startedAt,
    endedAt: endedAt,
    profileName: profileName,
    ratedWatts: ratedWatts,
    wattHours: wattHours,
    peakWatts: peakWatts,
    averageWatts: averageWatts,
    measuredSeconds: measuredSeconds,
    curve: curve,
    note: note ?? this.note,
  );

  /// JSON cannot hold NaN/Infinity; a session whose totals are non-finite
  /// is refused by the store (curve points are filtered in [toJson]).
  bool get isPersistable =>
      ratedWatts.isFinite &&
      wattHours.isFinite &&
      peakWatts.isFinite &&
      averageWatts.isFinite;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'start': startedAt.millisecondsSinceEpoch,
    'end': endedAt.millisecondsSinceEpoch,
    'profile': profileName,
    'rated': ratedWatts,
    'wh': wattHours,
    'peak': peakWatts,
    'avg': averageWatts,
    'secs': measuredSeconds,
    'curve': <List<double>>[
      for (final (double t, double w) in curve)
        if (t.isFinite && w.isFinite) <double>[t, w],
    ],
    'note': note,
  };

  static MeasurementSession? fromJson(Object? j) {
    if (j is! Map) return null;
    try {
      final List<(double, double)> curve = <(double, double)>[
        for (final Object? p
            in (j['curve'] as List<dynamic>? ?? const <dynamic>[]))
          // One malformed point costs that point, not the whole session.
          if (p is List &&
              p.length == 2 &&
              p[0] is num &&
              p[1] is num &&
              (p[0] as num).isFinite &&
              (p[1] as num).isFinite)
            ((p[0] as num).toDouble(), (p[1] as num).toDouble()),
      ];
      return MeasurementSession(
        id: j['id'] as String,
        startedAt: DateTime.fromMillisecondsSinceEpoch(
          (j['start'] as num).toInt(),
        ),
        endedAt: DateTime.fromMillisecondsSinceEpoch((j['end'] as num).toInt()),
        profileName: j['profile'] as String? ?? '',
        ratedWatts: (j['rated'] as num?)?.toDouble() ?? 0,
        wattHours: (j['wh'] as num).toDouble(),
        peakWatts: (j['peak'] as num?)?.toDouble() ?? 0,
        averageWatts: (j['avg'] as num?)?.toDouble() ?? 0,
        measuredSeconds: (j['secs'] as num?)?.toInt() ?? 0,
        curve: curve,
        note: j['note'] as String? ?? '',
      );
    } on Object {
      return null;
    }
  }
}

/// A single snapshot of the meter.
class SavedReading {
  const SavedReading({
    required this.id,
    required this.time,
    required this.watts,
    required this.irradiance,
    required this.skyFactor,
    required this.skyLabel,
    required this.tiltDeg,
    required this.azimuthDeg,
    required this.sunElevationDeg,
    required this.profileName,
    this.note = '',
  });

  final String id;
  final DateTime time;
  final double watts;
  final double irradiance;
  final double skyFactor;
  final String skyLabel;
  final double tiltDeg;
  final double azimuthDeg;
  final double sunElevationDeg;
  final String profileName;
  final String note;

  /// JSON cannot hold NaN/Infinity; such a reading is refused by the store.
  bool get isPersistable =>
      watts.isFinite &&
      irradiance.isFinite &&
      skyFactor.isFinite &&
      tiltDeg.isFinite &&
      azimuthDeg.isFinite &&
      sunElevationDeg.isFinite;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    't': time.millisecondsSinceEpoch,
    'w': watts,
    'g': irradiance,
    'k': skyFactor,
    'sky': skyLabel,
    'tilt': tiltDeg,
    'az': azimuthDeg,
    'elev': sunElevationDeg,
    'profile': profileName,
    'note': note,
  };

  static SavedReading? fromJson(Object? j) {
    if (j is! Map) return null;
    try {
      return SavedReading(
        id: j['id'] as String,
        time: DateTime.fromMillisecondsSinceEpoch((j['t'] as num).toInt()),
        watts: (j['w'] as num).toDouble(),
        irradiance: (j['g'] as num).toDouble(),
        skyFactor: (j['k'] as num).toDouble(),
        skyLabel: j['sky'] as String? ?? '',
        tiltDeg: (j['tilt'] as num).toDouble(),
        azimuthDeg: (j['az'] as num).toDouble(),
        sunElevationDeg: (j['elev'] as num).toDouble(),
        profileName: j['profile'] as String? ?? '',
        note: j['note'] as String? ?? '',
      );
    } on Object {
      return null;
    }
  }
}

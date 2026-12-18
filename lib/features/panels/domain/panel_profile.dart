import '../../solar/domain/irradiance.dart';
import '../../solar/domain/panel_output.dart';

/// A named array the user owns or is planning: its spec and, optionally,
/// the tilt and direction it is (or will be) mounted at.
class PanelProfile {
  const PanelProfile({
    required this.id,
    required this.name,
    required this.spec,
    this.orientation,
  });

  final String id;
  final String name;
  final PanelSpec spec;
  final PlaneOrientation? orientation;

  /// "8 × 430 W (3.44 kWp)".
  String get summary {
    final double kwp = spec.ratedWattsTotal / 1000;
    final String each = '${spec.ratedWattsPerPanel.round()} W';
    return spec.panelCount == 1
        ? '$each panel'
        : '${spec.panelCount} × $each (${kwp.toStringAsFixed(2)} kWp)';
  }

  PanelProfile copyWith({
    String? name,
    PanelSpec? spec,
    PlaneOrientation? orientation,
    bool clearOrientation = false,
  }) => PanelProfile(
    id: id,
    name: name ?? this.name,
    spec: spec ?? this.spec,
    orientation: clearOrientation ? null : (orientation ?? this.orientation),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'spec': spec.toJson(),
    'orientation': orientation?.toJson(),
  };

  static PanelProfile? fromJson(Object? j) {
    if (j is! Map ||
        j['id'] is! String ||
        j['name'] is! String ||
        j['spec'] is! Map) {
      return null;
    }
    return PanelProfile(
      id: j['id'] as String,
      name: j['name'] as String,
      spec: PanelSpec.fromJson(j['spec'] as Map<dynamic, dynamic>),
      orientation: PlaneOrientation.fromJson(j['orientation']),
    );
  }

  /// Used until the user creates a profile, so the meter always has a spec.
  static const PanelProfile fallback = PanelProfile(
    id: '_default',
    name: 'Typical 400 W panel',
    spec: PanelSpec(),
  );
}

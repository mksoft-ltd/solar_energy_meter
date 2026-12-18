import 'dart:math' as math;

/// Electrical spec of the user's array, as printed on the panel label or
/// datasheet. Defaults are typical for modern mono-crystalline panels.
class PanelSpec {
  const PanelSpec({
    this.ratedWattsPerPanel = 400,
    this.panelCount = 1,
    this.tempCoefficientPctPerC = -0.35,
    this.noctC = 45,
    this.systemLossesPct = 14,
    this.inverterEfficiencyPct = 96,
  });

  /// Peak power per panel at STC (1000 W/m², 25 °C cell), watts.
  final double ratedWattsPerPanel;
  final int panelCount;

  /// Power temperature coefficient, % per °C (negative for silicon).
  final double tempCoefficientPctPerC;

  /// Nominal operating cell temperature, °C.
  final double noctC;

  /// Wiring, soiling, mismatch and other DC losses, % (PVWatts default 14).
  final double systemLossesPct;

  /// Inverter (DC to AC) efficiency, %. 100 means "show DC power".
  final double inverterEfficiencyPct;

  double get ratedWattsTotal => ratedWattsPerPanel * panelCount;

  /// Rated power from area and efficiency (for panels without a watt label).
  static double ratedFromAreaEfficiency(double areaM2, double efficiencyPct) =>
      areaM2 * (efficiencyPct / 100) * 1000;

  PanelSpec copyWith({
    double? ratedWattsPerPanel,
    int? panelCount,
    double? tempCoefficientPctPerC,
    double? noctC,
    double? systemLossesPct,
    double? inverterEfficiencyPct,
  }) => PanelSpec(
    ratedWattsPerPanel: ratedWattsPerPanel ?? this.ratedWattsPerPanel,
    panelCount: panelCount ?? this.panelCount,
    tempCoefficientPctPerC:
        tempCoefficientPctPerC ?? this.tempCoefficientPctPerC,
    noctC: noctC ?? this.noctC,
    systemLossesPct: systemLossesPct ?? this.systemLossesPct,
    inverterEfficiencyPct: inverterEfficiencyPct ?? this.inverterEfficiencyPct,
  );

  /// Validation message, or null when the spec is usable. Every check is
  /// written as `!(min <= x && x <= max)` so NaN fails it.
  String? validate() {
    bool within(double x, double min, double max) => min <= x && x <= max;
    if (!(ratedWattsPerPanel > 0 && ratedWattsPerPanel <= 2000)) {
      return 'Rated power per panel must be between 1 and 2000 W.';
    }
    if (panelCount < 1 || panelCount > 500) {
      return 'Number of panels must be between 1 and 500.';
    }
    if (!within(tempCoefficientPctPerC, -1, 0)) {
      return 'Temperature coefficient must be between -1 and 0 %/°C.';
    }
    if (!within(noctC, 20, 80)) return 'NOCT must be between 20 and 80 °C.';
    if (!within(systemLossesPct, 0, 60)) {
      return 'System losses must be between 0 and 60 %.';
    }
    if (!within(inverterEfficiencyPct, 50, 100)) {
      return 'Inverter efficiency must be between 50 and 100 %.';
    }
    return null;
  }

  Map<String, Object> toJson() => <String, Object>{
    'wp': ratedWattsPerPanel,
    'n': panelCount,
    'gamma': tempCoefficientPctPerC,
    'noct': noctC,
    'loss': systemLossesPct,
    'inv': inverterEfficiencyPct,
  };

  static PanelSpec fromJson(Map<dynamic, dynamic> j) {
    double d(String k, double def) =>
        (j[k] is num) ? (j[k] as num).toDouble() : def;
    const PanelSpec def = PanelSpec();
    return PanelSpec(
      ratedWattsPerPanel: d('wp', def.ratedWattsPerPanel),
      panelCount: (j['n'] is num) ? (j['n'] as num).toInt() : def.panelCount,
      tempCoefficientPctPerC: d('gamma', def.tempCoefficientPctPerC),
      noctC: d('noct', def.noctC),
      systemLossesPct: d('loss', def.systemLossesPct),
      inverterEfficiencyPct: d('inv', def.inverterEfficiencyPct),
    );
  }
}

class PanelOutput {
  const PanelOutput({
    required this.dcWatts,
    required this.acWatts,
    required this.cellTempC,
  });
  final double dcWatts;
  final double acWatts;
  final double cellTempC;

  static const PanelOutput zero = PanelOutput(
    dcWatts: 0,
    acWatts: 0,
    cellTempC: double.nan,
  );
}

/// PVWatts-style simple performance model: power scales linearly with
/// plane irradiance, corrected for cell temperature (NOCT model), then
/// system losses and inverter efficiency are applied.
abstract final class PanelOutputModel {
  static double cellTemperature({
    required double irradiance,
    required double ambientC,
    required double noctC,
  }) => ambientC + (noctC - 20) / 800 * irradiance;

  static PanelOutput compute({
    required PanelSpec spec,
    required double irradiance,
    double ambientC = 20,
  }) {
    final double g = math.max(0.0, irradiance);
    if (g == 0) {
      return PanelOutput(dcWatts: 0, acWatts: 0, cellTempC: ambientC);
    }
    final double tc = cellTemperature(
      irradiance: g,
      ambientC: ambientC,
      noctC: spec.noctC,
    );
    final double tempFactor = 1 + spec.tempCoefficientPctPerC / 100 * (tc - 25);
    final double dcStc =
        spec.ratedWattsTotal * g / 1000 * math.max(0.0, tempFactor);
    final double dc = dcStc * (1 - spec.systemLossesPct / 100);
    final double ac = dc * spec.inverterEfficiencyPct / 100;
    return PanelOutput(dcWatts: dc, acWatts: ac, cellTempC: tc);
  }
}

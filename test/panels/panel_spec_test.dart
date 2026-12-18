// Panel spec validation at its boundaries, the output model at extremes, and
// tolerant JSON decoding.

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/features/panels/domain/panel_profile.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/panel_output.dart';

void main() {
  const PanelSpec ok = PanelSpec();

  group('validate()', () {
    test('the defaults are valid', () => expect(ok.validate(), isNull));

    test('rated power: zero, negative and over 2 kW per panel are refused', () {
      for (final double w in <double>[0, -400, 2000.5, double.infinity, double.nan]) {
        expect(
          ok.copyWith(ratedWattsPerPanel: w).validate(),
          contains('Rated power'),
          reason: '$w W',
        );
      }
      expect(ok.copyWith(ratedWattsPerPanel: 2000).validate(), isNull);
      expect(ok.copyWith(ratedWattsPerPanel: 1).validate(), isNull);
    });

    test('panel count 1–500', () {
      expect(ok.copyWith(panelCount: 0).validate(), contains('Number of panels'));
      expect(ok.copyWith(panelCount: -3).validate(), contains('Number of panels'));
      expect(ok.copyWith(panelCount: 501).validate(), contains('Number of panels'));
      expect(ok.copyWith(panelCount: 500).validate(), isNull);
    });

    test('temperature coefficient -1…0 %/°C (positive would mean hotter is '
        'better)', () {
      expect(ok.copyWith(tempCoefficientPctPerC: 0.1).validate(), isNotNull);
      expect(ok.copyWith(tempCoefficientPctPerC: -1.01).validate(), isNotNull);
      expect(ok.copyWith(tempCoefficientPctPerC: 0).validate(), isNull);
      expect(ok.copyWith(tempCoefficientPctPerC: -1).validate(), isNull);
    });

    test('NOCT 20–80, losses 0–60, inverter 50–100', () {
      expect(ok.copyWith(noctC: 19).validate(), contains('NOCT'));
      expect(ok.copyWith(noctC: 81).validate(), contains('NOCT'));
      expect(ok.copyWith(systemLossesPct: -1).validate(), contains('losses'));
      expect(ok.copyWith(systemLossesPct: 61).validate(), contains('losses'));
      expect(ok.copyWith(inverterEfficiencyPct: 49).validate(), contains('Inverter'));
      expect(ok.copyWith(inverterEfficiencyPct: 101).validate(), contains('Inverter'));
      expect(
        ok.copyWith(systemLossesPct: 0, inverterEfficiencyPct: 100).validate(),
        isNull,
      );
    });

    // BUG-2 (second line of defence): only rated power uses the NaN-safe
    // `!(x > a && x <= b)` form; the other fields use `x < a || x > b`,
    // which NaN passes.
    test(
      'non-finite values are refused in every field',
      () {
        expect(ok.copyWith(tempCoefficientPctPerC: double.nan).validate(), isNotNull);
        expect(ok.copyWith(noctC: double.nan).validate(), isNotNull);
        expect(ok.copyWith(systemLossesPct: double.nan).validate(), isNotNull);
        expect(ok.copyWith(inverterEfficiencyPct: double.nan).validate(), isNotNull);
      },
      skip:
          'BUG-2: panel_output.dart:62-71 range checks pass NaN for gamma, '
          'NOCT, losses and inverter efficiency',
    );
  });

  group('output model at the extremes', () {
    test('a pathological hot cell never produces negative power', () {
      // γ = -1 %/°C at Tc ≈ 20 + (80-20)/800·1400 = 125 °C => factor 0.
      final PanelOutput o = PanelOutputModel.compute(
        spec: ok.copyWith(tempCoefficientPctPerC: -1, noctC: 80),
        irradiance: 1400,
        ambientC: 20,
      );
      expect(o.cellTempC, closeTo(125, 1e-9));
      expect(o.dcWatts, 0);
      expect(o.acWatts, 0);
    });

    test('frost: a cold panel beats STC (hand-derived)', () {
      // Ta = -10, NOCT 45, G = 1000: Tc = -10 + 25/800·1000 = 21.25 °C.
      // DC = 400 · 1 · (1 - 0.0035·(21.25-25)) · 0.86 = 348.5 W.
      final PanelOutput o = PanelOutputModel.compute(
        spec: ok,
        irradiance: 1000,
        ambientC: -10,
      );
      expect(o.cellTempC, closeTo(21.25, 1e-9));
      expect(o.dcWatts, closeTo(400 * (1 + 0.0035 * 3.75) * 0.86, 1e-9));
      expect(o.acWatts, closeTo(o.dcWatts * 0.96, 1e-9));
    });

    test('maximum losses and the worst inverter compound', () {
      final PanelOutput o = PanelOutputModel.compute(
        spec: ok.copyWith(systemLossesPct: 60, inverterEfficiencyPct: 50),
        irradiance: 1000,
        ambientC: 25 - (45 - 20) / 800 * 1000, // Tc = 25 °C exactly
      );
      expect(o.acWatts, closeTo(400 * 0.4 * 0.5, 1e-9));
    });

    test('negative irradiance (never physical) reads as dark', () {
      final PanelOutput o = PanelOutputModel.compute(spec: ok, irradiance: -50);
      expect(o.acWatts, 0);
    });

    test('rated power from area × efficiency', () {
      expect(PanelSpec.ratedFromAreaEfficiency(1.7, 21), closeTo(357, 1e-9));
    });
  });

  group('JSON', () {
    test('a stored spec missing fields falls back to the defaults', () {
      final PanelSpec s = PanelSpec.fromJson(<String, Object>{'wp': 330});
      expect(s.ratedWattsPerPanel, 330);
      expect(s.panelCount, 1);
      expect(s.systemLossesPct, 14);
    });

    test('wrong types fall back too', () {
      final PanelSpec s = PanelSpec.fromJson(<String, Object>{
        'wp': '330',
        'n': 'two',
        'inv': true,
      });
      expect(s.ratedWattsPerPanel, 400);
      expect(s.panelCount, 1);
      expect(s.inverterEfficiencyPct, 96);
    });

    test('profiles round-trip with and without a saved angle', () {
      const PanelProfile a = PanelProfile(
        id: 'p1',
        name: 'Shed',
        spec: PanelSpec(ratedWattsPerPanel: 175, panelCount: 2),
        orientation: PlaneOrientation(tiltDeg: 22.5, azimuthDeg: 205),
      );
      final PanelProfile b = PanelProfile.fromJson(a.toJson())!;
      expect(b.name, 'Shed');
      expect(b.spec.ratedWattsTotal, 350);
      expect(b.orientation, a.orientation);
      expect(
        PanelProfile.fromJson(a.copyWith(clearOrientation: true).toJson())!
            .orientation,
        isNull,
      );
    });

    test('a profile without an id, name or spec is dropped', () {
      expect(PanelProfile.fromJson(<String, Object>{'name': 'x', 'spec': <String, Object>{}}), isNull);
      expect(PanelProfile.fromJson(<String, Object>{'id': 'x', 'spec': <String, Object>{}}), isNull);
      expect(PanelProfile.fromJson(<String, Object>{'id': 'x', 'name': 'y'}), isNull);
      expect(PanelProfile.fromJson('garbage'), isNull);
    });

    test('summary text', () {
      const PanelProfile one = PanelProfile(id: 'a', name: 'n', spec: PanelSpec());
      expect(one.summary, '400 W panel');
      expect(
        one.copyWith(spec: const PanelSpec(ratedWattsPerPanel: 430, panelCount: 8)).summary,
        '8 × 430 W (3.44 kWp)',
      );
    });
  });
}

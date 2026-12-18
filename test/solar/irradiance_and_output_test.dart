// Clear-sky model, plane-of-array geometry, panel output, energy
// integration and daily yield.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/features/solar/domain/daily_yield.dart';
import 'package:solar_energy_meter/features/solar/domain/energy_integrator.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/panel_output.dart';
import 'package:solar_energy_meter/features/solar/domain/solar_position.dart';

SunPosition sunAt(double zenith, double azimuth) => SunPosition(
  zenithDeg: zenith,
  azimuthDeg: azimuth,
  declinationDeg: 0,
  equationOfTimeMin: 0,
  earthSunDistanceAu: 1,
);

void main() {
  group('ClearSkyModel', () {
    test('Kasten-Young air mass: ~1 overhead, 1.5 at 48.19°, ~2 at 60°', () {
      expect(ClearSkyModel.airMass(0), closeTo(1.0, 0.001));
      expect(ClearSkyModel.airMass(48.19), closeTo(1.5, 0.003));
      expect(ClearSkyModel.airMass(60), closeTo(1.994, 0.002));
      expect(ClearSkyModel.airMass(90), double.infinity);
    });

    test('altitude lowers the air mass by the pressure ratio', () {
      expect(
        ClearSkyModel.airMass(0, altitudeM: 1000),
        closeTo(math.exp(-1000 / 8434.5), 0.001),
      );
    });

    test(
      'beam irradiance at AM1.5 sea level is ~850 W/m² (PVEducation: 1.353·0.7^(AM^0.678))',
      () {
        final ClearSky s = ClearSkyModel.compute(sunAt(48.19, 180));
        expect(s.dni, closeTo(851, 3));
        expect(s.dhi, closeTo(0.1 * s.dni, 1e-9));
        expect(
          s.ghi,
          closeTo(s.dni * math.cos(48.19 * math.pi / 180) + s.dhi, 1e-9),
        );
      },
    );

    test('overhead sun at sea level gives ~1040 W/m² beam', () {
      expect(
        ClearSkyModel.compute(sunAt(0, 180)).dni,
        closeTo(1361 * math.pow(0.7, 1.0), 5),
      );
    });

    test('higher sites get more beam', () {
      final double sea = ClearSkyModel.compute(sunAt(40, 180)).dni;
      final double hill = ClearSkyModel.compute(
        sunAt(40, 180),
        altitudeM: 2000,
      ).dni;
      expect(hill, greaterThan(sea * 1.05));
    });

    test('no irradiance with the sun down', () {
      final ClearSky s = ClearSkyModel.compute(sunAt(95, 180));
      expect(s.ghi, 0);
      expect(s.dni, 0);
    });
  });

  group('PlaneOfArray', () {
    final SunPosition sun = sunAt(40, 160);
    final ClearSky sky = ClearSkyModel.compute(sun);

    test(
      'a plane facing the sun receives the full beam plus diffuse and ground light',
      () {
        final PlaneIrradiance p = PlaneOfArray.compute(
          sun: sun,
          sky: sky,
          plane: const PlaneOrientation(tiltDeg: 40, azimuthDeg: 160),
        );
        expect(p.incidenceDeg, closeTo(0, 1e-6));
        expect(p.beam, closeTo(sky.dni, 1e-6));
        final double c = math.cos(40 * math.pi / 180);
        expect(p.diffuse, closeTo(sky.dhi * (1 + c) / 2, 1e-9));
        expect(p.reflected, closeTo(sky.ghi * 0.2 * (1 - c) / 2, 1e-9));
      },
    );

    test('a horizontal plane receives exactly GHI', () {
      final PlaneIrradiance p = PlaneOfArray.compute(
        sun: sun,
        sky: sky,
        plane: const PlaneOrientation(tiltDeg: 0, azimuthDeg: 0),
      );
      expect(p.total, closeTo(sky.ghi, 1e-6));
    });

    test(
      'a wall facing away from the sun gets no beam, only half-sky diffuse and ground light',
      () {
        final PlaneIrradiance p = PlaneOfArray.compute(
          sun: sun,
          sky: sky,
          plane: const PlaneOrientation(tiltDeg: 90, azimuthDeg: 340),
        );
        expect(p.beam, 0);
        expect(p.incidenceDeg, greaterThan(90));
        expect(p.total, closeTo(sky.dhi / 2 + sky.ghi * 0.2 / 2, 1e-6));
      },
    );

    test('beam follows the cosine of the incidence angle', () {
      final PlaneIrradiance p = PlaneOfArray.compute(
        sun: sunAt(0, 180),
        sky: ClearSkyModel.compute(sunAt(0, 180)),
        plane: const PlaneOrientation(tiltDeg: 60, azimuthDeg: 90),
      );
      expect(p.incidenceDeg, closeTo(60, 1e-6));
      expect(
        p.beam,
        closeTo(ClearSkyModel.compute(sunAt(0, 180)).dni * 0.5, 1e-6),
      );
    });

    test(
      'normal <-> tilt/azimuth round trip, including south/east/west and flat',
      () {
        for (final PlaneOrientation o in const <PlaneOrientation>[
          PlaneOrientation(tiltDeg: 35, azimuthDeg: 180),
          PlaneOrientation(tiltDeg: 90, azimuthDeg: 90),
          PlaneOrientation(tiltDeg: 10, azimuthDeg: 270),
          PlaneOrientation(tiltDeg: 120, azimuthDeg: 5),
        ]) {
          final PlaneOrientation r = PlaneOrientation.fromNormal(o.normal);
          expect(r.tiltDeg, closeTo(o.tiltDeg, 1e-9));
          expect(r.azimuthDeg, closeTo(o.azimuthDeg, 1e-9));
        }
        expect(
          PlaneOrientation.fromNormal(
            const PlaneOrientation(tiltDeg: 0, azimuthDeg: 0).normal,
            fallbackAzimuth: 123,
          ).azimuthDeg,
          123,
        );
      },
    );
  });

  group('PanelOutputModel', () {
    const PanelSpec spec = PanelSpec(
      ratedWattsPerPanel: 400,
      panelCount: 10,
      tempCoefficientPctPerC: -0.35,
      noctC: 45,
      systemLossesPct: 14,
      inverterEfficiencyPct: 96,
    );

    test('at STC (1000 W/m², 25 °C cell) gives rated power less losses', () {
      // Ambient chosen so the NOCT model puts the cell at exactly 25 °C.
      final PanelOutput o = PanelOutputModel.compute(
        spec: spec,
        irradiance: 1000,
        ambientC: 25 - 25 * 1000 / 800,
      );
      expect(o.cellTempC, closeTo(25, 1e-9));
      expect(o.dcWatts, closeTo(4000 * 0.86, 1e-6));
      expect(o.acWatts, closeTo(4000 * 0.86 * 0.96, 1e-6));
    });

    test('hot cells lose power by the temperature coefficient', () {
      final PanelOutput o = PanelOutputModel.compute(
        spec: spec,
        irradiance: 1000,
        ambientC: 25,
      );
      expect(o.cellTempC, closeTo(56.25, 1e-9));
      expect(o.dcWatts, closeTo(4000 * (1 - 0.0035 * 31.25) * 0.86, 1e-6));
    });

    test('power scales with irradiance and is zero in the dark', () {
      final double half = PanelOutputModel.compute(
        spec: spec,
        irradiance: 500,
        ambientC: 0,
      ).acWatts;
      expect(half, greaterThan(0));
      expect(PanelOutputModel.compute(spec: spec, irradiance: 0).acWatts, 0);
      expect(PanelOutputModel.compute(spec: spec, irradiance: -5).acWatts, 0);
    });

    test('rated power from area and efficiency', () {
      expect(
        PanelSpec.ratedFromAreaEfficiency(1.95, 21.5),
        closeTo(419.25, 1e-9),
      );
    });

    test('spec validation and JSON round trip', () {
      expect(spec.validate(), isNull);
      expect(spec.copyWith(panelCount: 0).validate(), isNotNull);
      expect(spec.copyWith(tempCoefficientPctPerC: 0.2).validate(), isNotNull);
      final PanelSpec back = PanelSpec.fromJson(spec.toJson());
      expect(back.ratedWattsTotal, 4000);
      expect(back.systemLossesPct, 14);
    });
  });

  group('EnergyIntegrator', () {
    final DateTime t0 = DateTime.utc(2026, 6, 21, 12);

    test('constant 1 kW for an hour is 1 kWh', () {
      final EnergyIntegrator e = EnergyIntegrator();
      for (int s = 0; s <= 3600; s++) {
        e.add(t0.add(Duration(seconds: s)), 1000);
      }
      expect(e.wattHours, closeTo(1000, 1e-6));
      expect(e.measuredDuration, const Duration(hours: 1));
      expect(e.averageWatts, closeTo(1000, 1e-6));
      expect(e.peakWatts, 1000);
      expect(e.curve.length, lessThanOrEqualTo(360));
    });

    test('a linear ramp integrates exactly (trapezoid rule)', () {
      final EnergyIntegrator e = EnergyIntegrator();
      for (int s = 0; s <= 600; s++) {
        e.add(t0.add(Duration(seconds: s)), s.toDouble());
      }
      // Area of a triangle: 0.5 * 600 s * 600 W = 180000 J = 50 Wh.
      expect(e.wattHours, closeTo(50, 1e-6));
    });

    test(
      'a gap longer than maxGap adds nothing (app was in the background)',
      () {
        final EnergyIntegrator e = EnergyIntegrator();
        e.add(t0, 1000);
        e.add(t0.add(const Duration(seconds: 5)), 1000);
        e.add(t0.add(const Duration(minutes: 10)), 1000);
        e.add(t0.add(const Duration(minutes: 10, seconds: 5)), 1000);
        expect(e.wattHours, closeTo(1000 * 10 / 3600, 1e-9));
        expect(e.measuredDuration, const Duration(seconds: 10));
      },
    );

    test('out-of-order and non-finite samples are ignored or zeroed', () {
      final EnergyIntegrator e = EnergyIntegrator();
      e.add(t0, 100);
      e.add(t0.subtract(const Duration(seconds: 1)), 1e9);
      e.add(t0.add(const Duration(seconds: 1)), double.nan);
      expect(e.wattHours, closeTo(50 / 3600, 1e-9));
      expect(e.peakWatts, 100);
    });
  });

  group('DailyYieldCalculator', () {
    const PanelSpec spec = PanelSpec(
      ratedWattsPerPanel: 1000,
      panelCount: 1,
      systemLossesPct: 0,
      inverterEfficiencyPct: 100,
    );

    test('equator at the equinox: ~12 h of sun, horizontal plane', () {
      final DailyYield y = DailyYieldCalculator.forPlane(
        day: DateTime.utc(2025, 3, 20),
        latitudeDeg: 0,
        longitudeDeg: 0,
        plane: const PlaneOrientation(tiltDeg: 0, azimuthDeg: 180),
        spec: spec,
      );
      final Duration daylight = y.sunset!.difference(y.sunrise!);
      expect(daylight.inMinutes, inInclusiveRange(12 * 60 - 5, 12 * 60 + 15));
      // Clear-sky GHI integrates to roughly 7 kWh/m² at the equator; with
      // a 1 kWp panel warming up that becomes ~6 kWh.
      expect(y.kWh, inInclusiveRange(5, 8));
    });

    test('in the UK a south-facing roof out-yields a north-facing one', () {
      double kwh(double az) => DailyYieldCalculator.forPlane(
        day: DateTime.utc(2025, 4, 15),
        latitudeDeg: 51.5,
        longitudeDeg: -0.1,
        plane: PlaneOrientation(tiltDeg: 35, azimuthDeg: az),
        spec: spec,
      ).kWh;
      expect(kwh(180), greaterThan(kwh(0) * 1.4));
    });

    test('polar night yields nothing', () {
      final DailyYield y = DailyYieldCalculator.forPlane(
        day: DateTime.utc(2025, 12, 21),
        latitudeDeg: 80,
        longitudeDeg: 15,
        plane: const PlaneOrientation(tiltDeg: 60, azimuthDeg: 180),
        spec: spec,
      );
      expect(y.kWh, 0);
      expect(y.sunrise, isNull);
    });

    test('best fixed orientation faces the equator', () {
      final BestOrientation north = DailyYieldCalculator.bestForDay(
        day: DateTime.utc(2025, 3, 20),
        latitudeDeg: 51.5,
        longitudeDeg: 0,
      );
      expect(north.plane.azimuthDeg, 180);
      expect(north.plane.tiltDeg, inInclusiveRange(35, 60));
      final BestOrientation south = DailyYieldCalculator.bestForDay(
        day: DateTime.utc(2025, 3, 20),
        latitudeDeg: -33.9,
        longitudeDeg: 151.2,
      );
      expect(south.plane.azimuthDeg, 0);
    });
  });
}

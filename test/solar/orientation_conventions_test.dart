// Orientation conventions: the same physical pose must give the same panel
// plane whether it arrives the Android way (ENU, device->world matrix,
// magnetic north) or the iPhone way (CoreMotion NWU, matrix in the other
// sense, true north). A convention slip here silently mirrors every compass
// reading, so each test states the pose in plain words and checks the
// answer a person holding the phone would give.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/features/solar/domain/device_attitude.dart';
import 'package:solar_energy_meter/features/solar/domain/irradiance.dart';
import 'package:solar_energy_meter/features/solar/domain/vec3.dart';

import '../helpers/fakes.dart';

void main() {
  group('Android and iPhone agree on every pose', () {
    // A spread of real-world poses: flat-ish roofs to walls, every compass
    // direction, phone rotated any way in its own plane.
    final List<(double, double, double)> poses = <(double, double, double)>[
      for (final double tilt in <double>[5, 20, 35, 60, 90, 120])
        for (final double az in <double>[0, 45, 135, 180, 225, 300])
          for (final double roll in <double>[0, 90, 200])
            (tilt, az, roll),
    ];

    test('screen face ("Lay on panel")', () {
      for (final (double tilt, double az, double roll) in poses) {
        final Mat3 pose = poseWithScreen(
          PlaneOrientation(tiltDeg: tilt, azimuthDeg: az),
          rollDeg: roll,
        );
        final PlaneOrientation a = DeviceAttitude.resolve(
          androidAttitude(pose),
        ).plane(PanelFace.screen);
        final PlaneOrientation i = DeviceAttitude.resolve(
          iosAttitude(pose),
        ).plane(PanelFace.screen);
        final String why = 'tilt $tilt az $az roll $roll';
        expect(a.tiltDeg, closeTo(tilt, 1e-6), reason: why);
        expect(angleDiff(a.azimuthDeg, az), closeTo(0, 1e-6), reason: why);
        expect(i.tiltDeg, closeTo(tilt, 1e-6), reason: why);
        expect(angleDiff(i.azimuthDeg, az), closeTo(0, 1e-6), reason: why);
      }
    });

    test('back face ("Aim the back") is the exact opposite of the screen', () {
      for (final (double tilt, double az, double roll) in poses) {
        final Mat3 pose = poseWithScreen(
          PlaneOrientation(tiltDeg: tilt, azimuthDeg: az),
          rollDeg: roll,
        );
        for (final RawAttitude raw in <RawAttitude>[
          androidAttitude(pose),
          iosAttitude(pose),
        ]) {
          final PlaneOrientation back = DeviceAttitude.resolve(
            raw,
          ).plane(PanelFace.back);
          final String why = 'tilt $tilt az $az roll $roll ${raw.worldFrame}';
          // Hand-derived: the opposite normal has tilt 180 - t and faces
          // the opposite compass direction.
          expect(back.tiltDeg, closeTo(180 - tilt, 1e-6), reason: why);
          expect(
            angleDiff(back.azimuthDeg, az + 180),
            closeTo(0, 1e-6),
            reason: why,
          );
        }
      }
    });

    test(
      'aiming the back at a 60° south-facing slope: the screen faces the '
      'user (north), tipped 30° towards the ground',
      () {
        // Screen normal: north, 30° below the horizon => tilt 120, az 0.
        // The back is its opposite: tilt 60, facing south (hand-derived).
        final Mat3 pose = poseWithScreen(
          const PlaneOrientation(tiltDeg: 120, azimuthDeg: 0),
        );
        for (final RawAttitude raw in <RawAttitude>[
          androidAttitude(pose),
          iosAttitude(pose),
        ]) {
          final PlaneOrientation back = DeviceAttitude.resolve(
            raw,
          ).plane(PanelFace.back);
          expect(back.tiltDeg, closeTo(60, 1e-6));
          expect(back.azimuthDeg, closeTo(180, 1e-6));
        }
      },
    );

    test('iOS true-north frame never has the declination added', () {
      final Mat3 pose = poseWithScreen(
        const PlaneOrientation(tiltDeg: 40, azimuthDeg: 100),
      );
      final PlaneOrientation p = DeviceAttitude.resolve(
        iosAttitude(pose),
      ).plane(PanelFace.screen, declinationDeg: 12);
      expect(p.azimuthDeg, closeTo(100, 1e-6));
    });

    test('iOS magnetic frame (location denied) does get the declination', () {
      final Mat3 pose = poseWithScreen(
        const PlaneOrientation(tiltDeg: 40, azimuthDeg: 100),
      );
      final PlaneOrientation p = DeviceAttitude.resolve(
        iosAttitude(pose, trueNorth: false),
      ).plane(PanelFace.screen, declinationDeg: -3);
      expect(p.azimuthDeg, closeTo(97, 1e-6));
    });

    test('Android declination wraps through north', () {
      final Mat3 pose = poseWithScreen(
        const PlaneOrientation(tiltDeg: 40, azimuthDeg: 358),
      );
      final PlaneOrientation p = DeviceAttitude.resolve(
        androidAttitude(pose),
      ).plane(PanelFace.screen, declinationDeg: 5);
      expect(p.azimuthDeg, closeTo(3, 1e-6));
    });
  });

  group('matrix-sense detection under real sensor noise', () {
    // iOS sends gravity and the attitude matrix from separate CoreMotion
    // fields, so they can disagree slightly. The code picks M or its
    // transpose by which one sends gravity to "down"; a wrong pick mirrors
    // the compass. Measured 2026-12-18 with 0.5° of gravity noise: at 3°
    // tilt some poses mis-pick by 15°; from 5° up the worst error stays
    // under 3°. Below 2° the UI shows "Flat" and ignores direction. iOS
    // derives gravity from the same fusion filter as the attitude, so real
    // disagreement should be far below 0.5° (real-device checklist item).
    test('0.5° of gravity noise never flips the compass for tilts ≥ 5°', () {
      final double noise = math.sin(deg2rad(0.5));
      double worst = 0;
      for (final double tilt in <double>[5, 10, 20, 45, 80]) {
        for (double az = 0; az < 360; az += 15) {
          for (double roll = 0; roll < 360; roll += 30) {
            final Mat3 pose = poseWithScreen(
              PlaneOrientation(tiltDeg: tilt, azimuthDeg: az),
              rollDeg: roll,
            );
            final Vec3 g = pose.transpose().apply(Vec3.down);
            for (final Vec3 d in const <Vec3>[
              Vec3(1, 0, 0),
              Vec3(0, 1, 0),
              Vec3(-1, 0, 0),
              Vec3(0, -1, 0),
            ]) {
              final Vec3 gn = (g + d.scale(noise)).normalized();
              for (final Mat3 sent in <Mat3>[pose, pose.transpose()]) {
                final PlaneOrientation p = DeviceAttitude.resolve(
                  RawAttitude(
                    matrix: sent,
                    gravity: gn,
                    worldFrame: 'ENU',
                    trueNorth: true,
                    accuracy: CompassAccuracy.high,
                  ),
                ).plane(PanelFace.screen);
                worst = math.max(worst, angleDiff(p.azimuthDeg, az).abs());
              }
            }
          }
        }
      }
      expect(worst, lessThan(3));
    });
  });

  group('channel payload robustness', () {
    test('accuracy codes outside 0–3 are clamped, not thrown', () {
      final Map<String, Object> e = <String, Object>{
        'm': Mat3.identity.m,
        'g': <double>[0, 0, -1],
        'frame': 'ENU',
        'north': 'magnetic',
        'accuracy': -1,
      };
      expect(
        RawAttitude.fromChannel(e)!.accuracy,
        CompassAccuracy.unreliable,
      );
      e['accuracy'] = 7;
      expect(RawAttitude.fromChannel(e)!.accuracy, CompassAccuracy.high);
    });

    test('missing accuracy reads as unreliable (shows the calibrate banner)', () {
      expect(
        RawAttitude.fromChannel(<String, Object>{
          'm': Mat3.identity.m,
          'g': <double>[0, 0, -1],
        })!.accuracy,
        CompassAccuracy.unreliable,
      );
    });

    test('"north" is read as the string the native side sends', () {
      // Both bridges send strings ("true" / "magnetic"), never a bool.
      Map<String, Object> e(Object north) => <String, Object>{
        'm': Mat3.identity.m,
        'g': <double>[0, 0, -1],
        'frame': 'NWU',
        'north': north,
      };
      expect(RawAttitude.fromChannel(e('true'))!.trueNorth, isTrue);
      expect(RawAttitude.fromChannel(e('magnetic'))!.trueNorth, isFalse);
    });

    test('an unknown frame name is treated as ENU', () {
      expect(
        RawAttitude.fromChannel(<String, Object>{
          'm': Mat3.identity.m,
          'g': <double>[0, 0, -1],
          'frame': 'XYZ',
        })!.worldFrame,
        'ENU',
      );
    });

    test('wrong-length gravity is rejected', () {
      expect(
        RawAttitude.fromChannel(<String, Object>{
          'm': Mat3.identity.m,
          'g': <double>[0, -1],
        }),
        isNull,
      );
    });
  });

  group('sun alignment hints', () {
    test('a flat panel is never told to turn (it has no direction)', () {
      final SunAlignment a = SunAlignment.compute(
        const PlaneOrientation(tiltDeg: 1, azimuthDeg: 90),
        sunZenithDeg: 40,
        sunAzimuthDeg: 200,
      );
      expect(a.turnDeg, 0);
      expect(a.tiltChangeDeg, closeTo(39, 1e-9));
    });

    test('turn direction takes the short way round through north', () {
      // Facing 350°, sun at 10°: turn 20° clockwise, not 340° anticlockwise.
      final SunAlignment a = SunAlignment.compute(
        const PlaneOrientation(tiltDeg: 30, azimuthDeg: 350),
        sunZenithDeg: 60,
        sunAzimuthDeg: 10,
      );
      expect(a.turnDeg, closeTo(20, 1e-9));
      // Hand-derived offset: angle between normals (30°,350°) and (60°,10°).
      final double expected = rad2deg(
        math.acos(
          math.cos(deg2rad(30)) * math.cos(deg2rad(60)) +
              math.sin(deg2rad(30)) *
                  math.sin(deg2rad(60)) *
                  math.cos(deg2rad(20)),
        ),
      );
      expect(a.offsetDeg, closeTo(expected, 1e-9));
    });

    test('facing the sun exactly: zero offset', () {
      final SunAlignment a = SunAlignment.compute(
        const PlaneOrientation(tiltDeg: 50, azimuthDeg: 170),
        sunZenithDeg: 50,
        sunAzimuthDeg: 170,
      );
      expect(a.offsetDeg, closeTo(0, 1e-6));
      expect(a.turnDeg, closeTo(0, 1e-9));
      expect(a.tiltChangeDeg, closeTo(0, 1e-9));
    });
  });
}

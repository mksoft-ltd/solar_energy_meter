import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Plain-language description of the estimate and its limits.
class HowItWorksScreen extends StatelessWidget {
  const HowItWorksScreen({super.key});

  /// The sections for [platform]. Section 4 names only the brightness
  /// sensor this platform has: the iPhone build reads the camera's exposure
  /// and has no light-sensor path; the Android build reads the light sensor
  /// and never opens the camera. Neither may name the other platform
  /// (Apple 2.3.10; Play copy never mentions the camera).
  static List<(String, String)> sectionsFor(
    TargetPlatform platform,
  ) => <(String, String)>[
    ..._modelSections,
    if (platform == TargetPlatform.iOS) _brightnessIos else _brightnessAndroid,
    ..._outputSections,
  ];

  static const (String, String) _brightnessIos = (
    '4. How bright is it really?',
    'The camera\'s automatic exposure measures how bright it is, compared with what a clear sky would '
        'give. That "sky factor" scales the estimate down for cloud, haze and shade. No photo is taken: '
        'only the exposure settings are read. In direct sun the camera often hits its limit; the app then '
        'assumes clear sun. With the camera turned off in Settings, or camera access refused, you can '
        'choose the sky condition by hand.',
  );

  static const (String, String) _brightnessAndroid = (
    '4. How bright is it really?',
    'The phone\'s light sensor measures how bright it is, compared with what a clear sky would give. '
        'That "sky factor" scales the estimate down for cloud, haze and shade. In direct sun a light '
        'sensor often hits its limit; the app then assumes clear sun. On a phone without a light sensor, '
        'or with it turned off in Settings, you can choose the sky condition by hand.',
  );

  static const List<(String, String)> _modelSections = <(String, String)>[
    (
      '1. Where is the sun?',
      'From your location and the time, the app calculates the sun\'s height and direction with the '
          'NOAA solar position method, accurate to about a hundredth of a degree.',
    ),
    (
      '2. How strong is clear-sky sunlight?',
      'A standard clear-sky model estimates the direct beam and the light scattered by the sky, allowing '
          'for how much air the sunlight passes through and your altitude. Real cloudless days vary by '
          'roughly ±15% with haze, dust and humidity.',
    ),
    (
      '3. How much lands on the panel?',
      'The phone\'s motion sensors and compass give the angle of the surface you are pointing at. '
          'The app adds up the direct beam at that angle, the sky light the surface can see and the light '
          'reflected from the ground.',
    ),
  ];

  static const List<(String, String)> _outputSections = <(String, String)>[
    (
      '5. What would the panels produce?',
      'Your panel\'s rated power is scaled by the sunlight on it, reduced for cell temperature (hot panels '
          'produce less), system losses and inverter efficiency. Energy in a session is the power added '
          'up over time while the app is open.',
    ),
    (
      'Limits',
      'A phone is not a pyranometer. Its sensors are not calibrated for sunlight, see a different range '
          'of colours from a solar cell, and are easily shaded by your hand or body. The compass can be '
          'thrown off by metal, including the panel frame. Use the readings to compare spots, angles and '
          'times, not as a measurement of what an installation will produce. For a system design, use a '
          'professional survey.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('How the estimate works')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpace.md),
        children: <Widget>[
          for (final (String title, String body) in sectionsFor(
            defaultTargetPlatform,
          )) ...<Widget>[
            Text(title, style: t.titleMedium),
            const SizedBox(height: AppSpace.xs),
            Text(body, style: t.bodyMedium),
            const SizedBox(height: AppSpace.lg),
          ],
        ],
      ),
    );
  }
}

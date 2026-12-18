// Screenshot mode swaps in fake sensors, a frozen clock and seeded data. It
// must never be reachable in a store build, even if someone passes
// --dart-define=SCREENSHOT_MODE=true to a release build by mistake.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/screenshot/screenshot_mode.dart';

void main() {
  test('screenshot mode is off in a normal test run', () {
    expect(screenshotModeEnabled, isFalse);
  });

  test('the switch is ANDed with !kReleaseMode (read from source, since '
      'tests cannot run in release mode)', () {
    final String src = File(
      'lib/core/screenshot/screenshot_mode.dart',
    ).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
    expect(
      src,
      contains(
        "bool get screenshotModeEnabled => _requested && !kReleaseMode;",
      ),
    );
    expect(src, contains("bool.fromEnvironment('SCREENSHOT_MODE')"));
  });
}

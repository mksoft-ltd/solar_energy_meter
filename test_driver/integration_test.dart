// Host side of `flutter drive` for integration_test/screenshots_test.dart:
// writes each binding.takeScreenshot() to $SCREENSHOT_OUT/<name>.png
// (default build/screenshots). store-publisher points SCREENSHOT_OUT at a
// per-device directory, since each store wants one set per screen size.
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() {
  final String out =
      Platform.environment['SCREENSHOT_OUT'] ?? 'build/screenshots';
  return integrationDriver(
    onScreenshot:
        (String name, List<int> bytes, [Map<String, Object?>? args]) async {
          final File f = File('$out/$name.png')..createSync(recursive: true);
          f.writeAsBytesSync(bytes);
          return true;
        },
  );
}

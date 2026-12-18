// "Rate the app" on iOS opens apps.apple.com/app/id<appStoreId>: a
// placeholder or a typo ships a broken link (monetisation audit must-fix).

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_energy_meter/core/constants/app_constants.dart';

void main() {
  test('the App Store id is a real numeric App Store Connect id', () {
    expect(AppConstants.appStoreId, matches(RegExp(r'^[0-9]{9,10}$')));
    expect(AppConstants.appStoreIdIsPlaceholder, isFalse);
  });

  test('it is this app\'s App Store Connect record', () {
    expect(AppConstants.appStoreId, '6848908797');
  });
}

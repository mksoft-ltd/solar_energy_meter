import 'package:flutter/foundation.dart';

/// Debug-only logging. Nothing is logged in release builds and nothing ever
/// leaves the device (no crash reporting or analytics, by design).
void appLog(String message) {
  if (kDebugMode) debugPrint('[solar] $message');
}

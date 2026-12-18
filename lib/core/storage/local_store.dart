import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_log.dart';

/// Key-value persistence for everything the app keeps: settings, panel
/// profiles, saved sessions and readings, review-prompt bookkeeping.
/// Everything stays on the phone; nothing is synced or sent.
class LocalStore {
  LocalStore(this._prefs);
  final SharedPreferences _prefs;

  bool? getBool(String key) => _prefs.getBool(key);
  Future<bool> setBool(String key, bool value) => _prefs.setBool(key, value);
  int? getInt(String key) => _prefs.getInt(key);
  Future<bool> setInt(String key, int value) => _prefs.setInt(key, value);
  String? getString(String key) => _prefs.getString(key);
  Future<bool> setString(String key, String value) =>
      _prefs.setString(key, value);
  Future<bool> remove(String key) => _prefs.remove(key);

  Object? readJson(String key) {
    final String? raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } on FormatException {
      appLog('Corrupt JSON at $key');
      return null;
    }
  }

  Future<bool> writeJson(String key, Object value) =>
      _prefs.setString(key, jsonEncode(value));
}

abstract final class StoreKeys {
  static const String settings = 'settings.v1';
  static const String profiles = 'profiles.v1';
  static const String sessions = 'sessions.v1';
  static const String readings = 'readings.v1';
  static const String lastFix = 'location.lastFix.v1';

  static const String reviewFirstUse = 'review.firstUse';
  static const String reviewLaunches = 'review.launches';
  static const String reviewLastAsked = 'review.lastAsked';
  static const String reviewAsks = 'review.asks';
}

/// Overridden in main() with the real SharedPreferences instance.
final Provider<LocalStore> localStoreProvider = Provider<LocalStore>(
  (Ref ref) =>
      throw UnimplementedError('localStoreProvider must be overridden'),
);

/// Injectable clock (tests, screenshot mode).
final Provider<DateTime Function()> clockProvider =
    Provider<DateTime Function()>((Ref ref) => DateTime.now);

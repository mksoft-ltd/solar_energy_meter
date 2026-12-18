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
      writeEncoded(key, encode(value));

  /// Encodes [value] for [writeEncoded]. Throws (JsonUnsupportedObjectError)
  /// on anything JSON cannot hold, including NaN and Infinity, so callers
  /// encode FIRST and only then change in-memory state: a failed encode must
  /// leave both state and storage as they were.
  static String encode(Object value) => jsonEncode(value);

  Future<bool> writeEncoded(String key, String json) =>
      _prefs.setString(key, json);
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

/// Injectable clock (tests, screenshot mode). Wall time: use it to LABEL
/// things (when a reading was taken), never to measure how long something
/// took, because the user or network time can step it backwards.
final Provider<DateTime Function()> clockProvider =
    Provider<DateTime Function()>((Ref ref) => DateTime.now);

/// Monotonic elapsed time since this provider was first read. Durations
/// (energy integration, session length) come from here, so a wall-clock
/// step cannot freeze or inflate them. Overridden in tests with a clock that
/// follows fake time.
final Provider<Duration Function()> monotonicClockProvider =
    Provider<Duration Function()>((Ref ref) {
      final Stopwatch sw = Stopwatch()..start();
      return () => sw.elapsed;
    });

import 'package:shared_preferences/shared_preferences.dart';

import '../models/streak.dart';

/// Persistence boundary for the daily streak. Shared Preferences is the
/// production implementation; tests use [InMemoryStreakStore].
abstract class StreakStore {
  Future<Streak> load();
  Future<void> save(Streak streak);
}

class SharedPreferencesStreakStore implements StreakStore {
  SharedPreferencesStreakStore(this._preferences);

  static const _currentKey = 'streak_current';
  static const _longestKey = 'streak_longest';
  static const _lastCompletedKey = 'streak_last_completed';

  final SharedPreferences _preferences;

  @override
  Future<Streak> load() async => Streak(
    current: _readInt(_currentKey),
    longest: _readInt(_longestKey),
    lastCompletedDate: _parseDate(_readString(_lastCompletedKey)),
  );

  @override
  Future<void> save(Streak streak) async {
    await _preferences.setInt(_currentKey, streak.current);
    await _preferences.setInt(_longestKey, streak.longest);
    final last = streak.lastCompletedDate;
    if (last == null) {
      await _preferences.remove(_lastCompletedKey);
    } else {
      await _preferences.setString(_lastCompletedKey, _formatDate(last));
    }
  }

  int _readInt(String key) {
    final value = _preferences.get(key);
    return value is int && value >= 0 ? value : 0;
  }

  String? _readString(String key) {
    final value = _preferences.get(key);
    return value is String ? value : null;
  }

  static String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static DateTime? _parseDate(String? value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return null;
    // Reject values Dart normalizes instead of parsing literally, such as
    // 2026-02-30 -> 2026-03-02.
    if (_formatDate(parsed) != value) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }
}

class InMemoryStreakStore implements StreakStore {
  InMemoryStreakStore([this._streak = Streak.empty]);

  Streak _streak;

  @override
  Future<Streak> load() async => _streak;

  @override
  Future<void> save(Streak streak) async {
    _streak = streak;
  }
}

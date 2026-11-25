import 'package:flutter/foundation.dart';

import '../data/streak_store.dart';
import '../models/streak.dart';

/// Native ChangeNotifier ViewModel for the daily streak.
///
/// [now] is injectable so calendar-day behavior is deterministic in tests.
/// Streak data is motivational, not critical: load/save failures are logged
/// and never interrupt the quiz flow.
class StreakController extends ChangeNotifier {
  StreakController({required StreakStore store, DateTime Function()? now})
    : _store = store,
      _now = now ?? DateTime.now;

  final StreakStore _store;
  final DateTime Function() _now;
  Streak _streak = Streak.empty;

  int get currentStreak => _streak.currentOn(_now());
  int get longestStreak => _streak.longestOn(_now());
  bool get studiedToday => _streak.completedOn(_now());
  bool get hasActiveStreak => currentStreak > 0;

  Future<void> load() async {
    try {
      _streak = await _store.load();
    } catch (error) {
      debugPrint('Streak load failed: $error');
      _streak = Streak.empty;
    }
    notifyListeners();
  }

  /// Records one finished quiz session. Same-day repeats are no-ops and do
  /// not notify or write.
  Future<void> recordSessionCompleted() async {
    final next = _streak.recordCompletion(_now());
    if (identical(next, _streak)) return;

    _streak = next;
    notifyListeners();
    try {
      await _store.save(_streak);
    } catch (error) {
      debugPrint('Streak save failed: $error');
    }
  }
}

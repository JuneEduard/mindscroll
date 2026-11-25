import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/models/streak.dart';

void main() {
  group('Streak', () {
    test('first completion starts a one-day streak', () {
      final streak = Streak.empty.recordCompletion(
        DateTime(2026, 11, 25, 23, 59),
      );

      expect(streak.current, 1);
      expect(streak.longest, 1);
      expect(streak.lastCompletedDate, DateTime(2026, 11, 25));
      expect(streak.completedOn(DateTime(2026, 11, 25)), isTrue);
    });

    test('same-day completion is idempotent', () {
      final streak = Streak.empty.recordCompletion(DateTime(2026, 11, 25, 8));
      final after = streak.recordCompletion(DateTime(2026, 11, 25, 22));

      expect(identical(after, streak), isTrue);
      expect(after.current, 1);
      expect(after.longest, 1);
    });

    test('consecutive days increment current and longest', () {
      var streak = Streak.empty.recordCompletion(DateTime(2026, 11, 25));
      streak = streak.recordCompletion(DateTime(2026, 11, 26));
      streak = streak.recordCompletion(DateTime(2026, 11, 27));

      expect(streak.current, 3);
      expect(streak.longest, 3);
      expect(streak.lastCompletedDate, DateTime(2026, 11, 27));
    });

    test('a missed day resets current but preserves longest', () {
      var streak = Streak.empty.recordCompletion(DateTime(2026, 11, 25));
      for (var day = 26; day <= 30; day++) {
        streak = streak.recordCompletion(DateTime(2026, 11, day));
      }
      expect(streak.current, 6);
      expect(streak.longest, 6);

      final restart = streak.recordCompletion(DateTime(2026, 12, 2));

      expect(restart.current, 1);
      expect(restart.longest, 6);
      expect(restart.lastCompletedDate, DateTime(2026, 12, 2));
    });

    test('currentOn returns zero once a whole day is missed', () {
      final streak = Streak.empty.recordCompletion(DateTime(2026, 11, 25));

      expect(streak.currentOn(DateTime(2026, 11, 25, 23, 59)), 1);
      expect(streak.currentOn(DateTime(2026, 11, 26, 0, 1)), 1);
      expect(streak.currentOn(DateTime(2026, 11, 27, 0, 1)), 0);
    });

    test('time of day is ignored', () {
      final streak = Streak(
        current: 4,
        longest: 4,
        lastCompletedDate: DateTime(2026, 11, 25, 21, 30),
      );

      expect(streak.completedOn(DateTime(2026, 11, 25, 0, 1)), isTrue);
      expect(streak.currentOn(DateTime(2026, 11, 26, 23, 59)), 4);
    });

    test('month and year boundaries are consecutive days', () {
      var streak = Streak.empty.recordCompletion(
        DateTime(2026, 12, 31, 23, 59),
      );
      streak = streak.recordCompletion(DateTime(2027, 1, 1, 0, 1));

      expect(streak.current, 2);
      expect(streak.longest, 2);
      expect(streak.lastCompletedDate, DateTime(2027, 1, 1));
    });

    test('a future last date stays active and cannot double count', () {
      final future = Streak(
        current: 3,
        longest: 3,
        lastCompletedDate: DateTime(2026, 11, 27),
      );

      expect(future.currentOn(DateTime(2026, 11, 25)), 3);

      final after = future.recordCompletion(DateTime(2026, 11, 25));

      expect(identical(after, future), isTrue);
      expect(after.current, 3);
      expect(after.longest, 3);
    });

    test('longestOn never reports less than the active run', () {
      final streak = Streak(
        current: 8,
        longest: 5,
        lastCompletedDate: DateTime(2026, 11, 24),
      );

      expect(streak.longestOn(DateTime(2026, 11, 25)), 8);
    });
  });
}

/// Immutable daily-streak state for the study habit tracker.
///
/// Dates are compared by local calendar day only, so the time of day and
/// daylight-saving transitions never shift a boundary. [lastCompletedDate]
/// is stored at local midnight and its time component is ignored.
class Streak {
  const Streak({this.current = 0, this.longest = 0, this.lastCompletedDate});

  static const empty = Streak();

  final int current;
  final int longest;
  final DateTime? lastCompletedDate;

  /// True when [lastCompletedDate] falls on the same calendar date as [day].
  bool completedOn(DateTime day) {
    final last = lastCompletedDate;
    return last != null && _dateOnly(last) == _dateOnly(day);
  }

  /// Current streak as seen on [today]: 0 once a whole day has been missed.
  ///
  /// A last date in the future (possible after a device clock rollback) is
  /// treated as still active instead of losing the streak.
  int currentOn(DateTime today) {
    final last = lastCompletedDate;
    if (last == null) return 0;
    final lastDate = _dateOnly(last);
    return lastDate.isBefore(_previousDate(today)) ? 0 : current;
  }

  /// Best recorded streak, including any currently active run.
  int longestOn(DateTime today) {
    final active = currentOn(today);
    return active > longest ? active : longest;
  }

  /// Returns the state after completing a session on [today].
  ///
  /// A second completion on the same day is a no-op. A completion on or
  /// before a future-stamped last date (clock rollback) is also a no-op, so
  /// it cannot double-count when the clock is corrected.
  Streak recordCompletion(DateTime today) {
    final last = lastCompletedDate;
    final date = _dateOnly(today);
    if (last != null && !date.isAfter(_dateOnly(last))) return this;

    final nextCurrent = last != null && _dateOnly(last) == _previousDate(date)
        ? current + 1
        : 1;
    return Streak(
      current: nextCurrent,
      longest: nextCurrent > longest ? nextCurrent : longest,
      lastCompletedDate: date,
    );
  }

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  /// Calendar arithmetic rather than `subtract(Duration(days: 1))`, which
  /// can cross a DST boundary and land on 23:00 or 01:00 instead of midnight.
  static DateTime _previousDate(DateTime date) =>
      DateTime(date.year, date.month, date.day - 1);
}

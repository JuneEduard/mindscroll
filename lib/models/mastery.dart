/// Persisted per-question practice stats.
///
/// Mastery is deliberately conservative: a question needs at least three
/// attempts before a perfect record counts as fully mastered, and wrong
/// answers continue to lower the score. Unattempted questions contribute zero
/// to a set's mastery, so coverage matters as well as accuracy.
class QuestionStats {
  const QuestionStats({
    this.attempts = 0,
    this.correct = 0,
    this.lastAnsweredAt,
  });

  static const empty = QuestionStats();

  final int attempts;
  final int correct;
  final DateTime? lastAnsweredAt;

  bool get hasAttempts => attempts > 0;

  double get score {
    if (attempts == 0) return 0;
    final denominator = attempts < 3 ? 3 : attempts;
    return (correct / denominator).clamp(0.0, 1.0);
  }

  QuestionStats record({required bool correct, required DateTime at}) {
    return QuestionStats(
      attempts: attempts + 1,
      correct: this.correct + (correct ? 1 : 0),
      lastAnsweredAt: at,
    );
  }
}

/// Coarse mastery band shown on dashboard set cards.
enum MasteryBadge { novice, intermediate, advanced, expert }

extension MasteryBadgeLabel on MasteryBadge {
  String get label => switch (this) {
    MasteryBadge.novice => 'Novice',
    MasteryBadge.intermediate => 'Intermediate',
    MasteryBadge.advanced => 'Advanced',
    MasteryBadge.expert => 'Expert',
  };
}

/// Null (no attempts yet) is treated as Novice so every set has a visible
/// starting badge; the progress bar still shows that nothing is practised.
MasteryBadge masteryBadgeFor(double? score) {
  final value = score ?? 0;
  if (value >= 0.75) return MasteryBadge.expert;
  if (value >= 0.50) return MasteryBadge.advanced;
  if (value >= 0.25) return MasteryBadge.intermediate;
  return MasteryBadge.novice;
}

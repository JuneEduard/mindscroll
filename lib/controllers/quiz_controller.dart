import 'package:flutter/foundation.dart';

import '../models/questions.dart';

/// Native ChangeNotifier ViewModel — no third-party state packages.
///
/// Holds the active study set and the answer state for the currently
/// visible question card. UI layers listen via [AnimatedBuilder].
/// Library content (folders/sets) lives in `LibraryController`; the seed
/// data that used to be mock content here is now `lib/data/seed_content.dart`.
class QuizController extends ChangeNotifier {
  final StudySet studySet;

  QuizController({required this.studySet});

  // ---- Active question state ----
  int? _selectedAnswer; // null = unanswered (options unlocked)
  bool _answered = false;

  bool get answered => _answered;
  int? get selectedAnswer => _selectedAnswer;
  int get questionCount => studySet.questions.length;

  Question questionAt(int index) => studySet.questions[index];

  // ---- Feed paging state ----
  int _currentIndex = 0;
  int get currentIndex => _currentIndex;

  /// Called by the PageView whenever the user snaps to a new card.
  /// Resets answer state so every card starts fresh (unlocked).
  void onPageChanged(int index) {
    _currentIndex = index;
    resetQuestion();
  }

  /// Lock-in selection logic. Guard clause keeps this < 50 ms:
  /// once answered, taps are ignored and no notifyListeners is fired.
  void selectAnswer(int optionIndex) {
    if (_answered) return; // selection lock
    _answered = true;
    _selectedAnswer = optionIndex;
    notifyListeners();
  }

  void resetQuestion() {
    _answered = false;
    _selectedAnswer = null;
    notifyListeners();
  }
}

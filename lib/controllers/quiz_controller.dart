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

  // ---- Session state (Sprint 2 end screen) ----
  // Per-page results survive resetQuestion(), so the summary page can
  // aggregate them. The selection lock guarantees one answer per visit;
  // revisiting a question and re-answering simply overwrites its result.
  final Map<int, bool> _results = {};
  DateTime _startedAt = DateTime.now();

  /// pageIndex → wasCorrect, for every question answered this session.
  Map<int, bool> get results => Map.unmodifiable(_results);
  int get answeredCount => _results.length;
  int get correctCount => _results.values.where((correct) => correct).length;

  /// Questions answered wrong OR skipped (no answer recorded).
  List<int> get missedIndices => [
    for (var i = 0; i < questionCount; i++)
      if (_results[i] != true) i,
  ];

  Duration get elapsed => DateTime.now().difference(_startedAt);

  /// Clears all session state so the set can be replayed from scratch.
  void restartSession() {
    _results.clear();
    _startedAt = DateTime.now();
    _currentIndex = 0;
    resetQuestion();
  }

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
    _results[_currentIndex] =
        optionIndex == questionAt(_currentIndex).correctIndex;
    notifyListeners();
  }

  void resetQuestion() {
    _answered = false;
    _selectedAnswer = null;
    notifyListeners();
  }
}

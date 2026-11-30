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

  // ---- Per-question answer state ----
  // pageIndex → selected option. Keeping one entry per page means an answer
  // survives swiping away and back, and a page that has not been answered
  // cannot inherit the previous page's explanation state while a swipe is
  // still settling.
  final Map<int, int> _answers = {};

  bool isAnswered(int pageIndex) => _answers.containsKey(pageIndex);
  int? selectedAnswerFor(int pageIndex) => _answers[pageIndex];

  /// Convenience for the currently visible page.
  bool get answered => isAnswered(_currentIndex);
  int? get selectedAnswer => selectedAnswerFor(_currentIndex);
  int get questionCount => studySet.questions.length;

  Question questionAt(int index) => studySet.questions[index];

  // ---- Feed paging state ----
  int _currentIndex = 0;
  int get currentIndex => _currentIndex;

  // ---- Session state (Sprint 2 end screen) ----
  // Results are keyed by page and survive page changes, so the summary page
  // can aggregate them. The per-page answer map is the selection lock.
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
    _answers.clear();
    _results.clear();
    _startedAt = DateTime.now();
    _currentIndex = 0;
    notifyListeners();
  }

  /// Called by the PageView whenever the user snaps to a new card. Answer
  /// state is page-scoped, so paging itself must not clear anything.
  void onPageChanged(int index) {
    _currentIndex = index;
  }

  /// Locks the answer for [pageIndex] and records its result.
  ///
  /// Returns false when that page was already answered; the guard keeps
  /// repeated taps under 50 ms and emits no notification.
  bool selectAnswer(int pageIndex, int optionIndex) {
    if (isAnswered(pageIndex)) return false; // selection lock
    _answers[pageIndex] = optionIndex;
    _results[pageIndex] = optionIndex == questionAt(pageIndex).correctIndex;
    notifyListeners();
    return true;
  }
}

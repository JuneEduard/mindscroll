import '../models/mastery.dart';
import '../models/note.dart';
import '../models/questions.dart';
import 'seed_content.dart';

/// Persistence boundary for folders, study sets and questions.
///
/// The app uses [SqliteLibraryRepository]; widget tests use
/// [InMemoryLibraryRepository] so they stay hermetic (no SQLite on the host).
abstract class LibraryRepository {
  Future<List<StudyFolder>> loadFolders();

  /// Sets ordered most-recent-first, each with its questions attached.
  Future<List<StudySet>> loadStudySets();

  Future<void> insertFolder(StudyFolder folder);
  Future<void> updateFolder(StudyFolder folder);

  /// Deleting a folder cascades to its study sets and their questions;
  /// notes are preserved with optional folder linking cleared.
  Future<void> deleteFolder(String folderId);

  /// Inserts the set and its attached questions in their list order.
  Future<void> insertStudySet(StudySet studySet);
  Future<void> updateStudySet(StudySet studySet);
  Future<void> deleteStudySet(String studySetId);

  Future<void> insertQuestion(String studySetId, Question question);

  /// Appends questions in list order. Empty input is a no-op; failure persists none.
  Future<void> insertQuestions(String studySetId, List<Question> questions);

  Future<void> updateQuestion(String studySetId, Question question);
  Future<void> deleteQuestion(String questionId);

  /// Notes ordered most-recently-updated-first.
  Future<List<Note>> loadNotes();

  Future<void> insertNote(Note note);
  Future<void> updateNote(Note note);
  Future<void> deleteNote(String noteId);

  /// questionId → persisted practice stats.
  Future<Map<String, QuestionStats>> loadQuestionStats();

  /// Increments attempts/correct and records the answer time atomically.
  Future<void> recordQuestionAttempt(
    String questionId, {
    required bool correct,
    required DateTime at,
  });
}

/// Hermetic in-memory repository for tests, seeded with the same content
/// the SQLite database gets on first launch.
class InMemoryLibraryRepository implements LibraryRepository {
  InMemoryLibraryRepository({bool seed = true})
    : folders = seed ? List.of(seedFolders) : [],
      studySets = seed ? List.of(seedStudySets) : [];

  final List<StudyFolder> folders;
  final List<StudySet> studySets;
  final List<Note> notes = [];
  final Map<String, QuestionStats> questionStats = {};

  @override
  Future<List<StudyFolder>> loadFolders() async => List.of(folders);

  @override
  Future<List<StudySet>> loadStudySets() async => List.of(studySets);

  @override
  Future<void> insertFolder(StudyFolder folder) async {
    folders.add(folder);
  }

  @override
  Future<void> updateFolder(StudyFolder folder) async {
    final index = folders.indexWhere((f) => f.id == folder.id);
    if (index >= 0) folders[index] = folder;
  }

  @override
  Future<void> deleteFolder(String folderId) async {
    final removed = studySets.where((s) => s.folderId == folderId);
    for (final set in removed) {
      for (final question in set.questions) {
        questionStats.remove(question.id);
      }
    }
    folders.removeWhere((f) => f.id == folderId);
    studySets.removeWhere((s) => s.folderId == folderId); // cascade
    for (var i = 0; i < notes.length; i++) {
      if (notes[i].folderId == folderId) {
        notes[i] = notes[i].copyWith(folderId: null);
      }
    }
  }

  @override
  Future<void> insertStudySet(StudySet studySet) async {
    studySets.insert(0, studySet); // most-recent-first
  }

  @override
  Future<void> updateStudySet(StudySet studySet) async {
    final index = studySets.indexWhere((s) => s.id == studySet.id);
    if (index >= 0) studySets[index] = studySet;
  }

  @override
  Future<void> deleteStudySet(String studySetId) async {
    final set = studySets.where((s) => s.id == studySetId).firstOrNull;
    if (set != null) {
      for (final question in set.questions) {
        questionStats.remove(question.id);
      }
    }
    studySets.removeWhere((s) => s.id == studySetId);
  }

  @override
  Future<void> insertQuestion(String studySetId, Question question) async {
    _replaceQuestions(studySetId, (questions) => [...questions, question]);
  }

  @override
  Future<void> insertQuestions(
    String studySetId,
    List<Question> questions,
  ) async {
    if (questions.isEmpty) return;
    final index = studySets.indexWhere((set) => set.id == studySetId);
    if (index < 0) throw StateError('Study set not found');
    final usedIds = studySets[index].questions
        .map((question) => question.id)
        .toSet();
    for (final question in questions) {
      if (!usedIds.add(question.id)) {
        throw StateError('Question IDs must be unique');
      }
    }
    studySets[index] = studySets[index].copyWith(
      questions: [...studySets[index].questions, ...questions],
    );
  }

  @override
  Future<void> updateQuestion(String studySetId, Question question) async {
    _replaceQuestions(studySetId, (questions) {
      final index = questions.indexWhere((q) => q.id == question.id);
      if (index < 0) return questions;
      final updated = List.of(questions);
      updated[index] = question;
      return updated;
    });
  }

  @override
  Future<void> deleteQuestion(String questionId) async {
    questionStats.remove(questionId);
    for (var i = 0; i < studySets.length; i++) {
      final questions = studySets[i].questions;
      if (questions.any((q) => q.id == questionId)) {
        studySets[i] = studySets[i].copyWith(
          questions: questions.where((q) => q.id != questionId).toList(),
        );
        return;
      }
    }
  }

  void _replaceQuestions(
    String studySetId,
    List<Question> Function(List<Question>) update,
  ) {
    final index = studySets.indexWhere((s) => s.id == studySetId);
    if (index < 0) return;
    studySets[index] = studySets[index].copyWith(
      questions: update(studySets[index].questions),
    );
  }

  // ---- Notes ----

  @override
  Future<List<Note>> loadNotes() async => List.of(notes);

  @override
  Future<void> insertNote(Note note) async {
    notes.insert(0, note); // most-recently-updated-first
  }

  @override
  Future<void> updateNote(Note note) async {
    final index = notes.indexWhere((n) => n.id == note.id);
    if (index < 0) return;
    notes.removeAt(index);
    notes.insert(0, note); // edits bump the note to the top
  }

  @override
  Future<void> deleteNote(String noteId) async {
    notes.removeWhere((n) => n.id == noteId);
  }

  @override
  Future<Map<String, QuestionStats>> loadQuestionStats() async =>
      Map.of(questionStats);

  @override
  Future<void> recordQuestionAttempt(
    String questionId, {
    required bool correct,
    required DateTime at,
  }) async {
    questionStats[questionId] =
        (questionStats[questionId] ?? QuestionStats.empty).record(
          correct: correct,
          at: at,
        );
  }
}

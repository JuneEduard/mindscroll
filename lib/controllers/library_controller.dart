import 'package:flutter/foundation.dart';

import '../data/library_repository.dart';
import '../models/mastery.dart';
import '../models/note.dart';
import '../models/questions.dart';

/// Library ViewModel — owns the folder/study-set lists shared by the
/// dashboard and the folder detail screen (native ChangeNotifier only,
/// per the project's state-management constraint).
///
/// Every mutation writes through to the [LibraryRepository] (SQLite in the
/// app, in-memory in tests) and then updates the in-memory lists, so all
/// listeners stay in sync without re-querying.
class LibraryController extends ChangeNotifier {
  LibraryController({required this.repository});

  final LibraryRepository repository;

  List<StudyFolder> _folders = const [];
  List<StudySet> _studySets = const [];
  List<Note> _notes = const [];
  Map<String, QuestionStats> _questionStats = const {};
  bool _loaded = false;

  bool get loaded => _loaded;
  List<StudyFolder> get folders => List.unmodifiable(_folders);
  List<StudySet> get studySets => List.unmodifiable(_studySets);
  List<Note> get notes => List.unmodifiable(_notes);

  QuestionStats statsForQuestion(String questionId) =>
      _questionStats[questionId] ?? QuestionStats.empty;

  /// Set mastery is the mean per-question score across every question.
  /// Unattempted questions contribute zero; null means nothing was attempted.
  double? masteryForSet(StudySet set) {
    if (set.questions.isEmpty) return null;
    var attempted = false;
    var total = 0.0;
    for (final question in set.questions) {
      final stats = statsForQuestion(question.id);
      if (stats.hasAttempts) attempted = true;
      total += stats.score;
    }
    return attempted ? total / set.questions.length : null;
  }

  double? masteryForFolder(String folderId) {
    final questions = [
      for (final set in setsInFolder(folderId)) ...set.questions,
    ];
    if (questions.isEmpty) return null;
    var attempted = false;
    var total = 0.0;
    for (final question in questions) {
      final stats = statsForQuestion(question.id);
      if (stats.hasAttempts) attempted = true;
      total += stats.score;
    }
    return attempted ? total / questions.length : null;
  }

  List<StudySet> setsInFolder(String folderId) =>
      _studySets.where((s) => s.folderId == folderId).toList();

  StudyFolder? folderById(String id) {
    for (final folder in _folders) {
      if (folder.id == id) return folder;
    }
    return null;
  }

  StudySet? setById(String id) {
    for (final set in _studySets) {
      if (set.id == id) return set;
    }
    return null;
  }

  Future<void> load() async {
    _folders = await repository.loadFolders();
    _studySets = await repository.loadStudySets();
    _notes = await repository.loadNotes();
    _questionStats = await repository.loadQuestionStats();
    _loaded = true;
    notifyListeners();
  }

  // ---- Folders ----

  Future<void> createFolder(String name) async {
    final folder = StudyFolder(id: _newId('folder'), name: name);
    await repository.insertFolder(folder);
    _folders = [..._folders, folder];
    notifyListeners();
  }

  Future<void> renameFolder(String folderId, String name) async {
    final folder = folderById(folderId);
    if (folder == null) return;
    final renamed = folder.copyWith(name: name);
    await repository.updateFolder(renamed);
    _folders = [for (final f in _folders) f.id == folderId ? renamed : f];
    notifyListeners();
  }

  /// Cascade delete: the folder's sets and their questions go with it;
  /// notes keep their body and Delta JSON content with folder linking cleared.
  Future<void> deleteFolder(String folderId) async {
    final removedIds = {
      for (final set in _studySets)
        if (set.folderId == folderId)
          for (final question in set.questions) question.id,
    };
    await repository.deleteFolder(folderId);
    _folders = _folders.where((f) => f.id != folderId).toList();
    _studySets = _studySets.where((s) => s.folderId != folderId).toList();
    _questionStats = {
      for (final entry in _questionStats.entries)
        if (!removedIds.contains(entry.key)) entry.key: entry.value,
    };
    _notes = [
      for (final note in _notes)
        if (note.folderId == folderId) note.copyWith(folderId: null) else note,
    ];
    notifyListeners();
  }

  // ---- Study sets ----

  Future<void> createStudySet({
    required String title,
    required String folderId,
  }) async {
    final set = StudySet(
      id: _newId('set'),
      title: title,
      folderId: folderId,
      source: StudySetSource.manual,
      questions: const [],
    );
    await repository.insertStudySet(set);
    _studySets = [set, ..._studySets]; // most-recent-first
    notifyListeners();
  }

  Future<StudySet> importStudySet(StudySet draft) async {
    final imported = StudySet(
      id: _newId('set'),
      title: draft.title,
      folderId: draft.folderId,
      source: draft.source,
      questions: draft.questions,
    );
    await repository.insertStudySet(imported);
    _studySets = [imported, ..._studySets];
    notifyListeners();
    return imported;
  }

  Future<void> renameStudySet(String setId, String title) async {
    final set = setById(setId);
    if (set == null) return;
    final renamed = set.copyWith(title: title);
    await repository.updateStudySet(renamed);
    _replaceSet(renamed);
  }

  Future<void> deleteStudySet(String setId) async {
    final removedIds = {
      for (final question in setById(setId)?.questions ?? const <Question>[])
        question.id,
    };
    await repository.deleteStudySet(setId);
    _studySets = _studySets.where((s) => s.id != setId).toList();
    _questionStats = {
      for (final entry in _questionStats.entries)
        if (!removedIds.contains(entry.key)) entry.key: entry.value,
    };
    notifyListeners();
  }

  /// Called when a quiz session completes. `lastReviewed` is still a
  /// display string (a real timestamp column is Sprint 4, next schema bump).
  Future<void> markReviewed(String setId) async {
    final set = setById(setId);
    if (set == null) return;
    final reviewed = set.copyWith(lastReviewed: 'Last reviewed just now');
    await repository.updateStudySet(reviewed);
    _replaceSet(reviewed);
  }

  // ---- Questions ----

  /// Inserts the question when its id is new to the set, otherwise updates
  /// the existing question in place.
  Future<void> saveQuestion(String setId, Question question) async {
    final set = setById(setId);
    if (set == null) return;
    final index = set.questions.indexWhere((q) => q.id == question.id);
    if (index < 0) {
      await repository.insertQuestion(setId, question);
      _replaceSet(set.copyWith(questions: [...set.questions, question]));
    } else {
      await repository.updateQuestion(setId, question);
      final questions = List.of(set.questions);
      questions[index] = question;
      _replaceSet(set.copyWith(questions: questions));
    }
  }

  Future<void> addQuestions(String studySetId, List<Question> questions) async {
    if (questions.isEmpty) return;
    final set = setById(studySetId);
    if (set == null) throw StateError('Study set not found');
    await repository.insertQuestions(studySetId, questions);
    _replaceSet(set.copyWith(questions: [...set.questions, ...questions]));
  }

  Future<void> deleteQuestion(String setId, String questionId) async {
    final set = setById(setId);
    if (set == null) return;
    await repository.deleteQuestion(questionId);
    _questionStats = {
      for (final entry in _questionStats.entries)
        if (entry.key != questionId) entry.key: entry.value,
    };
    _replaceSet(
      set.copyWith(
        questions: set.questions.where((q) => q.id != questionId).toList(),
      ),
    );
  }

  /// Persists one answer attempt and refreshes dashboard mastery.
  Future<void> recordQuestionAttempt(String questionId, bool correct) async {
    final at = DateTime.now();
    try {
      await repository.recordQuestionAttempt(
        questionId,
        correct: correct,
        at: at,
      );
    } catch (_) {
      // Mastery is non-critical; a failed write must not break answering.
      return;
    }
    _questionStats = {
      ..._questionStats,
      questionId: statsForQuestion(questionId).record(correct: correct, at: at),
    };
    notifyListeners();
  }

  /// Fresh id for a new question, exposed so the editor can build the model.
  String newQuestionId() => _newId('q');

  // ---- Notes (optional folder linking and Delta JSON content) ----

  /// Creates a note when [id] is null, otherwise updates the existing one.
  /// Edits bump `updatedAt` and move the note to the top of the list.
  Future<String?> saveNote({
    String? id,
    required String title,
    required String body,
    String? folderId,
    String? contentJson,
  }) async {
    final now = DateTime.now();
    if (id == null) {
      final note = Note(
        id: _newId('note'),
        title: title,
        body: body,
        folderId: folderId,
        contentJson: contentJson,
        createdAt: now,
        updatedAt: now,
      );
      await repository.insertNote(note);
      _notes = [note, ..._notes];
      notifyListeners();
      return note.id;
    }

    final index = _notes.indexWhere((n) => n.id == id);
    if (index < 0) return null;
    final updated = _notes[index].copyWith(
      title: title,
      body: body,
      folderId: folderId,
      contentJson: contentJson,
      updatedAt: now,
    );
    await repository.updateNote(updated);
    _notes = [updated, ..._notes.where((n) => n.id != id)];
    notifyListeners();
    return updated.id;
  }

  Future<void> deleteNote(String noteId) async {
    await repository.deleteNote(noteId);
    _notes = _notes.where((n) => n.id != noteId).toList();
    notifyListeners();
  }

  String _newId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}';

  void _replaceSet(StudySet updated) {
    _studySets = [for (final s in _studySets) s.id == updated.id ? updated : s];
    notifyListeners();
  }
}

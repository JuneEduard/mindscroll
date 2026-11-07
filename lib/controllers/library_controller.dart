import 'package:flutter/foundation.dart';

import '../data/library_repository.dart';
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
  bool _loaded = false;

  bool get loaded => _loaded;
  List<StudyFolder> get folders => List.unmodifiable(_folders);
  List<StudySet> get studySets => List.unmodifiable(_studySets);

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

  /// Cascade delete: the folder's sets and their questions go with it.
  Future<void> deleteFolder(String folderId) async {
    await repository.deleteFolder(folderId);
    _folders = _folders.where((f) => f.id != folderId).toList();
    _studySets = _studySets.where((s) => s.folderId != folderId).toList();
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

  Future<void> renameStudySet(String setId, String title) async {
    final set = setById(setId);
    if (set == null) return;
    final renamed = set.copyWith(title: title);
    await repository.updateStudySet(renamed);
    _replaceSet(renamed);
  }

  Future<void> deleteStudySet(String setId) async {
    await repository.deleteStudySet(setId);
    _studySets = _studySets.where((s) => s.id != setId).toList();
    notifyListeners();
  }

  /// Called when a quiz session completes. `lastReviewed` is still a
  /// display string (a real timestamp column is Sprint 4, schema v2).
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

  Future<void> deleteQuestion(String setId, String questionId) async {
    final set = setById(setId);
    if (set == null) return;
    await repository.deleteQuestion(questionId);
    _replaceSet(
      set.copyWith(
        questions: set.questions.where((q) => q.id != questionId).toList(),
      ),
    );
  }

  /// Fresh id for a new question, exposed so the editor can build the model.
  String newQuestionId() => _newId('q');

  String _newId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}';

  void _replaceSet(StudySet updated) {
    _studySets = [for (final s in _studySets) s.id == updated.id ? updated : s];
    notifyListeners();
  }
}

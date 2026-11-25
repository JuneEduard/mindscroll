import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/models/question_draft.dart';
import 'package:mindscroll/models/questions.dart';

class ControlledBatchRepository extends InMemoryLibraryRepository {
  ControlledBatchRepository() : super(seed: false);

  bool failBatch = false;
  int batchCalls = 0;

  @override
  Future<void> insertQuestions(
    String studySetId,
    List<Question> questions,
  ) async {
    batchCalls++;
    if (failBatch) throw StateError('database unavailable');
    await super.insertQuestions(studySetId, questions);
  }
}

void main() {
  test('importStudySet saves reviewed PDF/AI questions as a new set', () async {
    final repository = InMemoryLibraryRepository(seed: false);
    final library = LibraryController(repository: repository);
    await library.load();

    final questions = [
      const QuestionDraft(
        category: 'Biology',
        prompt: 'Which organelle produces ATP?',
        type: QuestionType.mcq,
        options: ['Nucleus', 'Mitochondrion', 'Ribosome', 'Golgi apparatus'],
        correctIndex: 1,
        explanation: 'Mitochondria produce ATP through cellular respiration.',
      ).toQuestion(library.newQuestionId()),
      const QuestionDraft(
        category: 'Biology',
        prompt: 'DNA is double-stranded.',
        type: QuestionType.trueFalse,
        options: ['True', 'False'],
        correctIndex: 0,
        explanation: 'DNA normally has two complementary strands.',
      ).toQuestion(library.newQuestionId()),
    ];
    final draft = StudySet(
      id: 'draft',
      title: 'Reviewed biology import',
      folderId: 'biology',
      source: StudySetSource.pdfAi,
      questions: questions,
    );

    final StudySet saved = await library.importStudySet(draft);

    expect(saved.source, StudySetSource.pdfAi);
    expect(saved.id, isNot('draft'));
    expect(saved.questions, hasLength(2));
    expect(repository.studySets.single.questions, hasLength(2));
    expect(repository.studySets.single.source, StudySetSource.pdfAi);
    expect(library.studySets.single.id, saved.id);
  });

  test(
    'addQuestions appends in order and notifies only after success',
    () async {
      final repository = ControlledBatchRepository();
      final library = LibraryController(repository: repository);
      await library.load();
      await library.createFolder('Folder');
      await library.createStudySet(
        title: 'Existing',
        folderId: library.folders.single.id,
      );
      final setId = library.studySets.single.id;
      await library.saveQuestion(
        setId,
        const Question(
          id: 'old',
          category: 'General',
          prompt: 'Old question',
          options: ['A', 'B', 'C', 'D'],
          correctIndex: 0,
          explanation: '',
        ),
      );
      final before = library.setById(setId)!;
      var notifications = 0;
      library.addListener(() => notifications++);
      const additions = [
        Question(
          id: 'new-1',
          category: 'General',
          prompt: 'New one',
          options: ['A', 'B', 'C', 'D'],
          correctIndex: 1,
          explanation: '',
        ),
        Question(
          id: 'new-2',
          category: 'General',
          prompt: 'New two',
          type: QuestionType.trueFalse,
          options: ['True', 'False'],
          correctIndex: 0,
          explanation: '',
        ),
      ];

      final pending = library.addQuestions(setId, additions);
      expect(notifications, 0);
      await pending;

      final after = library.setById(setId)!;
      expect(notifications, 1);
      expect(repository.batchCalls, 1);
      expect(after.questions.map((question) => question.id), [
        'old',
        'new-1',
        'new-2',
      ]);
      expect(after.id, before.id);
      expect(after.title, before.title);
      expect(after.folderId, before.folderId);
      expect(after.source, before.source);
      expect(after.lastReviewed, before.lastReviewed);
    },
  );

  test(
    'addQuestions failure leaves state unchanged and does not notify',
    () async {
      final repository = ControlledBatchRepository()..failBatch = true;
      final library = LibraryController(repository: repository);
      await library.load();
      await repository.insertFolder(const StudyFolder(id: 'f', name: 'Folder'));
      await repository.insertStudySet(
        const StudySet(
          id: 'target',
          title: 'Existing',
          folderId: 'f',
          source: StudySetSource.manual,
          questions: [],
        ),
      );
      await library.load();
      var notifications = 0;
      library.addListener(() => notifications++);

      expect(
        () => library.addQuestions('target', const [
          Question(
            id: 'new',
            category: 'General',
            prompt: 'New',
            options: ['A', 'B', 'C', 'D'],
            correctIndex: 0,
            explanation: '',
          ),
        ]),
        throwsA(isA<StateError>()),
      );
      await Future<void>.delayed(Duration.zero);
      expect(library.setById('target')!.questions, isEmpty);
      expect(repository.studySets.single.questions, isEmpty);
      expect(notifications, 0);
    },
  );

  test('empty addQuestions is a no-op and a missing target throws', () async {
    final repository = ControlledBatchRepository();
    final library = LibraryController(repository: repository);
    await library.load();
    var notifications = 0;
    library.addListener(() => notifications++);

    await library.addQuestions('missing', const []);
    expect(repository.batchCalls, 0);
    expect(notifications, 0);
    expect(
      () => library.addQuestions('missing', const [
        Question(
          id: 'new',
          category: 'General',
          prompt: 'New',
          options: ['A', 'B', 'C', 'D'],
          correctIndex: 0,
          explanation: '',
        ),
      ]),
      throwsA(isA<StateError>()),
    );
  });
}

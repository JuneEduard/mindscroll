import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/models/question_draft.dart';
import 'package:mindscroll/models/questions.dart';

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
}

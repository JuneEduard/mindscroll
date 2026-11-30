import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/quiz_controller.dart';
import 'package:mindscroll/models/questions.dart';

const _questions = [
  Question(
    id: 'q1',
    category: 'Dart',
    prompt: 'Question one?',
    options: ['A', 'B', 'C', 'D'],
    correctIndex: 1,
    explanation: 'One.',
  ),
  Question(
    id: 'q2',
    category: 'Dart',
    prompt: 'Question two?',
    options: ['A', 'B', 'C', 'D'],
    correctIndex: 2,
    explanation: 'Two.',
  ),
];

const _set = StudySet(
  id: 'set',
  title: 'Test set',
  folderId: 'folder',
  source: StudySetSource.manual,
  questions: _questions,
);

void main() {
  test('answers are stored per page and do not leak to the next question', () {
    final controller = QuizController(studySet: _set);

    expect(controller.selectAnswer(0, 1), isTrue);

    expect(controller.isAnswered(0), isTrue);
    expect(controller.selectedAnswerFor(0), 1);
    expect(controller.isAnswered(1), isFalse);
    expect(controller.selectedAnswerFor(1), isNull);
  });

  test('an answered page stays locked while other pages remain answerable', () {
    final controller = QuizController(studySet: _set);

    expect(controller.selectAnswer(0, 0), isTrue);
    expect(controller.selectAnswer(0, 1), isFalse);
    expect(controller.selectedAnswerFor(0), 0);
    expect(controller.results[0], isFalse);

    expect(controller.selectAnswer(1, 2), isTrue);
    expect(controller.selectedAnswerFor(1), 2);
    expect(controller.results[1], isTrue);
    expect(controller.answeredCount, 2);
    expect(controller.correctCount, 1);
  });

  test('swiping away and back preserves the original answer', () {
    final controller = QuizController(studySet: _set);

    controller.selectAnswer(0, 1);
    controller.onPageChanged(1);
    expect(controller.isAnswered(0), isTrue);
    expect(controller.selectedAnswerFor(0), 1);

    controller.selectAnswer(1, 0);
    controller.onPageChanged(0);
    expect(controller.selectedAnswerFor(0), 1);
    expect(controller.selectAnswer(0, 2), isFalse);
    expect(controller.selectedAnswerFor(0), 1);
  });

  test('restart clears every page answer and result', () {
    final controller = QuizController(studySet: _set);
    controller.selectAnswer(0, 1);
    controller.selectAnswer(1, 2);

    controller.restartSession();

    expect(controller.isAnswered(0), isFalse);
    expect(controller.isAnswered(1), isFalse);
    expect(controller.results, isEmpty);
    expect(controller.currentIndex, 0);
  });
}

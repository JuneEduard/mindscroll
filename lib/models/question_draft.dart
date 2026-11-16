import 'questions.dart';

class QuestionDraft {
  final String category;
  final String prompt;
  final QuestionType type;
  final List<String> options;
  final int correctIndex;
  final String explanation;

  const QuestionDraft({
    required this.category,
    required this.prompt,
    required this.type,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });

  Question toQuestion(String id) => Question(
    id: id,
    category: category,
    prompt: prompt,
    type: type,
    options: options,
    correctIndex: correctIndex,
    explanation: explanation,
  );
}

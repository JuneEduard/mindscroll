// Data models for MindScroll quiz content.

/// Answer format of a question. MCQ has exactly 4 options (A–D);
/// trueFalse has exactly 2 (["True", "False"], correctIndex 0 or 1).
enum QuestionType { mcq, trueFalse }

class Question {
  final String id;
  final String category;
  final String prompt;
  final QuestionType type;
  final List<String> options; // 4 choices for MCQ, True/False for T/F
  final int correctIndex;
  final String explanation;

  const Question({
    required this.id,
    required this.category,
    required this.prompt,
    this.type = QuestionType.mcq,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });

  Question copyWith({
    String? id,
    String? category,
    String? prompt,
    QuestionType? type,
    List<String>? options,
    int? correctIndex,
    String? explanation,
  }) {
    return Question(
      id: id ?? this.id,
      category: category ?? this.category,
      prompt: prompt ?? this.prompt,
      type: type ?? this.type,
      options: options ?? this.options,
      correctIndex: correctIndex ?? this.correctIndex,
      explanation: explanation ?? this.explanation,
    );
  }
}

/// How a study set was created — drives the badge pill on the dashboard.
enum StudySetSource { manual, pdfAi, noteAi }

extension StudySetSourceLabel on StudySetSource {
  String get label => switch (this) {
    StudySetSource.pdfAi => 'PDF (AI-Generated)',
    StudySetSource.noteAi => 'Notes (AI-Generated)',
    StudySetSource.manual => 'Form-Created',
  };
}

class StudySet {
  final String id;
  final String title;
  final String folderId;
  final StudySetSource source;
  final List<Question> questions;

  /// Human-readable review status shown on the dashboard tile,
  /// e.g. 'Last reviewed yesterday'.
  final String lastReviewed;

  const StudySet({
    required this.id,
    required this.title,
    required this.folderId,
    required this.source,
    required this.questions,
    this.lastReviewed = 'Not reviewed yet',
  });

  StudySet copyWith({
    String? id,
    String? title,
    String? folderId,
    StudySetSource? source,
    List<Question>? questions,
    String? lastReviewed,
  }) {
    return StudySet(
      id: id ?? this.id,
      title: title ?? this.title,
      folderId: folderId ?? this.folderId,
      source: source ?? this.source,
      questions: questions ?? this.questions,
      lastReviewed: lastReviewed ?? this.lastReviewed,
    );
  }
}

class StudyFolder {
  final String id;
  final String name;

  const StudyFolder({required this.id, required this.name});

  StudyFolder copyWith({String? id, String? name}) {
    return StudyFolder(id: id ?? this.id, name: name ?? this.name);
  }
}

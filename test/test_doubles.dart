import 'package:flutter/services.dart';
import 'package:mindscroll/controllers/streak_controller.dart';
import 'package:mindscroll/data/streak_store.dart';
import 'package:mindscroll/models/ai_settings.dart';
import 'package:mindscroll/models/question_draft.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:mindscroll/services/feedback_sounds.dart';
import 'package:mindscroll/services/internet_connection.dart';
import 'package:mindscroll/services/pdf_picker.dart';
import 'package:mindscroll/services/pdf_text_service.dart';
import 'package:mindscroll/services/question_generator.dart';

class FakePdfPicker implements PdfPicker {
  const FakePdfPicker();

  @override
  Future<List<PickedPdf>> pickPdfs() async => const [];
}

class FakePdfTextService implements PdfTextService {
  const FakePdfTextService();

  @override
  Future<PreparedPdfText> extract(String path) async =>
      const PreparedPdfText('Extracted PDF text', false);
}

class FakeQuestionGenerator implements QuestionGenerator {
  const FakeQuestionGenerator();

  @override
  Future<List<QuestionDraft>> generate({
    required AiSettings settings,
    required String text,
    required int count,
    List<Question> existingQuestions = const [],
  }) async => const [];
}

class FakeInternetConnectionChecker implements InternetConnectionChecker {
  FakeInternetConnectionChecker({this.online = true});

  bool online;
  int checks = 0;

  @override
  Future<bool> isOnline() async {
    checks++;
    return online;
  }
}

class FakeFeedbackSounds implements FeedbackSounds {
  int prepareCalls = 0;
  int correctCalls = 0;
  int wrongCalls = 0;

  @override
  Future<void> prepare() async {
    prepareCalls++;
  }

  @override
  Future<void> playCorrect() async {
    correctCalls++;
  }

  @override
  Future<void> playWrong() async {
    wrongCalls++;
  }
}

/// Unloaded empty streak controller for widget tests that do not exercise
/// streak state. Getters already return the empty-streak values.
StreakController emptyStreakController() =>
    StreakController(store: InMemoryStreakStore());

/// Loads the bundled Inter faces so widget tests measure production text
/// metrics instead of the default square test font.
Future<void> loadInterFonts() async {
  for (final file in [
    'Inter-400.otf',
    'Inter-500.otf',
    'Inter-600.otf',
    'Inter-700.otf',
  ]) {
    final loader = FontLoader('Inter')..addFont(rootBundle.load('fonts/$file'));
    await loader.load();
  }
}

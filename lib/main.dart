import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'controllers/library_controller.dart';
import 'controllers/streak_controller.dart';
import 'data/ai_settings_store.dart';
import 'data/sqlite_library_repository.dart';
import 'data/streak_store.dart';
import 'services/feedback_sounds.dart';
import 'services/internet_connection.dart';
import 'services/pdf_picker.dart';
import 'services/pdf_text_service.dart';
import 'services/question_generator.dart';
import 'theme/mindscroll_theme.dart';
import 'views/dashboard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final library = LibraryController(repository: SqliteLibraryRepository());
  await library.load(); // offline-first: DB is ready before the first frame
  final streak = StreakController(store: await _buildStreakStore());
  await streak.load();
  final settingsStore = SecureAiSettingsStore();
  final pdfPicker = FilePdfPicker();
  final pdfTextService = ReadPdfTextService();
  final questionGenerator = DeepSeekQuestionGenerator(
    transport: DartIoHttpTransport(),
  );
  final internetConnection = DnsInternetConnectionChecker();
  final feedbackSounds = AssetFeedbackSounds();
  runApp(
    MindScroll(
      library: library,
      streak: streak,
      settingsStore: settingsStore,
      pdfPicker: pdfPicker,
      pdfTextService: pdfTextService,
      questionGenerator: questionGenerator,
      internetConnection: internetConnection,
      feedbackSounds: feedbackSounds,
    ),
  );
}

/// Streak persistence must never block startup: if the plugin is unavailable
/// the app runs with an in-memory streak for this session.
Future<StreakStore> _buildStreakStore() async {
  try {
    return SharedPreferencesStreakStore(await SharedPreferences.getInstance());
  } catch (error) {
    debugPrint(
      'Shared Preferences unavailable, streaks will not persist: $error',
    );
    return InMemoryStreakStore();
  }
}

class MindScroll extends StatelessWidget {
  const MindScroll({
    super.key,
    required this.library,
    required this.streak,
    required this.settingsStore,
    required this.pdfPicker,
    required this.pdfTextService,
    required this.questionGenerator,
    required this.internetConnection,
    required this.feedbackSounds,
  });

  final LibraryController library;
  final StreakController streak;
  final AiSettingsStore settingsStore;
  final PdfPicker pdfPicker;
  final PdfTextService pdfTextService;
  final QuestionGenerator questionGenerator;
  final InternetConnectionChecker internetConnection;
  final FeedbackSounds feedbackSounds;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MindScroll',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        FlutterQuillLocalizations.delegate,
      ],
      theme: mindScrollDarkTheme,
      home: Dashboard(
        library: library,
        streak: streak,
        settingsStore: settingsStore,
        pdfPicker: pdfPicker,
        pdfTextService: pdfTextService,
        questionGenerator: questionGenerator,
        internetConnection: internetConnection,
        feedbackSounds: feedbackSounds,
      ),
    );
  }
}

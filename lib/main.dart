import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';

import 'controllers/library_controller.dart';
import 'data/ai_settings_store.dart';
import 'data/sqlite_library_repository.dart';
import 'services/pdf_picker.dart';
import 'services/pdf_text_service.dart';
import 'services/question_generator.dart';
import 'theme/mindscroll_theme.dart';
import 'views/dashboard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final library = LibraryController(repository: SqliteLibraryRepository());
  await library.load(); // offline-first: DB is ready before the first frame
  final settingsStore = SecureAiSettingsStore();
  final pdfPicker = FilePdfPicker();
  final pdfTextService = ReadPdfTextService();
  final questionGenerator = DeepSeekQuestionGenerator(
    transport: DartIoHttpTransport(),
  );
  runApp(
    MindScroll(
      library: library,
      settingsStore: settingsStore,
      pdfPicker: pdfPicker,
      pdfTextService: pdfTextService,
      questionGenerator: questionGenerator,
    ),
  );
}

class MindScroll extends StatelessWidget {
  const MindScroll({
    super.key,
    required this.library,
    required this.settingsStore,
    required this.pdfPicker,
    required this.pdfTextService,
    required this.questionGenerator,
  });

  final LibraryController library;
  final AiSettingsStore settingsStore;
  final PdfPicker pdfPicker;
  final PdfTextService pdfTextService;
  final QuestionGenerator questionGenerator;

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
        settingsStore: settingsStore,
        pdfPicker: pdfPicker,
        pdfTextService: pdfTextService,
        questionGenerator: questionGenerator,
      ),
    );
  }
}

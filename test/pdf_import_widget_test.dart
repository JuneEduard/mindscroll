import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/models/ai_settings.dart';
import 'package:mindscroll/models/question_draft.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:mindscroll/services/feedback_sounds.dart';
import 'package:mindscroll/services/internet_connection.dart';
import 'package:mindscroll/services/pdf_picker.dart';
import 'package:mindscroll/services/pdf_text_service.dart';
import 'package:mindscroll/services/question_generator.dart';
import 'package:mindscroll/theme/mindscroll_theme.dart';
import 'package:mindscroll/views/ai_settings_screen.dart';
import 'package:mindscroll/views/dashboard.dart';
import 'package:mindscroll/views/pdf_import_screen.dart';
import 'package:mindscroll/views/set_editor.dart';

import 'test_doubles.dart'
    show FakeInternetConnectionChecker, emptyStreakController;

Future<void> pumpAiSettings(WidgetTester tester, AiSettingsStore store) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: mindScrollDarkTheme,
      home: AiSettingsScreen(store: store),
    ),
  );
  await tester.pumpAndSettle();
}

class ControlledAiSettingsStore implements AiSettingsStore {
  final loadResult = Completer<AiSettings>();
  final saveResult = Completer<void>();
  final clearResult = Completer<void>();
  int saveCalls = 0;
  int clearCalls = 0;
  AiSettings? savedSettings;

  @override
  Future<AiSettings> load() => loadResult.future;

  @override
  Future<void> save(AiSettings settings) {
    saveCalls++;
    savedSettings = settings;
    return saveResult.future;
  }

  @override
  Future<void> clearApiKey() {
    clearCalls++;
    return clearResult.future;
  }
}

class FailingAiSettingsStore implements AiSettingsStore {
  FailingAiSettingsStore({
    this.failLoad = false,
    this.failSave = false,
    this.failClear = false,
  });

  final bool failLoad;
  final bool failSave;
  final bool failClear;

  @override
  Future<AiSettings> load() async {
    if (failLoad) throw StateError('storage load details');
    return const AiSettings(
      apiKey: 'secret-key',
      endpoint: 'https://example.com/chat/completions',
      model: 'custom-model',
    );
  }

  @override
  Future<void> save(AiSettings settings) async {
    if (failSave) throw StateError('storage save details');
  }

  @override
  Future<void> clearApiKey() async {
    if (failClear) throw StateError('storage clear details');
  }
}

const generatedQuestion = Question(
  id: 'generated-1',
  category: 'Biology',
  prompt: 'Generated question',
  options: ['One', 'Two', 'Three', 'Four'],
  correctIndex: 0,
  explanation: 'Generated explanation',
);

StudySet makeDraft({List<Question>? questions}) => StudySet(
  id: 'draft-set',
  title: 'Biology review',
  folderId: 'biology',
  source: StudySetSource.pdfAi,
  questions: questions ?? [generatedQuestion],
);

class DraftEditorHarness {
  StudySet? result;
  bool completed = false;
}

Future<DraftEditorHarness> pumpDraftEditor(
  WidgetTester tester, {
  required StudySet draft,
  required LibraryController library,
}) async {
  final harness = DraftEditorHarness();
  await tester.pumpWidget(
    MaterialApp(
      theme: mindScrollDarkTheme,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              harness.result = await Navigator.push<StudySet>(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      SetEditorScreen.draft(draftSet: draft, library: library),
                ),
              );
              harness.completed = true;
            },
            child: const Text('Open draft'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open draft'));
  await tester.pumpAndSettle();
  return harness;
}

Future<void> addReviewedQuestion(WidgetTester tester) async {
  await tester.tap(find.text('+ Add Question'));
  await tester.pumpAndSettle();
  expect(find.text('Generate from PDF'), findsNothing);
  expect(find.text('Add Question'), findsOneWidget);
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(1), 'Added during review');
  await tester.enterText(fields.at(2), 'Reviewed A');
  await tester.enterText(fields.at(3), 'Reviewed B');
  await tester.enterText(fields.at(4), 'Reviewed C');
  await tester.enterText(fields.at(5), 'Reviewed D');
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

typedef FakeGenerate = Future<List<QuestionDraft>> Function({
  required AiSettings settings,
  required String text,
  required int count,
});

class FakePdfPicker implements PdfPicker {
  FakePdfPicker(this.onPick);

  final Future<List<PickedPdf>> Function() onPick;
  int calls = 0;

  @override
  Future<List<PickedPdf>> pickPdfs() {
    calls++;
    return onPick();
  }
}

class FakePdfTextService implements PdfTextService {
  FakePdfTextService(this.onExtract);

  final Future<PreparedPdfText> Function(String path) onExtract;
  final paths = <String>[];

  @override
  Future<PreparedPdfText> extract(String path) {
    paths.add(path);
    return onExtract(path);
  }
}

class FakeQuestionGenerator implements QuestionGenerator {
  FakeQuestionGenerator(this.onGenerate);

  final FakeGenerate onGenerate;
  int calls = 0;
  String? lastText;
  int? lastCount;
  List<Question> lastExistingQuestions = const [];

  @override
  Future<List<QuestionDraft>> generate({
    required AiSettings settings,
    required String text,
    required int count,
    List<Question> existingQuestions = const [],
  }) {
    calls++;
    lastText = text;
    lastCount = count;
    lastExistingQuestions = existingQuestions;
    return onGenerate(settings: settings, text: text, count: count);
  }
}

class CountingLibraryController extends LibraryController {
  CountingLibraryController({required super.repository});

  int importCalls = 0;
  int addCalls = 0;
  bool failImports = false;
  bool failAdds = false;

  @override
  Future<StudySet> importStudySet(StudySet draft) {
    importCalls++;
    if (failImports) throw StateError('private import failure');
    return super.importStudySet(draft);
  }

  @override
  Future<void> addQuestions(String setId, List<Question> questions) {
    addCalls++;
    if (failAdds) throw StateError('private append failure');
    return super.addQuestions(setId, questions);
  }
}

class FixedIdLibraryController extends CountingLibraryController {
  FixedIdLibraryController({required super.repository});

  @override
  String newQuestionId() => 'collision';
}

Future<CountingLibraryController> makeImportLibrary({
  bool withFolder = true,
}) async {
  final library = CountingLibraryController(
    repository: InMemoryLibraryRepository(seed: false),
  );
  await library.load();
  if (withFolder) await library.createFolder('COMP4521');
  return library;
}

Future<InMemoryAiSettingsStore> configuredSettingsStore() async {
  final store = InMemoryAiSettingsStore();
  await store.save(const AiSettings(apiKey: 'test-key'));
  return store;
}

List<QuestionDraft> importDrafts() => const [
  QuestionDraft(
    category: 'Mobile apps',
    prompt: 'Which framework uses Dart?',
    type: QuestionType.mcq,
    options: ['Flutter', 'React Native', 'SwiftUI', 'Kotlin'],
    correctIndex: 0,
    explanation: 'Flutter applications are written in Dart.',
  ),
  QuestionDraft(
    category: 'Mobile apps',
    prompt: 'Flutter uses Dart.',
    type: QuestionType.trueFalse,
    options: ['True', 'False'],
    correctIndex: 0,
    explanation: '',
  ),
];

Future<void> pumpImport(
  WidgetTester tester, {
  required LibraryController library,
  required AiSettingsStore store,
  required PdfPicker picker,
  required PdfTextService textService,
  required QuestionGenerator generator,
  InternetConnectionChecker? internetConnection,
  StudySet? existingSet,
}) async {
  final checker = internetConnection ?? FakeInternetConnectionChecker();
  await tester.pumpWidget(
    MaterialApp(
      theme: mindScrollDarkTheme,
      home: existingSet == null
          ? PdfImportScreen(
              library: library,
              settingsStore: store,
              picker: picker,
              textService: textService,
              generator: generator,
              internetConnection: checker,
            )
          : PdfImportScreen.existingSet(
              library: library,
              settingsStore: store,
              picker: picker,
              textService: textService,
              generator: generator,
              internetConnection: checker,
              setId: existingSet.id,
              setTitle: existingSet.title,
            ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> choosePdf(WidgetTester tester) async {
  await tester.tap(find.text('Select PDFs'));
  await tester.pumpAndSettle();
}

/// The default 800x600 surface clips the first study-set card's options
/// button behind the bottom navigation bar; use a phone-sized viewport.
void usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0; // logical 360x800
  addTearDown(tester.view.reset);
}

Finder navigationSemantics(String label, bool selected) {
  return find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.label == label &&
        widget.properties.selected == selected,
  );
}

void main() {
  group('AI settings', () {
    testWidgets('loads the default endpoint and model', (tester) async {
      final store = InMemoryAiSettingsStore();

      await pumpAiSettings(tester, store);

      expect(find.text(AiSettings.defaultEndpoint), findsOneWidget);
      expect(find.text(AiSettings.defaultModel), findsOneWidget);
    });

    testWidgets('invalid input shows validation and is not saved', (
      tester,
    ) async {
      final store = InMemoryAiSettingsStore();
      await pumpAiSettings(tester, store);

      await tester.tap(find.text('Save settings'));
      await tester.pump();

      expect(find.text('Enter an API key'), findsOneWidget);
      expect((await store.load()).apiKey, isEmpty);
    });

    testWidgets('valid save persists trimmed values', (tester) async {
      final store = InMemoryAiSettingsStore();
      await pumpAiSettings(tester, store);
      final fields = find.byType(TextField);

      await tester.enterText(fields.at(0), '  secret-key  ');
      await tester.enterText(
        fields.at(1),
        '  https://example.com/chat/completions  ',
      );
      await tester.enterText(fields.at(2), '  custom-model  ');
      await tester.tap(find.text('Save settings'));
      await tester.pumpAndSettle();

      final saved = await store.load();
      expect(saved.apiKey, 'secret-key');
      expect(saved.endpoint, 'https://example.com/chat/completions');
      expect(saved.model, 'custom-model');
      expect(find.text('Settings saved'), findsOneWidget);
    });

    testWidgets('show and hide toggle API key obscuring', (tester) async {
      final store = InMemoryAiSettingsStore();
      await pumpAiSettings(tester, store);
      final apiKeyField = find.byType(TextField).first;

      expect(tester.widget<TextField>(apiKeyField).obscureText, isTrue);
      await tester.tap(find.byTooltip('Show API key'));
      await tester.pump();
      expect(tester.widget<TextField>(apiKeyField).obscureText, isFalse);
      await tester.tap(find.byTooltip('Hide API key'));
      await tester.pump();
      expect(tester.widget<TextField>(apiKeyField).obscureText, isTrue);
    });

    testWidgets('Clear API key removes only the key', (tester) async {
      final store = InMemoryAiSettingsStore();
      await store.save(
        const AiSettings(
          apiKey: 'secret-key',
          endpoint: 'https://example.com/chat/completions',
          model: 'custom-model',
        ),
      );
      await pumpAiSettings(tester, store);

      await tester.tap(find.text('Clear API key'));
      await tester.pumpAndSettle();

      final saved = await store.load();
      expect(saved.apiKey, isEmpty);
      expect(saved.endpoint, 'https://example.com/chat/completions');
      expect(saved.model, 'custom-model');
      expect(find.text('https://example.com/chat/completions'), findsOneWidget);
      expect(find.text('custom-model'), findsOneWidget);
      expect(find.text('API key cleared'), findsOneWidget);
    });

    testWidgets('initial load disables controls and does not overwrite input', (
      tester,
    ) async {
      final store = ControlledAiSettingsStore();
      await tester.pumpWidget(
        MaterialApp(
          theme: mindScrollDarkTheme,
          home: AiSettingsScreen(store: store),
        ),
      );
      await tester.pump();
      final fields = find.byType(TextField);

      expect(tester.widget<TextField>(fields.at(0)).enabled, isFalse);
      expect(tester.widget<TextField>(fields.at(1)).enabled, isFalse);
      expect(tester.widget<TextField>(fields.at(2)).enabled, isFalse);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save settings'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Clear API key'),
            )
            .onPressed,
        isNull,
      );

      tester.widget<TextField>(fields.at(0)).controller!.text =
          'typed-before-load';
      await tester.pump();
      store.loadResult.complete(
        const AiSettings(
          apiKey: 'stored-key',
          endpoint: 'https://stored.example.com/chat/completions',
          model: 'stored-model',
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextField>(fields.at(0)).controller!.text,
        'typed-before-load',
      );
      expect(tester.widget<TextField>(fields.at(0)).enabled, isTrue);
    });

    testWidgets('save is serialized and blocks clear until it completes', (
      tester,
    ) async {
      final store = ControlledAiSettingsStore();
      store.loadResult.complete(const AiSettings(apiKey: 'secret-key'));
      await pumpAiSettings(tester, store);

      await tester.tap(find.text('Save settings'));
      await tester.pump();
      await tester.tap(find.text('Save settings'));
      await tester.tap(find.text('Clear API key'));
      await tester.pump();

      expect(store.saveCalls, 1);
      expect(store.clearCalls, 0);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save settings'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Clear API key'),
            )
            .onPressed,
        isNull,
      );

      store.saveResult.complete();
      await tester.pumpAndSettle();
      expect(find.text('Settings saved'), findsOneWidget);
    });

    testWidgets('clear is serialized and changes only the key on success', (
      tester,
    ) async {
      final store = ControlledAiSettingsStore();
      store.loadResult.complete(
        const AiSettings(
          apiKey: 'secret-key',
          endpoint: 'https://example.com/chat/completions',
          model: 'custom-model',
        ),
      );
      await pumpAiSettings(tester, store);

      await tester.tap(find.text('Clear API key'));
      await tester.pump();
      await tester.tap(find.text('Clear API key'));
      await tester.tap(find.text('Save settings'));
      await tester.pump();

      expect(store.clearCalls, 1);
      expect(store.saveCalls, 0);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'secret-key',
      );

      store.clearResult.complete();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        isEmpty,
      );
      expect(find.text('https://example.com/chat/completions'), findsOneWidget);
      expect(find.text('custom-model'), findsOneWidget);
      expect(find.text('API key cleared'), findsOneWidget);
    });

    testWidgets('load failure shows controlled feedback', (tester) async {
      await pumpAiSettings(tester, FailingAiSettingsStore(failLoad: true));

      expect(
        find.text('Could not load settings. Reopen AI Settings and try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('storage load details'), findsNothing);
    });

    testWidgets('save failure shows controlled feedback', (tester) async {
      await pumpAiSettings(tester, FailingAiSettingsStore(failSave: true));

      await tester.tap(find.text('Save settings'));
      await tester.pumpAndSettle();

      expect(find.text('Could not save settings. Try again.'), findsOneWidget);
      expect(find.textContaining('storage save details'), findsNothing);
    });

    testWidgets(
      'clear failure preserves the key and shows controlled feedback',
      (tester) async {
        await pumpAiSettings(tester, FailingAiSettingsStore(failClear: true));

        await tester.tap(find.text('Clear API key'));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<TextField>(find.byType(TextField).first)
              .controller!
              .text,
          'secret-key',
        );
        expect(
          find.text('Could not clear API key. Try again.'),
          findsOneWidget,
        );
        expect(find.textContaining('storage clear details'), findsNothing);
      },
    );
  });

  group('AI draft set editor', () {
    late LibraryController library;

    setUp(() async {
      library = LibraryController(
        repository: InMemoryLibraryRepository(seed: false),
      );
      await library.load();
    });

    testWidgets('add edit and delete stay isolated until Save set pops draft', (
      tester,
    ) async {
      final draft = makeDraft();
      final harness = await pumpDraftEditor(
        tester,
        draft: draft,
        library: library,
      );

      expect(find.text('AI draft'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit question'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).at(1),
        'Edited during review',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Edited during review'), findsOneWidget);
      expect(find.text('Generated question'), findsNothing);
      expect(library.studySets, isEmpty);
      expect(draft.questions.single.prompt, 'Generated question');

      await addReviewedQuestion(tester);
      expect(find.text('2 Questions'), findsOneWidget);
      expect(find.text('Added during review'), findsOneWidget);
      expect(library.studySets, isEmpty);

      await tester.tap(find.byTooltip('Delete question').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text('1 Questions'), findsOneWidget);
      expect(find.text('Edited during review'), findsNothing);
      expect(find.text('Added during review'), findsOneWidget);
      expect(library.studySets, isEmpty);
      expect(draft.questions.single.prompt, 'Generated question');

      await tester.tap(find.text('Save set'));
      await tester.pumpAndSettle();

      expect(harness.completed, isTrue);
      final saved = harness.result!;
      expect(saved.id, draft.id);
      expect(saved.title, draft.title);
      expect(saved.source, StudySetSource.pdfAi);
      expect(saved.questions, hasLength(1));
      expect(saved.questions.single.prompt, 'Added during review');
      expect(library.studySets, isEmpty);
    });

    testWidgets('empty draft disables Save set and explains requirement', (
      tester,
    ) async {
      final harness = await pumpDraftEditor(
        tester,
        draft: makeDraft(),
        library: library,
      );

      await tester.tap(find.byTooltip('Delete question'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text('0 Questions'), findsOneWidget);
      expect(
        find.text('At least one question is required before saving.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Save set'))
            .onPressed,
        isNull,
      );
      expect(harness.completed, isFalse);
      expect(library.studySets, isEmpty);
    });

    testWidgets('dirty back requires confirmation and Discard returns null', (
      tester,
    ) async {
      final draft = makeDraft();
      final harness = await pumpDraftEditor(
        tester,
        draft: draft,
        library: library,
      );
      await tester.tap(find.byTooltip('Edit question'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).at(1),
        'Unsaved review edit',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Discard draft changes?'), findsOneWidget);
      expect(harness.completed, isFalse);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved review edit'), findsOneWidget);
      expect(harness.completed, isFalse);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();

      expect(harness.completed, isTrue);
      expect(harness.result, isNull);
      expect(library.studySets, isEmpty);
      expect(draft.questions.single.prompt, 'Generated question');
    });

    testWidgets('clean draft back pops without confirmation', (tester) async {
      final harness = await pumpDraftEditor(
        tester,
        draft: makeDraft(),
        library: library,
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('Discard draft changes?'), findsNothing);
      expect(harness.completed, isTrue);
      expect(harness.result, isNull);
      expect(library.studySets, isEmpty);
    });
  });

  importFlowTests();
}

FakeQuestionGenerator successfulGenerator() => FakeQuestionGenerator(
  ({
    required AiSettings settings,
    required String text,
    required int count,
  }) async => importDrafts(),
);

FakeQuestionGenerator failingGenerator(String message) => FakeQuestionGenerator(
  ({
    required AiSettings settings,
    required String text,
    required int count,
  }) async => throw QuestionGenerationException(message),
);

void importFlowTests() {
  group('PDF import flow', () {
    testWidgets('PDF remove control exposes a 48dp tap target', (tester) async {
      final library = await makeImportLibrary();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [PickedPdf(name: 'one.pdf', path: '/one.pdf')],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('Text', false),
        ),
        generator: successfulGenerator(),
      );
      await choosePdf(tester);

      final removeButton = find.ancestor(
        of: find.byTooltip('Remove one.pdf'),
        matching: find.byType(IconButton),
      );
      final size = tester.getSize(removeButton);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });

    testWidgets('dashboard opens import route without selecting a third tab', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final store = await configuredSettingsStore();
      final picker = FakePdfPicker(() async => const <PickedPdf>[]);
      final textService = FakePdfTextService(
        (_) async => const PreparedPdfText('Text', false),
      );
      final generator = successfulGenerator();
      await tester.pumpWidget(
        MaterialApp(
          theme: mindScrollDarkTheme,
          home: Dashboard(
            library: library,
            streak: emptyStreakController(),
            settingsStore: store,
            pdfPicker: picker,
            pdfTextService: textService,
            questionGenerator: generator,
            internetConnection: FakeInternetConnectionChecker(),
            feedbackSounds: const SilentFeedbackSounds(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(navigationSemantics('Home', true), findsOneWidget);
      expect(navigationSemantics('Import PDF', false), findsOneWidget);

      await tester.tap(find.text('Import PDF'));
      await tester.pumpAndSettle();

      expect(find.byType(PdfImportScreen), findsOneWidget);
      expect(find.text('Study-set title'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(navigationSemantics('Home', true), findsOneWidget);
      expect(navigationSemantics('Import PDF', false), findsOneWidget);
    });

    testWidgets('selecting COMP4521 extracts text and derives editable title', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final store = await configuredSettingsStore();
      final picker = FakePdfPicker(
        () async => const [
          PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
        ],
      );
      final textService = FakePdfTextService(
        (_) async => const PreparedPdfText('Course text', false),
      );
      await pumpImport(
        tester,
        library: library,
        store: store,
        picker: picker,
        textService: textService,
        generator: successfulGenerator(),
      );

      await choosePdf(tester);

      expect(find.text('COMP4521.pdf'), findsOneWidget);
      expect(textService.paths, ['/course.pdf']);
      expect(find.text('PDF text ready'), findsOneWidget);
      final fields = find.byType(TextField);
      expect(
        tester.widget<TextField>(fields.at(0)).controller!.text,
        'COMP4521',
      );
      expect(tester.widget<TextField>(fields.at(1)).controller!.text, '10');

      await tester.enterText(fields.at(0), 'Mobile application development');
      expect(
        tester.widget<TextField>(fields.at(0)).controller!.text,
        'Mobile application development',
      );
      expect(library.studySets, isEmpty);
    });

    testWidgets(
      'offline extraction shows the internet prompt and blocks generation',
      (tester) async {
        final library = await makeImportLibrary();
        final generator = successfulGenerator();
        final checker = FakeInternetConnectionChecker(online: false);
        await pumpImport(
          tester,
          library: library,
          store: await configuredSettingsStore(),
          picker: FakePdfPicker(
            () async => const [
              PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
            ],
          ),
          textService: FakePdfTextService(
            (_) async => const PreparedPdfText('Course text', false),
          ),
          generator: generator,
          internetConnection: checker,
        );

        await choosePdf(tester);

        expect(checker.checks, greaterThanOrEqualTo(1));
        expect(find.text('Please connect to the internet'), findsOneWidget);
        expect(find.text('PDF text ready'), findsNothing);

        await tester.ensureVisible(find.text('Generate questions'));
        await tester.tap(find.text('Generate questions'));
        await tester.pumpAndSettle();

        expect(generator.calls, 0);
        expect(find.text('Please connect to the internet'), findsOneWidget);
      },
    );

    testWidgets('connection loss after extraction blocks before the AI call', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final generator = successfulGenerator();
      final checker = FakeInternetConnectionChecker();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('Course text', false),
        ),
        generator: generator,
        internetConnection: checker,
      );

      await choosePdf(tester);
      expect(find.text('PDF text ready'), findsOneWidget);

      checker.online = false;
      await tester.ensureVisible(find.text('Generate questions'));
      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();

      expect(generator.calls, 0);
      expect(find.text('Please connect to the internet'), findsOneWidget);
    });

    testWidgets('reconnecting allows generation without reselecting PDFs', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final generator = successfulGenerator();
      final checker = FakeInternetConnectionChecker(online: false);
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('Course text', false),
        ),
        generator: generator,
        internetConnection: checker,
      );

      await choosePdf(tester);
      expect(find.text('Please connect to the internet'), findsOneWidget);

      checker.online = true;
      await tester.ensureVisible(find.text('Generate questions'));
      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();

      expect(generator.calls, 1);
      expect(find.text('AI draft'), findsOneWidget);
    });

    testWidgets('missing API key shows settings guidance and saves nothing', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final generator = successfulGenerator();
      await pumpImport(
        tester,
        library: library,
        store: InMemoryAiSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('Course text', false),
        ),
        generator: generator,
      );
      await choosePdf(tester);

      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();

      expect(find.textContaining('API key'), findsOneWidget);
      expect(find.textContaining('AI Settings'), findsOneWidget);
      expect(find.text('AI Settings'), findsOneWidget);
      expect(generator.calls, 0);
      expect(library.importCalls, 0);
      expect(library.studySets, isEmpty);
    });

    testWidgets(
      'review edits save exactly one PDF AI set and return dashboard',
      (tester) async {
        final library = await makeImportLibrary();
        final store = await configuredSettingsStore();
        await tester.pumpWidget(
          MaterialApp(
            theme: mindScrollDarkTheme,
            home: Dashboard(
              library: library,
              streak: emptyStreakController(),
              settingsStore: store,
              pdfPicker: FakePdfPicker(
                () async => const [
                  PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
                ],
              ),
              pdfTextService: FakePdfTextService(
                (_) async => const PreparedPdfText('Course text', false),
              ),
              questionGenerator: successfulGenerator(),
              internetConnection: FakeInternetConnectionChecker(),
              feedbackSounds: const SilentFeedbackSounds(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Import PDF'));
        await tester.pumpAndSettle();
        await choosePdf(tester);
        await tester.enterText(
          find.byType(TextField).first,
          'COMP4521 reviewed set',
        );

        await tester.tap(find.text('Generate questions'));
        await tester.pumpAndSettle();

        expect(find.text('AI draft'), findsOneWidget);
        expect(library.studySets, isEmpty);
        expect(library.importCalls, 0);

        await tester.tap(find.byTooltip('Edit question').first);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).at(1),
          'Edited during import review',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(library.studySets, isEmpty);

        await tester.tap(find.text('Save set'));
        await tester.pumpAndSettle();

        expect(find.byType(Dashboard), findsOneWidget);
        expect(find.text('Study set created'), findsOneWidget);
        expect(find.text('COMP4521 reviewed set'), findsOneWidget);
        expect(find.text('PDF (AI-Generated)'), findsOneWidget);
        expect(library.importCalls, 1);
        expect(library.studySets, hasLength(1));
        final saved = library.studySets.single;
        expect(saved.source, StudySetSource.pdfAi);
        expect(saved.title, 'COMP4521 reviewed set');
        expect(saved.questions.first.prompt, 'Edited during import review');
        expect(
          saved.questions.map((question) => question.id).toSet(),
          hasLength(2),
        );
        final repository = library.repository as InMemoryLibraryRepository;
        expect(repository.studySets.single.questions, hasLength(2));
      },
    );

    testWidgets('cancelling clean draft review saves nothing', (tester) async {
      final library = await makeImportLibrary();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('Course text', false),
        ),
        generator: successfulGenerator(),
      );
      await choosePdf(tester);
      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();
      expect(find.text('AI draft'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.byType(PdfImportScreen), findsOneWidget);
      expect(find.textContaining('No study set was saved'), findsOneWidget);
      expect(library.importCalls, 0);
      expect(library.studySets, isEmpty);
    });

    testWidgets('extraction failure is inline and persists nothing', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'Scanned.pdf', path: '/scanned.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (_) async => throw const PdfTextException(
            'No embedded text found. Choose a text-based PDF.',
          ),
        ),
        generator: successfulGenerator(),
      );

      await choosePdf(tester);

      expect(find.textContaining('No embedded text found'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Generate questions'),
            )
            .onPressed,
        isNull,
      );
      expect(library.importCalls, 0);
      expect(library.studySets, isEmpty);
    });

    testWidgets('generator failure is inline and persists nothing', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('Course text', false),
        ),
        generator: failingGenerator('AI request failed (503): unavailable'),
      );
      await choosePdf(tester);

      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();

      expect(find.textContaining('AI request failed (503)'), findsOneWidget);
      expect(find.byType(SetEditorScreen), findsNothing);
      expect(library.importCalls, 0);
      expect(library.studySets, isEmpty);
    });

    testWidgets('invalid AI response is rejected without a partial set', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('Course text', false),
        ),
        generator: failingGenerator('AI returned the wrong question count'),
      );
      await choosePdf(tester);

      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();

      expect(find.text('AI returned the wrong question count'), findsOneWidget);
      expect(find.byType(SetEditorScreen), findsNothing);
      expect(library.importCalls, 0);
      expect(library.studySets, isEmpty);
    });

    testWidgets('truncated extraction displays first-part notice', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('First section', true),
        ),
        generator: successfulGenerator(),
      );

      await choosePdf(tester);

      expect(find.textContaining('Only the first part'), findsOneWidget);
      expect(library.studySets, isEmpty);
    });

    testWidgets(
      'empty folder library explains requirement and blocks generate',
      (tester) async {
        final library = await makeImportLibrary(withFolder: false);
        await pumpImport(
          tester,
          library: library,
          store: await configuredSettingsStore(),
          picker: FakePdfPicker(
            () async => const [
              PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
            ],
          ),
          textService: FakePdfTextService(
            (_) async => const PreparedPdfText('Course text', false),
          ),
          generator: successfulGenerator(),
        );
        await choosePdf(tester);

        expect(find.text('Create a folder first'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Generate questions'),
              )
              .onPressed,
          isNull,
        );
        expect(library.studySets, isEmpty);
      },
    );

    testWidgets('cancelled selection preserves previous file title and text', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final results = <List<PickedPdf>>[
        const [PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf')],
        const <PickedPdf>[],
      ];
      var pickIndex = 0;
      final picker = FakePdfPicker(() async => results[pickIndex++]);
      final textService = FakePdfTextService(
        (_) async => const PreparedPdfText('Original prepared text', false),
      );
      final generator = successfulGenerator();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: picker,
        textService: textService,
        generator: generator,
      );
      await choosePdf(tester);
      await tester.enterText(find.byType(TextField).first, 'Keep this title');

      await choosePdf(tester);

      expect(picker.calls, 2);
      expect(textService.paths, ['/course.pdf']);
      expect(find.text('COMP4521.pdf'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Keep this title',
      );

      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();
      expect(generator.lastText, 'File: COMP4521.pdf Original prepared text');
      expect(library.studySets, isEmpty);
    });

    testWidgets(
      'replacement PDF replaces text without overwriting custom title',
      (tester) async {
        final library = await makeImportLibrary();
        final results = <List<PickedPdf>>[
          const [PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf')],
          const [PickedPdf(name: 'New.pdf', path: '/new.pdf')],
        ];
        var pickIndex = 0;
        final picker = FakePdfPicker(() async => results[pickIndex++]);
        final textService = FakePdfTextService(
          (path) async => PreparedPdfText('Text from $path', false),
        );
        final generator = successfulGenerator();
        await pumpImport(
          tester,
          library: library,
          store: await configuredSettingsStore(),
          picker: picker,
          textService: textService,
          generator: generator,
        );
        await choosePdf(tester);
        await tester.enterText(find.byType(TextField).first, 'Keep this title');

        await choosePdf(tester);

        expect(find.text('New.pdf'), findsOneWidget);
        expect(textService.paths, ['/course.pdf', '/new.pdf']);
        expect(
          tester
              .widget<TextField>(find.byType(TextField).first)
              .controller!
              .text,
          'Keep this title',
        );

        await tester.tap(find.text('Generate questions'));
        await tester.pumpAndSettle();
        expect(generator.lastText, 'File: New.pdf Text from /new.pdf');
        expect(library.studySets, isEmpty);
      },
    );

    testWidgets('busy states prevent concurrent extraction and generation', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final extraction = Completer<PreparedPdfText>();
      final generation = Completer<List<QuestionDraft>>();
      final picker = FakePdfPicker(
        () async => const [
          PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
        ],
      );
      final textService = FakePdfTextService((_) => extraction.future);
      final generator = FakeQuestionGenerator(
        ({
          required AiSettings settings,
          required String text,
          required int count,
        }) => generation.future,
      );
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: picker,
        textService: textService,
        generator: generator,
      );

      await tester.tap(find.text('Select PDFs'));
      await tester.pump();

      expect(textService.paths, ['/course.pdf']);
      expect(find.textContaining('Extracting 1 of 1'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Select PDFs'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).first).enabled,
        isFalse,
      );
      await tester.tap(find.text('Select PDFs'));
      expect(picker.calls, 1);

      extraction.complete(const PreparedPdfText('Course text', false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generate questions'));
      await tester.pump();

      expect(generator.calls, 1);
      expect(find.textContaining('Generating questions'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('Remove COMP4521.pdf'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Select PDFs'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Generate questions'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Generate questions'));
      expect(generator.calls, 1);

      generation.complete(importDrafts());
      await tester.pumpAndSettle();

      expect(find.text('AI draft'), findsOneWidget);
      expect(library.importCalls, 0);
      expect(library.studySets, isEmpty);
    });

    testWidgets(
      'ten files extract sequentially and use one shared AI request',
      (tester) async {
        // The 800x600 default surface puts extraction progress below the fold.
        usePhoneViewport(tester);
        final library = await makeImportLibrary();
        final files = [
          for (var index = 1; index <= 10; index++)
            PickedPdf(name: '$index.pdf', path: '/$index.pdf'),
        ];
        final firstExtraction = Completer<PreparedPdfText>();
        final textService = FakePdfTextService((path) {
          if (path == '/1.pdf') return firstExtraction.future;
          return Future.value(PreparedPdfText('Text from $path', false));
        });
        final generator = successfulGenerator();
        await pumpImport(
          tester,
          library: library,
          store: await configuredSettingsStore(),
          picker: FakePdfPicker(() async => files),
          textService: textService,
          generator: generator,
        );

        await tester.tap(find.text('Select PDFs'));
        await tester.pump();
        expect(textService.paths, ['/1.pdf']);
        await tester.scrollUntilVisible(
          find.textContaining('1 of 10'),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.textContaining('1 of 10'), findsOneWidget);
        firstExtraction.complete(const PreparedPdfText('First text', false));
        await tester.pumpAndSettle();

        expect(textService.paths, files.map((file) => file.path).toList());
        expect(find.text('10.pdf'), findsOneWidget);
        await tester.enterText(find.byType(TextField).last, '7');
        await tester.ensureVisible(
          find.text('Generate questions', skipOffstage: false),
        );
        await tester.tap(find.text('Generate questions'));
        await tester.pumpAndSettle();

        expect(generator.calls, 1);
        expect(generator.lastCount, 7);
        expect(generator.lastText, contains('File: 1.pdf'));
        expect(generator.lastText, contains('File: 10.pdf'));
        expect(find.text('AI draft'), findsOneWidget);
      },
    );

    testWidgets(
      'over-limit and cancelled selections preserve the valid preparation',
      (tester) async {
        final library = await makeImportLibrary();
        final results = <List<PickedPdf>>[
          const [PickedPdf(name: 'valid.pdf', path: '/valid.pdf')],
          [
            for (var index = 0; index < 11; index++)
              PickedPdf(name: '$index.pdf', path: '/$index.pdf'),
          ],
          const [],
        ];
        var pickIndex = 0;
        final textService = FakePdfTextService(
          (_) async => const PreparedPdfText('Original prepared text', false),
        );
        final generator = successfulGenerator();
        await pumpImport(
          tester,
          library: library,
          store: await configuredSettingsStore(),
          picker: FakePdfPicker(() async => results[pickIndex++]),
          textService: textService,
          generator: generator,
        );
        await choosePdf(tester);

        await choosePdf(tester);
        expect(find.textContaining('up to 10'), findsOneWidget);
        expect(find.text('valid.pdf'), findsOneWidget);
        expect(textService.paths, ['/valid.pdf']);
        await choosePdf(tester);
        expect(textService.paths, ['/valid.pdf']);

        await tester.tap(find.text('Generate questions'));
        await tester.pumpAndSettle();
        expect(generator.calls, 1);
        expect(generator.lastText, 'File: valid.pdf Original prepared text');
      },
    );

    testWidgets(
      'duplicate paths are removed but equal names at new paths remain',
      (tester) async {
        final library = await makeImportLibrary();
        final textService = FakePdfTextService(
          (path) async => PreparedPdfText('Text from $path', false),
        );
        await pumpImport(
          tester,
          library: library,
          store: await configuredSettingsStore(),
          picker: FakePdfPicker(
            () async => const [
              PickedPdf(name: 'same.pdf', path: '/one.pdf'),
              PickedPdf(name: 'same.pdf', path: '/one.pdf'),
              PickedPdf(name: 'same.pdf', path: '/two.pdf'),
            ],
          ),
          textService: textService,
          generator: successfulGenerator(),
        );

        await choosePdf(tester);

        expect(textService.paths, ['/one.pdf', '/two.pdf']);
        expect(find.text('same.pdf'), findsNWidgets(2));
      },
    );

    testWidgets('a failed file is named and blocks all generation', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final generator = successfulGenerator();
      final textService = FakePdfTextService((path) async {
        if (path == '/scanned.pdf') {
          throw const PdfTextException('No embedded text found');
        }
        return const PreparedPdfText('Text', false);
      });
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'good.pdf', path: '/good.pdf'),
            PickedPdf(name: 'scanned.pdf', path: '/scanned.pdf'),
            PickedPdf(name: 'never.pdf', path: '/never.pdf'),
          ],
        ),
        textService: textService,
        generator: generator,
      );

      await choosePdf(tester);

      expect(find.textContaining('scanned.pdf'), findsWidgets);
      await tester.scrollUntilVisible(
        find.textContaining('No embedded text found'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('No embedded text found'), findsOneWidget);
      expect(textService.paths, ['/good.pdf', '/scanned.pdf']);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Generate questions'),
            )
            .onPressed,
        isNull,
      );
      expect(generator.calls, 0);
      expect(library.importCalls, 0);
    });

    testWidgets(
      'existing-set save retry reuses reviewed questions and unique IDs',
      (tester) async {
        final library = FixedIdLibraryController(
          repository: InMemoryLibraryRepository(seed: false),
        )..failAdds = true;
        await library.load();
        await library.createFolder('Folder');
        await library.createStudySet(
          title: 'Existing set',
          folderId: library.folders.single.id,
        );
        final target = library.studySets.single;
        await library.saveQuestion(
          target.id,
          const Question(
            id: 'collision',
            category: 'General',
            prompt: 'Existing question',
            options: ['A', 'B', 'C', 'D'],
            correctIndex: 0,
            explanation: '',
          ),
        );
        final before = library.setById(target.id)!;
        final generator = successfulGenerator();
        await pumpImport(
          tester,
          library: library,
          store: await configuredSettingsStore(),
          picker: FakePdfPicker(
            () async => const [PickedPdf(name: 'new.pdf', path: '/new.pdf')],
          ),
          textService: FakePdfTextService(
            (_) async => const PreparedPdfText('New text', false),
          ),
          generator: generator,
          existingSet: before,
        );
        await choosePdf(tester);
        await tester.tap(find.text('Generate questions'));
        await tester.pumpAndSettle();

        expect(find.text('2 Questions'), findsOneWidget);
        expect(find.text('Existing question'), findsNothing);
        expect(find.text('Add questions'), findsOneWidget);
        await tester.tap(find.text('Add questions'));
        await tester.pumpAndSettle();

        expect(find.text('Retry save'), findsOneWidget);
        expect(find.textContaining('private append failure'), findsNothing);
        expect(library.setById(target.id)!.questions, hasLength(1));
        expect(generator.calls, 1);
        expect(library.addCalls, 1);
        expect(library.importCalls, 0);

        library.failAdds = false;
        await tester.tap(find.text('Retry save'));
        await tester.pumpAndSettle();

        final saved = library.setById(target.id)!;
        expect(generator.calls, 1);
        expect(library.addCalls, 2);
        expect(library.importCalls, 0);
        expect(library.studySets, hasLength(1));
        expect(saved.questions.map((question) => question.id), [
          'collision',
          'collision-2',
          'collision-3',
        ]);
        expect(saved.title, before.title);
        expect(saved.folderId, before.folderId);
        expect(saved.source, before.source);
        expect(saved.lastReviewed, before.lastReviewed);
      },
    );

    testWidgets(
      'cancelled existing-set review and deleted target save nothing',
      (tester) async {
        final library = await makeImportLibrary();
        await library.createStudySet(
          title: 'Existing set',
          folderId: library.folders.single.id,
        );
        final target = library.studySets.single;
        final generator = successfulGenerator();
        await pumpImport(
          tester,
          library: library,
          store: await configuredSettingsStore(),
          picker: FakePdfPicker(
            () async => const [PickedPdf(name: 'new.pdf', path: '/new.pdf')],
          ),
          textService: FakePdfTextService(
            (_) async => const PreparedPdfText('New text', false),
          ),
          generator: generator,
          existingSet: target,
        );
        await choosePdf(tester);
        await tester.tap(find.text('Generate questions'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        expect(find.textContaining('No questions were added'), findsOneWidget);
        expect(library.setById(target.id)!.questions, isEmpty);
        expect(library.importCalls, 0);

        await tester.tap(find.text('Generate questions'));
        await tester.pumpAndSettle();
        await library.deleteStudySet(target.id);
        await tester.tap(find.text('Add questions'));
        await tester.pumpAndSettle();

        expect(find.text('Retry save'), findsOneWidget);
        expect(library.studySets, isEmpty);
        expect(library.importCalls, 0);
        expect(generator.calls, 2);
      },
    );

    testWidgets('new PDF selection clears a pending retry', (tester) async {
      final library = await makeImportLibrary();
      library.failImports = true;
      final generator = successfulGenerator();
      final picker = FakePdfPicker(
        () async => const [PickedPdf(name: 'new.pdf', path: '/new.pdf')],
      );
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: picker,
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('New text', false),
        ),
        generator: generator,
      );
      await choosePdf(tester);
      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save set'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Retry save'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Retry save'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Select PDFs'),
        -100,
        scrollable: find.byType(Scrollable).first,
      );
      await choosePdf(tester);

      expect(find.text('Retry save'), findsNothing);
      expect(generator.calls, 1);
    });

    testWidgets('dashboard editor opens existing-set PDF mode', (tester) async {
      usePhoneViewport(tester);
      final library = await makeImportLibrary();
      await library.createStudySet(
        title: 'Existing set',
        folderId: library.folders.single.id,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: mindScrollDarkTheme,
          home: Dashboard(
            library: library,
            streak: emptyStreakController(),
            settingsStore: await configuredSettingsStore(),
            pdfPicker: FakePdfPicker(() async => const []),
            pdfTextService: FakePdfTextService(
              (_) async => const PreparedPdfText('Text', false),
            ),
            questionGenerator: successfulGenerator(),
            internetConnection: FakeInternetConnectionChecker(),
            feedbackSounds: const SilentFeedbackSounds(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Study set options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit questions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ Add Question'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generate from PDF'));
      await tester.pumpAndSettle();

      expect(find.byType(PdfImportScreen), findsOneWidget);
      expect(find.text('Adding to Existing set'), findsOneWidget);
      expect(find.text('Study-set title'), findsNothing);
      expect(find.text('Destination folder'), findsNothing);
    });

    testWidgets('folder-detail editor opens the same existing-set mode', (
      tester,
    ) async {
      usePhoneViewport(tester);
      final library = await makeImportLibrary();
      await library.createStudySet(
        title: 'Existing set',
        folderId: library.folders.single.id,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: mindScrollDarkTheme,
          home: Dashboard(
            library: library,
            streak: emptyStreakController(),
            settingsStore: await configuredSettingsStore(),
            pdfPicker: FakePdfPicker(() async => const []),
            pdfTextService: FakePdfTextService(
              (_) async => const PreparedPdfText('Text', false),
            ),
            questionGenerator: successfulGenerator(),
            internetConnection: FakeInternetConnectionChecker(),
            feedbackSounds: const SilentFeedbackSounds(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('📁 COMP4521'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Study set options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit questions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ Add Question'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generate from PDF'));
      await tester.pumpAndSettle();

      expect(find.text('Adding to Existing set'), findsOneWidget);
      expect(find.text('Study-set title'), findsNothing);
      expect(library.importCalls, 0);
    });

    testWidgets(
      'reviewed PDF additions return to the same editor without a new set',
      (tester) async {
        usePhoneViewport(tester);
        final library = await makeImportLibrary();
        await library.createStudySet(
          title: 'Existing set',
          folderId: library.folders.single.id,
        );
        final target = library.studySets.single;
        await library.saveQuestion(
          target.id,
          const Question(
            id: 'existing-question',
            category: 'General',
            prompt: 'Keep this question',
            options: ['A', 'B', 'C', 'D'],
            correctIndex: 0,
            explanation: '',
          ),
        );
        final before = library.setById(target.id)!;
        final generator = successfulGenerator();
        await tester.pumpWidget(
          MaterialApp(
            theme: mindScrollDarkTheme,
            home: Dashboard(
              library: library,
              streak: emptyStreakController(),
              settingsStore: await configuredSettingsStore(),
              pdfPicker: FakePdfPicker(
                () async => const [
                  PickedPdf(name: 'one.pdf', path: '/one.pdf'),
                  PickedPdf(name: 'two.pdf', path: '/two.pdf'),
                ],
              ),
              pdfTextService: FakePdfTextService(
                (path) async => PreparedPdfText('Text from $path', false),
              ),
              questionGenerator: generator,
              internetConnection: FakeInternetConnectionChecker(),
              feedbackSounds: const SilentFeedbackSounds(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Study set options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit questions'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('+ Add Question'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Generate from PDF'));
        await tester.pumpAndSettle();
        await choosePdf(tester);
        await tester.tap(find.text('Generate questions'));
        await tester.pumpAndSettle();

        expect(find.text('2 Questions'), findsOneWidget);
        expect(find.text('Keep this question'), findsNothing);
        expect(library.importCalls, 0);
        await tester.tap(find.text('Add questions'));
        await tester.pumpAndSettle();

        expect(find.byType(SetEditorScreen), findsOneWidget);
        expect(find.text('3 Questions'), findsOneWidget);
        expect(generator.calls, 1);
        expect(library.importCalls, 0);
        expect(library.studySets, hasLength(1));
        final after = library.studySets.single;
        expect(after.questions.map((question) => question.prompt), [
          'Keep this question',
          'Which framework uses Dart?',
          'Flutter uses Dart.',
        ]);
        expect(after.id, before.id);
        expect(after.title, before.title);
        expect(after.folderId, before.folderId);
        expect(after.source, before.source);
        expect(after.lastReviewed, before.lastReviewed);
        expect(
          after.questions.map((question) => question.id).toSet(),
          hasLength(3),
        );
      },
    );

    testWidgets('one PDF caps the question count at 20', (tester) async {
      final library = await makeImportLibrary();
      final generator = successfulGenerator();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [PickedPdf(name: 'one.pdf', path: '/one.pdf')],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('Text', false),
        ),
        generator: generator,
      );
      await choosePdf(tester);

      expect(find.text('5–20 total · 20 per PDF'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '21');
      await tester.pump();
      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();

      expect(find.text('Choose between 5 and 20 questions'), findsOneWidget);
      expect(generator.calls, 0);
    });

    testWidgets('two PDFs raise the cap to 40 and allow 40 questions', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final generator = successfulGenerator();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'one.pdf', path: '/one.pdf'),
            PickedPdf(name: 'two.pdf', path: '/two.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('Text', false),
        ),
        generator: generator,
      );
      await choosePdf(tester);

      expect(find.text('5–40 total · 20 per PDF'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '41');
      await tester.pump();
      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();
      expect(find.text('Choose between 5 and 40 questions'), findsOneWidget);
      expect(generator.calls, 0);

      await tester.enterText(find.byType(TextField).last, '40');
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '+'))
            .onPressed,
        isNull,
      );
      await tester.ensureVisible(find.text('Generate questions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();
      expect(generator.calls, 1);
      expect(generator.lastCount, 40);
    });

    testWidgets(
      'removing a PDF recombines cached text without re-reading files',
      (tester) async {
        final library = await makeImportLibrary();
        final textService = FakePdfTextService(
          (path) async => PreparedPdfText('Text from $path', false),
        );
        final generator = successfulGenerator();
        await pumpImport(
          tester,
          library: library,
          store: await configuredSettingsStore(),
          picker: FakePdfPicker(
            () async => const [
              PickedPdf(name: 'one.pdf', path: '/one.pdf'),
              PickedPdf(name: 'two.pdf', path: '/two.pdf'),
            ],
          ),
          textService: textService,
          generator: generator,
        );
        await choosePdf(tester);
        expect(textService.paths, ['/one.pdf', '/two.pdf']);

        await tester.tap(find.byTooltip('Remove two.pdf'));
        await tester.pumpAndSettle();

        expect(textService.paths, ['/one.pdf', '/two.pdf']);
        expect(find.text('two.pdf'), findsNothing);
        expect(find.text('one.pdf'), findsOneWidget);
        expect(find.text('PDF text ready'), findsOneWidget);

        await tester.tap(find.text('Generate questions'));
        await tester.pumpAndSettle();
        expect(generator.lastText, 'File: one.pdf Text from /one.pdf');
      },
    );

    testWidgets('removing the first PDF updates an auto-derived title', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'first.pdf', path: '/first.pdf'),
            PickedPdf(name: 'second.pdf', path: '/second.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (path) async => PreparedPdfText('Text from $path', false),
        ),
        generator: successfulGenerator(),
      );
      await choosePdf(tester);

      await tester.tap(find.byTooltip('Remove first.pdf'));
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'second',
      );
    });

    testWidgets('removing the first PDF preserves an edited title', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'first.pdf', path: '/first.pdf'),
            PickedPdf(name: 'second.pdf', path: '/second.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (path) async => PreparedPdfText('Text from $path', false),
        ),
        generator: successfulGenerator(),
      );
      await choosePdf(tester);
      await tester.enterText(find.byType(TextField).first, 'Custom title');
      await tester.pump();

      await tester.tap(find.byTooltip('Remove first.pdf'));
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Custom title',
      );
    });

    testWidgets(
      'removing the last PDF resets preparation and disables generation',
      (tester) async {
        final library = await makeImportLibrary();
        final textService = FakePdfTextService(
          (_) async => const PreparedPdfText('Text', false),
        );
        await pumpImport(
          tester,
          library: library,
          store: await configuredSettingsStore(),
          picker: FakePdfPicker(
            () async => const [PickedPdf(name: 'one.pdf', path: '/one.pdf')],
          ),
          textService: textService,
          generator: successfulGenerator(),
        );
        await choosePdf(tester);

        await tester.tap(find.byTooltip('Remove one.pdf'));
        await tester.pumpAndSettle();

        expect(textService.paths, ['/one.pdf']);
        expect(find.text('No PDFs selected'), findsOneWidget);
        expect(
          find.text('Select 1–10 PDFs to extract their text.'),
          findsOneWidget,
        );
        expect(find.text('5–20 questions'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Generate questions'),
              )
              .onPressed,
          isNull,
        );
      },
    );

    testWidgets('PDF removal is disabled while extraction is running', (
      tester,
    ) async {
      final extraction = Completer<PreparedPdfText>();
      final textService = FakePdfTextService((_) => extraction.future);
      await pumpImport(
        tester,
        library: await makeImportLibrary(),
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'one.pdf', path: '/one.pdf'),
            PickedPdf(name: 'two.pdf', path: '/two.pdf'),
          ],
        ),
        textService: textService,
        generator: successfulGenerator(),
      );
      await tester.tap(find.text('Select PDFs'));
      await tester.pump();

      IconButton removeButton(String name) => tester.widget<IconButton>(
        find.ancestor(
          of: find.byTooltip('Remove $name'),
          matching: find.byType(IconButton),
        ),
      );
      expect(removeButton('one.pdf').onPressed, isNull);

      extraction.complete(const PreparedPdfText('Text', false));
      await tester.pumpAndSettle();
      expect(removeButton('one.pdf').onPressed, isNotNull);
    });

    testWidgets('removing a PDF clamps the count and shows the limit notice', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'one.pdf', path: '/one.pdf'),
            PickedPdf(name: 'two.pdf', path: '/two.pdf'),
          ],
        ),
        textService: FakePdfTextService(
          (path) async => PreparedPdfText('Text from $path', false),
        ),
        generator: successfulGenerator(),
      );
      await choosePdf(tester);
      await tester.enterText(find.byType(TextField).last, '40');
      await tester.pump();

      await tester.tap(find.byTooltip('Remove two.pdf'));
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        '20',
      );
      expect(find.text('5–20 total · 20 per PDF'), findsOneWidget);
      expect(
        find.text(
          'The selection lowered the maximum to 20 questions; '
          'the count was reduced to 20.',
        ),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField).last, '19');
      await tester.pump();
      expect(find.textContaining('lowered the maximum'), findsNothing);
    });

    testWidgets('removing a failed PDF re-extracts the remaining selection', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final textService = FakePdfTextService((path) async {
        if (path == '/bad.pdf') {
          throw const PdfTextException('No embedded text found');
        }
        return PreparedPdfText('Text from $path', false);
      });
      final generator = successfulGenerator();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [
            PickedPdf(name: 'good.pdf', path: '/good.pdf'),
            PickedPdf(name: 'bad.pdf', path: '/bad.pdf'),
            PickedPdf(name: 'never.pdf', path: '/never.pdf'),
          ],
        ),
        textService: textService,
        generator: generator,
      );
      await choosePdf(tester);
      expect(textService.paths, ['/good.pdf', '/bad.pdf']);

      await tester.tap(find.byTooltip('Remove bad.pdf'));
      await tester.pumpAndSettle();

      expect(textService.paths, [
        '/good.pdf',
        '/bad.pdf',
        '/good.pdf',
        '/never.pdf',
      ]);
      expect(find.text('good.pdf'), findsOneWidget);
      expect(find.text('never.pdf'), findsOneWidget);
      expect(find.text('bad.pdf'), findsNothing);
      expect(find.text('PDF text ready'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Generate questions'),
            )
            .onPressed,
        isNotNull,
      );
      expect(generator.calls, 0);
    });

    testWidgets('existing-set generation sends the current questions', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      await library.createStudySet(
        title: 'Existing set',
        folderId: library.folders.single.id,
      );
      final target = library.studySets.single;
      await library.saveQuestion(
        target.id,
        const Question(
          id: 'existing-question',
          category: 'General',
          prompt: 'Keep this question',
          options: ['A', 'B', 'C', 'D'],
          correctIndex: 0,
          explanation: '',
        ),
      );
      final generator = successfulGenerator();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [PickedPdf(name: 'new.pdf', path: '/new.pdf')],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('New text', false),
        ),
        generator: generator,
        existingSet: library.setById(target.id)!,
      );
      await choosePdf(tester);
      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();

      expect(
        generator.lastExistingQuestions.map((question) => question.prompt),
        ['Keep this question'],
      );
      expect(find.text('2 Questions'), findsOneWidget);
    });

    testWidgets('new-set generation sends no existing questions', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final generator = successfulGenerator();
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [PickedPdf(name: 'new.pdf', path: '/new.pdf')],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('New text', false),
        ),
        generator: generator,
      );
      await choosePdf(tester);
      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();

      expect(generator.lastExistingQuestions, isEmpty);
    });

    testWidgets(
      'duplicate removal is reported and only unique questions are saved',
      (tester) async {
        final library = await makeImportLibrary();
        await library.createStudySet(
          title: 'Existing set',
          folderId: library.folders.single.id,
        );
        final target = library.studySets.single;
        final generator = FakeQuestionGenerator(
          ({
            required AiSettings settings,
            required String text,
            required int count,
          }) async => [importDrafts().first],
        );
        await pumpImport(
          tester,
          library: library,
          store: await configuredSettingsStore(),
          picker: FakePdfPicker(
            () async => const [PickedPdf(name: 'new.pdf', path: '/new.pdf')],
          ),
          textService: FakePdfTextService(
            (_) async => const PreparedPdfText('New text', false),
          ),
          generator: generator,
          existingSet: target,
        );
        await choosePdf(tester);
        await tester.tap(find.text('Generate questions'));
        await tester.pumpAndSettle();

        expect(find.text('1 Questions'), findsOneWidget);
        expect(find.text('9 duplicate questions removed.'), findsOneWidget);
        await tester.tap(find.text('Add questions'));
        await tester.pumpAndSettle();

        final saved = library.setById(target.id)!;
        expect(saved.questions, hasLength(1));
        expect(saved.questions.single.prompt, 'Which framework uses Dart?');
        expect(library.importCalls, 0);
      },
    );

    testWidgets('an all-duplicate response blocks review and persistence', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      await library.createStudySet(
        title: 'Existing set',
        folderId: library.folders.single.id,
      );
      final target = library.studySets.single;
      final generator = FakeQuestionGenerator(
        ({
          required AiSettings settings,
          required String text,
          required int count,
        }) async => const [],
      );
      await pumpImport(
        tester,
        library: library,
        store: await configuredSettingsStore(),
        picker: FakePdfPicker(
          () async => const [PickedPdf(name: 'new.pdf', path: '/new.pdf')],
        ),
        textService: FakePdfTextService(
          (_) async => const PreparedPdfText('New text', false),
        ),
        generator: generator,
        existingSet: target,
      );
      await choosePdf(tester);
      await tester.tap(find.text('Generate questions'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'The AI only returned questions that already exist in this set. '
          'Try again with new PDF content.',
        ),
        findsOneWidget,
      );
      expect(find.byType(SetEditorScreen), findsNothing);
      expect(library.addCalls, 0);
      expect(library.importCalls, 0);
    });
  });
}

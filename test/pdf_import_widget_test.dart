import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/models/ai_settings.dart';
import 'package:mindscroll/models/question_draft.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:mindscroll/services/pdf_picker.dart';
import 'package:mindscroll/services/pdf_text_service.dart';
import 'package:mindscroll/services/question_generator.dart';
import 'package:mindscroll/theme/mindscroll_theme.dart';
import 'package:mindscroll/views/ai_settings_screen.dart';
import 'package:mindscroll/views/dashboard.dart';
import 'package:mindscroll/views/pdf_import_screen.dart';
import 'package:mindscroll/views/set_editor.dart';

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

  final Future<PickedPdf?> Function() onPick;
  int calls = 0;

  @override
  Future<PickedPdf?> pickPdf() {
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

  @override
  Future<List<QuestionDraft>> generate({
    required AiSettings settings,
    required String text,
    required int count,
  }) {
    calls++;
    lastText = text;
    lastCount = count;
    return onGenerate(settings: settings, text: text, count: count);
  }
}

class CountingLibraryController extends LibraryController {
  CountingLibraryController({required super.repository});

  int importCalls = 0;

  @override
  Future<StudySet> importStudySet(StudySet draft) {
    importCalls++;
    return super.importStudySet(draft);
  }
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
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: mindScrollDarkTheme,
      home: PdfImportScreen(
        library: library,
        settingsStore: store,
        picker: picker,
        textService: textService,
        generator: generator,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> choosePdf(WidgetTester tester) async {
  await tester.tap(find.text('Select PDF'));
  await tester.pumpAndSettle();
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
    testWidgets('dashboard opens import route without selecting a third tab', (
      tester,
    ) async {
      final library = await makeImportLibrary();
      final store = await configuredSettingsStore();
      final picker = FakePdfPicker(() async => null);
      final textService = FakePdfTextService(
        (_) async => const PreparedPdfText('Text', false),
      );
      final generator = successfulGenerator();
      await tester.pumpWidget(
        MaterialApp(
          theme: mindScrollDarkTheme,
          home: Dashboard(
            library: library,
            settingsStore: store,
            pdfPicker: picker,
            pdfTextService: textService,
            questionGenerator: generator,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(navigationSemantics('Home', true), findsOneWidget);
      expect(navigationSemantics('Import PDF', false), findsOneWidget);

      await tester.tap(find.text('Import PDF'));
      await tester.pumpAndSettle();

      expect(find.byType(PdfImportScreen), findsOneWidget);
      expect(find.text('Study set title'), findsOneWidget);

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
        () async => const PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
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
          () async =>
              const PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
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
              settingsStore: store,
              pdfPicker: FakePdfPicker(
                () async =>
                    const PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
              ),
              pdfTextService: FakePdfTextService(
                (_) async => const PreparedPdfText('Course text', false),
              ),
              questionGenerator: successfulGenerator(),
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
          () async =>
              const PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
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
          () async =>
              const PickedPdf(name: 'Scanned.pdf', path: '/scanned.pdf'),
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
          () async =>
              const PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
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
          () async =>
              const PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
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
          () async =>
              const PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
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
            () async =>
                const PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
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
      final results = <PickedPdf?>[
        const PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
        null,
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
      expect(generator.lastText, 'Original prepared text');
      expect(library.studySets, isEmpty);
    });

    testWidgets(
      'replacement PDF replaces text without overwriting custom title',
      (tester) async {
        final library = await makeImportLibrary();
        final results = <PickedPdf>[
          const PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
          const PickedPdf(name: 'New.pdf', path: '/new.pdf'),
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
        expect(generator.lastText, 'Text from /new.pdf');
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
        () async => const PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf'),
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

      await tester.tap(find.text('Select PDF'));
      await tester.pump();

      expect(textService.paths, ['/course.pdf']);
      expect(find.textContaining('Extracting PDF'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Select PDF'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).first).enabled,
        isFalse,
      );
      await tester.tap(find.text('Select PDF'));
      expect(picker.calls, 1);

      extraction.complete(const PreparedPdfText('Course text', false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generate questions'));
      await tester.pump();

      expect(generator.calls, 1);
      expect(find.textContaining('Generating questions'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Select PDF'),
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
  });
}

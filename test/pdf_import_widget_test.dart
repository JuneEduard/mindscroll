import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/models/ai_settings.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:mindscroll/theme/mindscroll_theme.dart';
import 'package:mindscroll/views/ai_settings_screen.dart';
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
}

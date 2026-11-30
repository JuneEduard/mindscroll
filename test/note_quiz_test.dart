import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/models/ai_settings.dart';
import 'package:mindscroll/models/question_draft.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:mindscroll/services/question_generator.dart';
import 'package:mindscroll/theme/mindscroll_theme.dart';
import 'package:mindscroll/views/note_quiz_screen.dart';

import 'test_doubles.dart' show FakeInternetConnectionChecker;

class StubNoteGenerator implements QuestionGenerator {
  StubNoteGenerator({this.drafts = const [], this.error});

  final List<QuestionDraft> drafts;
  final String? error;
  int calls = 0;
  String? lastText;
  int? lastCount;
  List<Question> lastExisting = const [];

  @override
  Future<List<QuestionDraft>> generate({
    required AiSettings settings,
    required String text,
    required int count,
    List<Question> existingQuestions = const [],
  }) async {
    calls++;
    lastText = text;
    lastCount = count;
    lastExisting = existingQuestions;
    if (error != null) throw QuestionGenerationException(error!);
    return drafts;
  }
}

const _drafts = [
  QuestionDraft(
    category: 'Signals',
    prompt: 'Generated from a note?',
    type: QuestionType.mcq,
    options: ['One', 'Two', 'Three', 'Four'],
    correctIndex: 0,
    explanation: 'Note explanation.',
  ),
];

class Harness {
  String? result;
}

Future<(Harness, LibraryController, StubNoteGenerator)> pumpNoteQuiz(
  WidgetTester tester, {
  required bool online,
  StubNoteGenerator? generator,
}) async {
  final library = LibraryController(
    repository: InMemoryLibraryRepository(seed: false),
  );
  await library.load();
  await library.createFolder('Signals');
  final store = InMemoryAiSettingsStore();
  await store.save(const AiSettings(apiKey: 'test-key'));
  final gen = generator ?? StubNoteGenerator(drafts: _drafts);
  final harness = Harness();
  await tester.pumpWidget(
    MaterialApp(
      theme: mindScrollDarkTheme,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              harness.result = await Navigator.push<String>(
                context,
                MaterialPageRoute(
                  builder: (_) => NoteQuizScreen(
                    title: 'Signals note',
                    body: 'Fourier transform notes',
                    folderId: library.folders.single.id,
                    library: library,
                    settingsStore: store,
                    generator: gen,
                    internetConnection: FakeInternetConnectionChecker(
                      online: online,
                    ),
                  ),
                ),
              );
            },
            child: const Text('Open note quiz'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open note quiz'));
  await tester.pumpAndSettle();
  return (harness, library, gen);
}

void main() {
  testWidgets('note generation reviews and saves a Notes AI set', (
    tester,
  ) async {
    final (harness, library, generator) = await pumpNoteQuiz(
      tester,
      online: true,
    );

    expect(find.text('Generate from note'), findsOneWidget);
    expect(find.text('Signals note'), findsOneWidget);
    await tester.tap(find.text('Generate questions'));
    await tester.pumpAndSettle();

    expect(generator.calls, 1);
    expect(generator.lastText, contains('Fourier transform notes'));
    expect(generator.lastCount, 10);
    expect(find.text('Review questions'), findsOneWidget);
    await tester.tap(find.text('Save set'));
    await tester.pumpAndSettle();

    expect(harness.result, 'Signals note');
    final saved = library.studySets.single;
    expect(saved.source, StudySetSource.noteAi);
    expect(saved.folderId, library.folders.single.id);
    expect(saved.questions.single.prompt, 'Generated from a note?');
  });

  testWidgets('note generation appends reviewed questions to an existing set', (
    tester,
  ) async {
    final library = LibraryController(
      repository: InMemoryLibraryRepository(seed: false),
    );
    await library.load();
    await library.createFolder('Signals');
    final folderId = library.folders.single.id;
    await library.importStudySet(
      StudySet(
        id: 'target',
        title: 'Signals set',
        folderId: folderId,
        source: StudySetSource.manual,
        questions: const [
          Question(
            id: 'existing',
            category: 'Signals',
            prompt: 'Existing question',
            options: ['A', 'B', 'C', 'D'],
            correctIndex: 0,
            explanation: '',
          ),
        ],
      ),
    );
    final target = library.studySets.single;
    final store = InMemoryAiSettingsStore();
    await store.save(const AiSettings(apiKey: 'test-key'));
    final generator = StubNoteGenerator(drafts: _drafts);
    await tester.pumpWidget(
      MaterialApp(
        theme: mindScrollDarkTheme,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => NoteQuizScreen(
                    title: 'Signals note',
                    body: 'Fourier transform notes',
                    folderId: folderId,
                    targetSet: target,
                    library: library,
                    settingsStore: store,
                    generator: generator,
                    internetConnection: FakeInternetConnectionChecker(),
                  ),
                ),
              ),
              child: const Text('Open append mode'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open append mode'));
    await tester.pumpAndSettle();
    expect(find.text('Add questions from note'), findsOneWidget);
    expect(find.text('Adding to: Signals set'), findsOneWidget);

    await tester.tap(find.text('Generate questions'));
    await tester.pumpAndSettle();
    expect(generator.lastExisting.single.id, 'existing');
    await tester.tap(find.text('Add questions'));
    await tester.pumpAndSettle();

    final updated = library.setById(target.id)!;
    expect(updated.questions, hasLength(2));
    expect(updated.questions.last.prompt, 'Generated from a note?');
    expect(updated.source, StudySetSource.manual);
  });

  testWidgets('offline note generation is blocked before the AI call', (
    tester,
  ) async {
    final (_, _, generator) = await pumpNoteQuiz(tester, online: false);

    await tester.tap(find.text('Generate questions'));
    await tester.pumpAndSettle();

    expect(generator.calls, 0);
    expect(find.text('Please connect to the internet.'), findsOneWidget);
  });

  testWidgets('missing API key does not call the generator', (tester) async {
    final library = LibraryController(
      repository: InMemoryLibraryRepository(seed: false),
    );
    await library.load();
    await library.createFolder('Signals');
    final generator = StubNoteGenerator(drafts: _drafts);
    await tester.pumpWidget(
      MaterialApp(
        theme: mindScrollDarkTheme,
        home: NoteQuizScreen(
          title: 'Signals note',
          body: 'Body',
          folderId: library.folders.single.id,
          library: library,
          settingsStore: InMemoryAiSettingsStore(),
          generator: generator,
          internetConnection: FakeInternetConnectionChecker(),
        ),
      ),
    );
    await tester.tap(find.text('Generate questions'));
    await tester.pumpAndSettle();

    expect(generator.calls, 0);
    expect(
      find.text('Add an API key before generating questions.'),
      findsOneWidget,
    );
  });
}

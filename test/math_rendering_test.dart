import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:mindscroll/theme/mindscroll_theme.dart';
import 'package:mindscroll/views/reel_quiz_feed.dart';
import 'package:mindscroll/views/set_editor.dart';

import 'test_doubles.dart';

const mathQuestion = Question(
  id: 'math-1',
  category: 'Signals',
  prompt: r'Evaluate $\int_{0}^{T_0} f(t)\,dt$.',
  options: [r'$T_0$', r'$T_0/2$', r'$0$', r'$2T_0$'],
  correctIndex: 2,
  explanation: r'The integral over a full period is $0$.',
);

const mathSet = StudySet(
  id: 'math-set',
  title: 'Signals math',
  folderId: 'comp4521',
  source: StudySetSource.manual,
  questions: [mathQuestion],
);

void main() {
  testWidgets('quiz reel renders math prompt, options and explanation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: mindScrollDarkTheme,
        home: ReelQuizFeed(studySet: mathSet),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsAtLeastNWidgets(6));
  });

  testWidgets('session summary renders a math missed prompt', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: mindScrollDarkTheme,
        home: ReelQuizFeed(studySet: mathSet),
      ),
    );
    await tester.pump();
    await tester.fling(find.byType(PageView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();

    expect(find.text('Set complete!'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsWidgets);
  });

  testWidgets('draft review renders a math prompt and correct answer', (
    tester,
  ) async {
    final library = LibraryController(
      repository: InMemoryLibraryRepository(seed: false),
    );
    await library.load();
    const draft = StudySet(
      id: 'draft',
      title: 'Draft',
      folderId: 'f',
      source: StudySetSource.pdfAi,
      questions: [mathQuestion],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: mindScrollDarkTheme,
        home: SetEditorScreen.draft(draftSet: draft, library: library),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsNWidgets(2));
  });

  testWidgets('saved editor renders a math prompt', (tester) async {
    final library = LibraryController(
      repository: InMemoryLibraryRepository(seed: false),
    );
    await library.load();
    await library.createFolder('Folder');
    await library.createStudySet(
      title: 'Set',
      folderId: library.folders.single.id,
    );
    final id = library.studySets.single.id;
    await library.saveQuestion(id, mathQuestion);

    await tester.pumpWidget(
      MaterialApp(
        theme: mindScrollDarkTheme,
        home: SetEditorScreen(
          setId: id,
          library: library,
          settingsStore: InMemoryAiSettingsStore(),
          pdfPicker: const FakePdfPicker(),
          pdfTextService: const FakePdfTextService(),
          questionGenerator: const FakeQuestionGenerator(),
          internetConnection: FakeInternetConnectionChecker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsOneWidget);
  });
}

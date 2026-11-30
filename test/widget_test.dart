import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/controllers/streak_controller.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/data/seed_content.dart';
import 'package:mindscroll/main.dart';
import 'package:mindscroll/models/note.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:mindscroll/services/feedback_sounds.dart';
import 'package:mindscroll/views/reel_quiz_feed.dart';

import 'test_doubles.dart';

MindScroll hermeticApp(LibraryController library, {StreakController? streak}) =>
    MindScroll(
      library: library,
      streak: streak ?? emptyStreakController(),
      settingsStore: InMemoryAiSettingsStore(),
      pdfPicker: const FakePdfPicker(),
      pdfTextService: const FakePdfTextService(),
      questionGenerator: const FakeQuestionGenerator(),
      internetConnection: FakeInternetConnectionChecker(),
      feedbackSounds: const SilentFeedbackSounds(),
    );

/// Hermetic app instance: LibraryController on the in-memory repository,
/// seeded exactly like the production SQLite database.
Future<MindScroll> seededApp({StreakController? streak}) async {
  final library = LibraryController(repository: InMemoryLibraryRepository());
  await library.load();
  return hermeticApp(library, streak: streak);
}

class DelayedNoteRepository extends InMemoryLibraryRepository {
  final Completer<void> _insertGate = Completer<void>();
  int insertNoteCalls = 0;

  void completeInsert() => _insertGate.complete();

  @override
  Future<void> insertNote(Note note) async {
    insertNoteCalls++;
    await _insertGate.future;
    await super.insertNote(note);
  }
}

/// The default 800x600 test surface cuts the first study-set card's menu
/// button behind the bottom navigation bar; use a phone-sized viewport.
void usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0; // logical 360x800
  addTearDown(tester.view.reset);
}

Future<void> openManualQuestionForm(WidgetTester tester) async {
  await tester.tap(find.text('+ Add Question'));
  await tester.pumpAndSettle();
  expect(find.text('Create question'), findsOneWidget);
  expect(find.text('Generate from PDF'), findsOneWidget);
  await tester.tap(find.text('Create question'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Dashboard renders per Figma design', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(await seededApp());

    expect(find.text('MindScroll'), findsOneWidget);
    expect(find.text('🔥 Start your streak'), findsOneWidget);
    expect(find.text('My Study Folders'), findsOneWidget);
    expect(find.text('Recent Study Sets'), findsOneWidget);
    expect(find.text('+ New Folder'), findsOneWidget);
    expect(find.text('+ Create Study Set'), findsOneWidget);
    expect(find.text('▶ Start'), findsWidgets);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Import PDF'), findsOneWidget);
  });

  testWidgets('Settings gear opens AI settings', (tester) async {
    await tester.pumpWidget(await seededApp());

    await tester.tap(find.byTooltip('Open settings'));
    await tester.pumpAndSettle();

    expect(find.text('AI Settings'), findsOneWidget);
    expect(find.text('Save settings'), findsOneWidget);
  });

  // Regression: dismissing a create sheet used to crash with
  // "'_dependents.isEmpty': is not true" (controller disposed too early).
  testWidgets('Cancelling create sheets does not throw', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(await seededApp());

    await tester.tap(find.text('+ New Folder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('New Folder'), findsNothing);

    await tester.tap(find.text('+ Create Study Set'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Create Study Set'), findsNothing);
  });

  testWidgets('Tapping a folder opens its detail screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(await seededApp());

    await tester.tap(find.text('📁 COMP4521 Mobile Dev'));
    await tester.pumpAndSettle();

    // Folder detail header + its sets are visible.
    expect(find.text('Folder'), findsOneWidget);
    expect(find.text('Study sets'), findsOneWidget);
    expect(find.text('Questions'), findsWidgets);
    expect(find.text('Lecture 4 - Cross-Platform'), findsOneWidget);

    // Back returns to the dashboard.
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('My Study Folders'), findsOneWidget);
  });

  testWidgets('Creating a folder adds it to the grid', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(await seededApp());

    await tester.tap(find.text('+ New Folder'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'MATH1013 Calculus');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.text('📁 MATH1013 Calculus'), findsOneWidget);
  });

  // ---- Sprint 2: edit / delete ----

  testWidgets('Renaming a study set updates its tile', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(await seededApp());

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();

    expect(find.text('Rename Study Set'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'L3 - Dart (revamped)');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('L3 - Dart (revamped)'), findsOneWidget);
    expect(find.text('Lecture 3 - Dart Basics'), findsNothing);
  });

  testWidgets('Deleting a study set removes it after confirmation', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(await seededApp());

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    // Confirmation dialog mentions the cascade to questions.
    expect(find.textContaining('permanently deleted'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Lecture 3 - Dart Basics'), findsNothing);
    expect(find.text('Lecture 4 - Cross-Platform'), findsOneWidget);
  });

  testWidgets('Deleting a folder cascades to its sets', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(await seededApp());

    await tester.longPress(find.text('📁 COMP4521 Mobile Dev'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete folder'));
    await tester.pumpAndSettle();

    expect(find.textContaining('3 study sets inside it'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('📁 COMP4521 Mobile Dev'), findsNothing);
    expect(find.text('Lecture 3 - Dart Basics'), findsNothing);
    expect(find.text('Lecture 5 - Local DB'), findsNothing);
    // The other folder and its sets are untouched.
    expect(find.text('📁 ELEC3300 Systems'), findsOneWidget);
    expect(find.text('Lecture 2 - Signal Sampling'), findsOneWidget);
  });

  testWidgets('Adding a question via the editor grows the set', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(await seededApp());

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit questions'));
    await tester.pumpAndSettle();

    // Set editor lists the 3 seeded questions.
    expect(find.text('3 Questions'), findsOneWidget);

    await openManualQuestionForm(tester);

    // Fields in order: category, prompt, options A–D, explanation.
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), 'What is hot reload?');
    await tester.enterText(fields.at(2), 'A full app restart');
    await tester.enterText(
      fields.at(3),
      'Injecting updated code into a running VM',
    );
    await tester.enterText(fields.at(4), 'A build-time optimization');
    await tester.enterText(fields.at(5), 'A widget inspection tool');
    await tester.tap(find.text('B')); // correct answer = option B
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('4 Questions'), findsOneWidget);
    expect(find.text('What is hot reload?'), findsOneWidget);
  });

  testWidgets('Deleting a question in the editor shrinks the set', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(await seededApp());

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit questions'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete question').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('2 Questions'), findsOneWidget);
    expect(
      find.text(
        'Which widget cannot change its configuration once it is built?',
      ),
      findsNothing,
    );
  });

  // ---- Sprint 2: session summary (swipe up on the last question) ----

  /// Answers Q1 + Q3 correctly, then swipes past the last question.
  /// Returns the number of times onCompleted fired.
  Future<int> completeSession(WidgetTester tester) async {
    var completions = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ReelQuizFeed(
          studySet: seedStudySets[0],
          onCompleted: () => completions++,
        ),
      ),
    );
    await tester.pump();

    // Q1 — correct answer (StatelessWidget).
    await tester.tap(find.text('StatelessWidget'));
    await tester.pump();
    expect(find.text('Swipe up for next'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();

    // Q2 — skip without answering.
    await tester.fling(find.byType(PageView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();

    // Q3 — correct answer (Dependencies and assets).
    await tester.tap(find.text('Dependencies and assets'));
    await tester.pump();
    expect(find.text('Swipe up to finish'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();

    // Summary page: 2/3 correct, 2/3 answered, Q2 listed as skipped.
    expect(find.text('Set complete!'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('2/3'), findsOneWidget); // answered tile
    expect(find.text('Q2 · Skipped'), findsOneWidget);
    expect(find.text('Back to dashboard'), findsOneWidget);
    expect(find.text('Restart set'), findsOneWidget);
    expect(completions, 1);
    return completions;
  }

  testWidgets('Swiping past the last question shows the session summary', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await completeSession(tester);
  });

  testWidgets('Review missed jumps back to the skipped question', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await completeSession(tester);

    await tester.tap(find.text('Q2 · Skipped'));
    await tester.pumpAndSettle();

    expect(find.text('Set complete!'), findsNothing);
    expect(
      find.text('Which programming language is Flutter primarily written in?'),
      findsOneWidget,
    );
  });

  testWidgets('Restart set resets the session and completion can re-fire', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await completeSession(tester);

    await tester.tap(find.text('Restart set'));
    await tester.pumpAndSettle();

    expect(find.text('Set complete!'), findsNothing);
    expect(
      find.text(
        'Which widget cannot change its configuration once it is built?',
      ),
      findsOneWidget,
    );
    // First question is unanswered again — no explanation overlay.
    expect(find.text('Correct!'), findsNothing);
  });

  // ---- Sprint 2: True/False questions ----

  testWidgets('Adding and re-editing a True/False question via the editor', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(await seededApp());

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit questions'));
    await tester.pumpAndSettle();
    await openManualQuestionForm(tester);

    await tester.tap(find.text('True or false'));
    await tester.pumpAndSettle();

    // Option fields are hidden: only category, prompt, explanation remain.
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));
    await tester.enterText(fields.at(1), 'Flutter is developed by Google.');
    await tester.tap(find.text('False')); // correct answer = False
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('4 Questions'), findsOneWidget);
    expect(find.textContaining('· T/F'), findsOneWidget);
    expect(find.text('Answer: False'), findsOneWidget);

    // Regression guard: re-editing a T/F question must not index past its
    // 2-option list (no RangeError), and saving keeps the type.
    await tester.tap(find.byTooltip('Edit question').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('4 Questions'), findsOneWidget);
    expect(find.text('Answer: False'), findsOneWidget);
  });

  testWidgets('Reel feed renders True/False questions with two options', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    const tfSet = StudySet(
      id: 'tf-set',
      title: 'T/F Set',
      folderId: 'comp4521',
      source: StudySetSource.manual,
      questions: [
        Question(
          id: 'tf-1',
          category: 'General',
          prompt: 'Flutter is developed by Google.',
          type: QuestionType.trueFalse,
          options: ['True', 'False'],
          correctIndex: 0,
          explanation: 'Google develops Flutter.',
        ),
      ],
    );
    await tester.pumpWidget(
      const MaterialApp(home: ReelQuizFeed(studySet: tfSet)),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('True'), findsOneWidget);
    expect(find.text('False'), findsOneWidget);
    expect(find.text('C'), findsNothing); // no MCQ option letters C/D

    await tester.tap(find.text('True'));
    await tester.pump();
    expect(find.text('Correct!'), findsOneWidget);

    // Swiping up on the last (only) question → perfect-score summary.
    await tester.fling(find.byType(PageView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('Perfect score — nothing to review.'), findsOneWidget);
  });

  // ---- Sprint 3: notes ----

  testWidgets('Notes tab creates, edits and deletes a note', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(await seededApp());

    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);

    // Create.
    await tester.tap(find.text('+ New Note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Week 6 recap');
    const body = 'Local DB: sqflite, migrations, repositories.';
    tester
        .widget<QuillEditor>(find.byType(QuillEditor))
        .controller
        .replaceText(
          0,
          0,
          body,
          const TextSelection.collapsed(offset: body.length),
        );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('All changes saved'), findsOneWidget);
    await tester.tap(find.byTooltip('Go back'));
    await tester.pumpAndSettle();

    expect(find.text('Week 6 recap'), findsOneWidget);
    expect(find.text(body), findsOneWidget);
    expect(find.text('Edited today'), findsOneWidget);

    // Edit via the card's overflow menu.
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
    editor.controller.replaceText(
      0,
      editor.controller.document.length - 1,
      'Updated body text.',
      const TextSelection.collapsed(offset: 18),
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('All changes saved'), findsOneWidget);
    await tester.tap(find.byTooltip('Go back'));
    await tester.pumpAndSettle();
    expect(find.text('Updated body text.'), findsOneWidget);
    expect(find.text('1 Notes'), findsOneWidget);

    // Delete with confirmation.
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);

    // Switching back to Home still works.
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('My Study Folders'), findsOneWidget);
  });

  testWidgets('Legacy note saves as Delta JSON without changing its body', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    final repository = InMemoryLibraryRepository();
    const body = 'Legacy plain text\nwith a second line.';
    final timestamp = DateTime(2026, 1, 2, 13, 2);
    await repository.insertNote(
      Note(
        id: 'legacy-note',
        title: 'Legacy note',
        body: body,
        createdAt: timestamp,
        updatedAt: timestamp,
      ),
    );
    final library = LibraryController(repository: repository);
    await library.load();
    expect(library.notes.single.contentJson, isNull);

    await tester.pumpWidget(hermeticApp(library));
    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Legacy note'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = library.notes.single;
    expect(saved.id, 'legacy-note');
    expect(saved.body, body);
    final delta = jsonDecode(saved.contentJson!) as List;
    expect(Document.fromJson(delta).toPlainText(), '$body\n');
  });

  testWidgets('Note editor renders two-digit-hour metadata without overflow', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    final repository = InMemoryLibraryRepository();
    final now = DateTime.now();
    final timestamp = DateTime(now.year, now.month, now.day, 10, 42);
    await repository.insertNote(
      Note(
        id: 'metadata-note',
        title: 'Metadata note',
        body: 'Metadata test',
        createdAt: timestamp,
        updatedAt: timestamp,
      ),
    );
    final library = LibraryController(repository: repository);
    await library.load();

    await tester.pumpWidget(hermeticApp(library));
    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Metadata note'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Note editor assigns folders, formats text and re-saves one note',
    (WidgetTester tester) async {
      usePhoneViewport(tester);
      final library = LibraryController(
        repository: InMemoryLibraryRepository(),
      );
      await library.load();
      await tester.pumpWidget(hermeticApp(library));
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ New Note'));
      await tester.pumpAndSettle();

      expect(find.text('New study note'), findsOneWidget);
      expect(find.text('No folder'), findsOneWidget);
      expect(find.text('0 words'), findsOneWidget);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('COMP4521 Mobile Dev').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Architecture');

      final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
      editor.controller.replaceText(
        0,
        0,
        'Bold move',
        const TextSelection.collapsed(offset: 9),
      );
      editor.controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 4),
        ChangeSource.local,
      );
      await tester.pump();
      expect(find.text('2 words'), findsOneWidget);

      await tester.tap(find.byTooltip('Bold'));
      await tester.pump();
      expect(
        editor.controller.document.toDelta().toJson().first['attributes'],
        {'bold': true},
      );

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('All changes saved'), findsOneWidget);
      expect(library.notes.single.folderId, 'comp4521');
      expect(library.notes.single.body, 'Bold move');
      expect(library.notes.single.contentJson, contains('"bold":true'));

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(library.notes, hasLength(1));

      await tester.tap(find.byTooltip('Undo'));
      await tester.pump();
      expect(
        editor.controller.document.toDelta().toJson().first['attributes'],
        isNull,
      );
    },
  );

  testWidgets('Note editor toolbar toggles every format and redoes changes', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(await seededApp());
    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ New Note'));
    await tester.pumpAndSettle();

    final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
    editor.controller.replaceText(
      0,
      0,
      'Format me',
      const TextSelection.collapsed(offset: 9),
    );
    editor.controller.updateSelection(
      const TextSelection(baseOffset: 0, extentOffset: 6),
      ChangeSource.local,
    );

    await tester.tap(find.byTooltip('Italic'));
    await tester.pump();
    expect(
      editor.controller.getSelectionStyle().attributes['italic']?.value,
      isTrue,
    );

    await tester.tap(find.byTooltip('Heading'));
    await tester.pump();
    expect(
      editor.controller.getSelectionStyle().attributes['header']?.value,
      2,
    );

    await tester.tap(find.byTooltip('Bullet list'));
    await tester.pump();
    expect(
      editor.controller.getSelectionStyle().attributes['list']?.value,
      'bullet',
    );

    await tester.tap(find.byTooltip('Code block'));
    await tester.pump();
    expect(
      editor.controller.getSelectionStyle().attributes.containsKey(
        'code-block',
      ),
      isTrue,
    );
    await tester.tap(find.byTooltip('Undo'));
    await tester.pump();
    expect(
      editor.controller.getSelectionStyle().attributes.containsKey(
        'code-block',
      ),
      isFalse,
    );
    await tester.tap(find.byTooltip('Redo'));
    await tester.pump();
    expect(
      editor.controller.getSelectionStyle().attributes.containsKey(
        'code-block',
      ),
      isTrue,
    );

    await tester.tap(find.byTooltip('Code block'));
    await tester.pump();
    expect(
      editor.controller.getSelectionStyle().attributes.containsKey(
        'code-block',
      ),
      isFalse,
    );
  });

  testWidgets('Note editor preserves Quill focus across text updates', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(await seededApp());
    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ New Note'));
    await tester.pumpAndSettle();

    final initialEditor = tester.widget<QuillEditor>(find.byType(QuillEditor));
    initialEditor.focusNode.requestFocus();
    await tester.pump();
    expect(initialEditor.focusNode.hasFocus, isTrue);

    initialEditor.controller.replaceText(
      0,
      0,
      'a',
      const TextSelection.collapsed(offset: 1),
    );
    await tester.pump();
    final updatedEditor = tester.widget<QuillEditor>(find.byType(QuillEditor));
    expect(updatedEditor.focusNode, same(initialEditor.focusNode));
    expect(updatedEditor.focusNode.hasFocus, isTrue);

    updatedEditor.controller.replaceText(
      1,
      0,
      'b',
      const TextSelection.collapsed(offset: 2),
    );
    await tester.pump();
    expect(updatedEditor.controller.document.toPlainText(), 'ab\n');
    expect(updatedEditor.focusNode.hasFocus, isTrue);
  });

  testWidgets('Note editor keeps the toolbar above the IME inset', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    await tester.pumpWidget(await seededApp());
    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ New Note'));
    await tester.pumpAndSettle();

    const keyboardHeight = 300.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    await tester.pumpAndSettle();

    expect(
      tester.getBottomRight(find.byTooltip('Bold')).dy,
      lessThanOrEqualTo(800 - keyboardHeight),
    );
  });

  testWidgets('Saved notes can be deleted from the editor', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    final library = LibraryController(repository: InMemoryLibraryRepository());
    await library.load();
    await tester.pumpWidget(hermeticApp(library));
    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ New Note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Disposable');

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete note'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(library.notes, isEmpty);
    expect(find.text('No notes yet'), findsOneWidget);
  });

  testWidgets('Concurrent saves insert once and preserve newer edits', (
    WidgetTester tester,
  ) async {
    usePhoneViewport(tester);
    final repository = DelayedNoteRepository();
    final library = LibraryController(repository: repository);
    await library.load();
    await tester.pumpWidget(hermeticApp(library));
    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ New Note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Architecture');

    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();
    final saveDisabledWhilePending =
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed ==
        null;

    await tester.enterText(find.byType(TextField), 'Architecture revised');
    await tester.pump();
    expect(find.text('Editing'), findsOneWidget);
    repository.completeInsert();
    await tester.pumpAndSettle();

    expect(repository.insertNoteCalls, 1);
    expect(saveDisabledWhilePending, isTrue);
    expect(library.notes, hasLength(1));
    expect(library.notes.single.title, 'Architecture');
    expect(find.text('All changes saved'), findsNothing);
    expect(find.text('Editing'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets(
    'Selection changes preserve saved status and refresh the toolbar',
    (WidgetTester tester) async {
      usePhoneViewport(tester);
      await tester.pumpWidget(await seededApp());
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ New Note'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Architecture');

      final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
      editor.controller.replaceText(
        0,
        0,
        'Bold move',
        const TextSelection.collapsed(offset: 9),
      );
      editor.controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 4),
        ChangeSource.local,
      );
      await tester.tap(find.byTooltip('Bold'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('All changes saved'), findsOneWidget);

      Material boldButtonMaterial() => tester.widget<Material>(
        find
            .ancestor(
              of: find.descendant(
                of: find.byTooltip('Bold'),
                matching: find.byType(InkWell),
              ),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(
        boldButtonMaterial().color,
        Theme.of(tester.element(find.text('Save')))
            .colorScheme
            .primaryContainer,
      );

      editor.controller.updateSelection(
        const TextSelection.collapsed(offset: 6),
        ChangeSource.local,
      );
      await tester.pump();

      expect(find.text('All changes saved'), findsOneWidget);
      expect(boldButtonMaterial().color, Colors.transparent);
    },
  );

  test('markReviewed updates and persists the review label', () async {
    final library = LibraryController(repository: InMemoryLibraryRepository());
    await library.load();

    expect(
      library.setById('l3-dart-basics')!.lastReviewed,
      'Last reviewed yesterday',
    );
    await library.markReviewed('l3-dart-basics');
    expect(
      library.setById('l3-dart-basics')!.lastReviewed,
      'Last reviewed just now',
    );

    // Write-through to the repository, not just the in-memory list.
    final reloaded = await library.repository.loadStudySets();
    expect(
      reloaded.singleWhere((s) => s.id == 'l3-dart-basics').lastReviewed,
      'Last reviewed just now',
    );
  });

  // Regression: AnimatedPositioned used to be wrapped in IgnorePointer,
  // violating Positioned-must-be-direct-Stack-child. That threw a
  // ParentDataWidget exception on every layout pass (grey screen in
  // profile/release builds, severe jank while swiping).
  testWidgets('Reel feed lays out without exceptions and answers correctly', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ReelQuizFeed(studySet: seedStudySets[0])),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(
      find.text(
        'Which widget cannot change its configuration once it is built?',
      ),
      findsOneWidget,
    );

    // Tap the correct option (StatelessWidget) — locks, reveals explanation.
    await tester.tap(find.text('StatelessWidget'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Correct!'), findsOneWidget);

    // Swipe to next card → the next card starts unanswered.
    await tester.fling(find.byType(PageView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Correct!'), findsNothing);
    expect(
      find.text('Which programming language is Flutter primarily written in?'),
      findsOneWidget,
    );
  });

  testWidgets('next card never reuses the previous explanation while swiping', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ReelQuizFeed(studySet: seedStudySets[0])),
    );
    await tester.pump();

    await tester.tap(find.text('StatelessWidget'));
    await tester.pump();
    expect(find.text('Correct!'), findsOneWidget);

    // Start the page transition without settling it. The incoming card must
    // not inherit the outgoing card's answered state.
    await tester.drag(find.byType(PageView), const Offset(0, -220));
    await tester.pump(const Duration(milliseconds: 16));

    final nextCard = find.byKey(const ValueKey('quiz-card-1'));
    expect(nextCard, findsOneWidget);
    final explanation = tester.widget<AnimatedPositioned>(
      find.descendant(of: nextCard, matching: find.byType(AnimatedPositioned)),
    );
    expect(explanation.bottom, -280);
    expect(
      find.descendant(of: nextCard, matching: find.text('Correct!')),
      findsNothing,
    );

    await tester.pumpAndSettle();
  });

  testWidgets('answer sounds fire once per accepted selection', (
    WidgetTester tester,
  ) async {
    final sounds = FakeFeedbackSounds();
    await tester.pumpWidget(
      MaterialApp(
        home: ReelQuizFeed(studySet: seedStudySets[0], feedbackSounds: sounds),
      ),
    );
    await tester.pump();

    expect(sounds.prepareCalls, 1);

    // Correct answer on Q1.
    await tester.tap(find.text('StatelessWidget'));
    await tester.pump();
    expect(sounds.correctCalls, 1);
    expect(sounds.wrongCalls, 0);

    // Re-tapping a locked option must not replay the sound.
    await tester.tap(find.text('StatefulWidget'));
    await tester.pump();
    expect(sounds.correctCalls, 1);

    // Wrong answer on Q2.
    await tester.fling(find.byType(PageView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kotlin'));
    await tester.pump();
    expect(sounds.wrongCalls, 1);
    expect(sounds.correctCalls, 1);
  });

  testWidgets('reel reports each accepted answer once for mastery', (
    WidgetTester tester,
  ) async {
    final answers = <(String, bool)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ReelQuizFeed(
          studySet: seedStudySets[0],
          onAnswered: (question, correct) =>
              answers.add((question.id, correct)),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('StatelessWidget'));
    await tester.pump();
    expect(answers, [('dart-1', true)]);

    await tester.tap(find.text('StatefulWidget'));
    await tester.pump();
    expect(answers, [('dart-1', true)]);

    await tester.fling(find.byType(PageView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kotlin'));
    await tester.pump();
    expect(answers, [('dart-1', true), ('dart-2', false)]);
  });

  testWidgets('swiping back preserves the answer and locks the card', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ReelQuizFeed(studySet: seedStudySets[0])),
    );
    await tester.pump();

    await tester.tap(find.text('StatelessWidget'));
    await tester.pump();
    expect(find.text('Correct!'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();
    expect(
      find.text('Which programming language is Flutter primarily written in?'),
      findsOneWidget,
    );

    await tester.fling(find.byType(PageView), const Offset(0, 400), 800);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Which widget cannot change its configuration once it is built?',
      ),
      findsOneWidget,
    );
    expect(find.text('Correct!'), findsOneWidget);
    expect(find.text('Swipe up for next'), findsOneWidget);

    // The original answer is locked; tapping another option does nothing.
    await tester.tap(find.text('StatefulWidget'));
    await tester.pump();
    expect(find.text('Correct!'), findsOneWidget);
    expect(find.text('Not quite'), findsNothing);
  });
}

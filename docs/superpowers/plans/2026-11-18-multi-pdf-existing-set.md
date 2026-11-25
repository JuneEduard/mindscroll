# Multi-PDF Import and Existing-Set Question Generation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let users choose manual creation or one-request generation from 1–10 PDFs, with a distinct reviewed append flow that never creates a duplicate study set.

**Architecture:** Extend the existing Flutter MVVM and repository boundaries without new dependencies. A multi-file picker and shared text combiner feed one `PdfImportScreen` with explicit new-set/existing-set modes; reviewed existing-set drafts use a transactional batch append, while the Import PDF tab retains `importStudySet`.

**Tech Stack:** Flutter/Dart 3.13.7, Material 3, `ChangeNotifier`, SQLite schema v4, file_picker 11.x, read_pdf_text 0.3.x, flutter_test, sqflite_common_ffi.

## Global Constraints

- Accept 1–10 PDFs per picker operation; reject over-limit selections without truncation or replacing the previous valid selection.
- Cancellation returns an empty list and preserves selection, prepared text, title, and any pending save retry.
- Deduplicate identical paths, but keep equal filenames at different paths.
- Extract sequentially in selection order. Any failed, scanned, unreadable, or empty file identifies that file and blocks generation; never omit it or generate a partial draft.
- Combine filename-labelled sections in selection order, normalize whitespace, and apply one shared **60,000-character** limit. Preserve per-file and combined truncation feedback.
- Make one AI request for **5–20 questions total**, retaining strict mixed MCQ/True–False parsing and genuinely random MCQ option shuffling.
- Existing-set mode never calls `importStudySet` and never changes the target ID, title, folder, source, review metadata, or existing questions.
- Generated review contains only new questions. Use **Save set** for new-set mode and **Add questions** for existing-set mode; draft review's **+ Add Question** remains manual-only.
- Batch append is atomic. Empty input is a no-op; missing targets and failed inserts persist nothing.
- Save failure retains the reviewed draft and exposes **Retry save** without another extraction or AI request. A new non-empty PDF selection clears that pending retry.
- Reuse the existing Midnight Violet/Figma presentation; no new visual system, globals, duplicate services, dependencies, or schema migration.
- Follow TDD: observe each focused test fail for the intended reason before implementing its behavior.
- Avoid live AI calls solely for verification. Use fakes/host tests, and record live behavior as unverified unless the user separately exercises it.
- Run commands from `C:/Projects/IntelliJ/MindScroll` using `/c/Projects/flutter_sdk/flutter/bin`.
- Work in the current workspace; do not create another worktree. Do not commit or push unless the user explicitly requests it. Leave the six pre-existing generated plugin-registrant modifications outside scoped changes.

---

## File Map

- `lib/services/pdf_picker.dart`: multi-select picker contract and platform implementation.
- `lib/services/pdf_text_service.dart`: filename-labelled combined-text preparation and shared truncation reporting.
- `lib/data/library_repository.dart`: batch-append contract and hermetic in-memory behavior.
- `lib/data/sqlite_library_repository.dart`: transactional ordered SQLite append with rollback.
- `lib/controllers/library_controller.dart`: post-success in-memory append and listener notification.
- `lib/views/pdf_import_screen.dart`: explicit import modes, multi-file extraction, review, pending draft, and retry.
- `lib/views/set_editor.dart`: saved-set add-choice sheet, manual-only draft review, and configurable save label.
- `lib/views/dashboard.dart`, `lib/views/folder_detail.dart`: dependency and existing-set navigation wiring.
- `test/test_doubles.dart`: updated multi-picker fake.
- `test/pdf_text_service_test.dart`: combined-content and total-limit tests.
- `test/pdf_import_controller_test.dart`: controller notification, ordering, metadata, empty input, and failure tests.
- `test/persistence_test.dart`: SQLite ordering, restart, missing-target, and rollback tests.
- `test/pdf_import_widget_test.dart`: picker limits, sequential extraction, failures, modes, review, retry, and integration tests.
- `test/widget_test.dart`: updated manual editor flows and add-choice coverage.
- `docs/progress-log.md`, `docs/AI-HANDOFF.md`: implementation/report evidence and current handoff state.

### Task 1: Multi-PDF Picker and Combined Text Preparation

**Files:**
- Modify: `lib/services/pdf_picker.dart:9-29`
- Modify: `lib/services/pdf_text_service.dart:1-32`
- Modify: `test/test_doubles.dart:7-12`
- Test: `test/pdf_text_service_test.dart`

**Interfaces:**
- Produces: `Future<List<PickedPdf>> PdfPicker.pickPdfs()`; cancellation is `const <PickedPdf>[]`.
- Produces: `PreparedPdfDocument({required PickedPdf file, required PreparedPdfText prepared})`.
- Produces: `PreparedPdfText prepareCombinedPdfText(List<PreparedPdfDocument> documents)`.
- Consumes: existing `PickedPdf`, `PreparedPdfText`, and `preparePdfText(String raw)`.

- [ ] **Step 1: Write failing combined-text tests**

Append to `test/pdf_text_service_test.dart` and add `import 'package:mindscroll/services/pdf_picker.dart';`:

```dart
test('combined PDFs retain filename boundaries, order, and normalization', () {
  const first = PickedPdf(name: 'one.pdf', path: '/one.pdf');
  const second = PickedPdf(name: 'two.pdf', path: '/two.pdf');
  final result = prepareCombinedPdfText([
    const PreparedPdfDocument(
      file: first,
      prepared: PreparedPdfText('  Alpha\ntext ', false),
    ),
    const PreparedPdfDocument(
      file: second,
      prepared: PreparedPdfText('Beta\ttext', false),
    ),
  ]);

  expect(result.text, 'File: one.pdf Alpha text File: two.pdf Beta text');
  expect(result.truncated, isFalse);
});

test('combined PDFs share the 60,000-character limit and truncation flag', () {
  const file = PickedPdf(name: 'long.pdf', path: '/long.pdf');
  final result = prepareCombinedPdfText([
    PreparedPdfDocument(
      file: file,
      prepared: PreparedPdfText('a' * 60000, false),
    ),
  ]);

  expect(result.text.length, lessThanOrEqualTo(60000));
  expect(result.truncated, isTrue);
});

test('per-file truncation remains visible after a short combination', () {
  const file = PickedPdf(name: 'part.pdf', path: '/part.pdf');
  final result = prepareCombinedPdfText([
    const PreparedPdfDocument(
      file: file,
      prepared: PreparedPdfText('Short remaining text', true),
    ),
  ]);

  expect(result.text, 'File: part.pdf Short remaining text');
  expect(result.truncated, isTrue);
});
```

- [ ] **Step 2: Run the tests and confirm the missing-API failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_text_service_test.dart`

Expected: FAIL during compilation because `PreparedPdfDocument` and `prepareCombinedPdfText` do not exist.

- [ ] **Step 3: Implement the multi-picker and combined preparation**

Replace `lib/services/pdf_picker.dart` with:

```dart
import 'package:file_picker/file_picker.dart';

class PickedPdf {
  final String name;
  final String path;
  const PickedPdf({required this.name, required this.path});
}

abstract class PdfPicker {
  Future<List<PickedPdf>> pickPdfs();
}

class FilePdfPicker implements PdfPicker {
  @override
  Future<List<PickedPdf>> pickPdfs() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      allowMultiple: true,
    );
    final files = result?.files ?? <PlatformFile>[];
    return [
      for (final file in files)
        PickedPdf(
          name: file.name,
          path: file.path ??
              (throw FormatException(
                '${file.name} has no readable local path',
              )),
        ),
    ];
  }
}
```

In `lib/services/pdf_text_service.dart`, import `pdf_picker.dart`, then add:

```dart
class PreparedPdfDocument {
  final PickedPdf file;
  final PreparedPdfText prepared;

  const PreparedPdfDocument({required this.file, required this.prepared});
}

PreparedPdfText prepareCombinedPdfText(List<PreparedPdfDocument> documents) {
  final combined = preparePdfText(
    [
      for (final document in documents)
        'File: ${document.file.name}\n${document.prepared.text}',
    ].join('\n\n'),
  );
  return PreparedPdfText(
    combined.text,
    combined.truncated || documents.any((document) => document.prepared.truncated),
  );
}
```

Replace the fake in `test/test_doubles.dart`:

```dart
class FakePdfPicker implements PdfPicker {
  const FakePdfPicker();

  @override
  Future<List<PickedPdf>> pickPdfs() async => const [];
}
```

In `test/pdf_import_widget_test.dart`, replace its fake with the following; update existing picker callbacks to return lists, with cancellation represented by `const <PickedPdf>[]`:

```dart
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
```

For example, the existing single-file callback becomes:

```dart
final picker = FakePdfPicker(
  () async => const [PickedPdf(name: 'COMP4521.pdf', path: '/course.pdf')],
);
```

- [ ] **Step 4: Run the focused tests**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_text_service_test.dart`

Expected: PASS, including normalization, filename boundaries, the shared limit, and per-file truncation propagation.

### Task 2: Transactional Batch Append

**Files:**
- Modify: `lib/data/library_repository.dart:27-29,94-98`
- Modify: `lib/data/sqlite_library_repository.dart:272-283`
- Modify: `lib/controllers/library_controller.dart:141-172`
- Test: `test/pdf_import_controller_test.dart`
- Test: `test/persistence_test.dart`

**Interfaces:**
- Produces: `Future<void> LibraryRepository.insertQuestions(String studySetId, List<Question> questions)`.
- Produces: `Future<void> LibraryController.addQuestions(String studySetId, List<Question> questions)`.
- Later tasks consume `addQuestions` only after review; neither API creates a study set.

- [ ] **Step 1: Write failing controller tests**

Add this repository double above `main()` in `test/pdf_import_controller_test.dart`:

```dart
class ControlledBatchRepository extends InMemoryLibraryRepository {
  ControlledBatchRepository() : super(seed: false);

  bool failBatch = false;
  int batchCalls = 0;

  @override
  Future<void> insertQuestions(
    String studySetId,
    List<Question> questions,
  ) async {
    batchCalls++;
    if (failBatch) throw StateError('database unavailable');
    await super.insertQuestions(studySetId, questions);
  }
}
```

Add these tests inside `main()`:

```dart
test('addQuestions appends in order and notifies only after success', () async {
  final repository = ControlledBatchRepository();
  final library = LibraryController(repository: repository);
  await library.load();
  await library.createFolder('Folder');
  await library.createStudySet(title: 'Existing', folderId: library.folders.single.id);
  final setId = library.studySets.single.id;
  await library.saveQuestion(
    setId,
    const Question(
      id: 'old',
      category: 'General',
      prompt: 'Old question',
      options: ['A', 'B', 'C', 'D'],
      correctIndex: 0,
      explanation: '',
    ),
  );
  final before = library.setById(setId)!;
  var notifications = 0;
  library.addListener(() => notifications++);
  const additions = [
    Question(
      id: 'new-1',
      category: 'General',
      prompt: 'New one',
      options: ['A', 'B', 'C', 'D'],
      correctIndex: 1,
      explanation: '',
    ),
    Question(
      id: 'new-2',
      category: 'General',
      prompt: 'New two',
      type: QuestionType.trueFalse,
      options: ['True', 'False'],
      correctIndex: 0,
      explanation: '',
    ),
  ];

  final pending = library.addQuestions(setId, additions);
  expect(notifications, 0);
  await pending;

  final after = library.setById(setId)!;
  expect(notifications, 1);
  expect(repository.batchCalls, 1);
  expect(after.questions.map((question) => question.id), ['old', 'new-1', 'new-2']);
  expect(after.id, before.id);
  expect(after.title, before.title);
  expect(after.folderId, before.folderId);
  expect(after.source, before.source);
  expect(after.lastReviewed, before.lastReviewed);
});

test('addQuestions failure leaves state unchanged and does not notify', () async {
  final repository = ControlledBatchRepository()..failBatch = true;
  final library = LibraryController(repository: repository);
  await library.load();
  await repository.insertFolder(const StudyFolder(id: 'f', name: 'Folder'));
  await repository.insertStudySet(
    const StudySet(
      id: 'target',
      title: 'Existing',
      folderId: 'f',
      source: StudySetSource.manual,
      questions: [],
    ),
  );
  await library.load();
  var notifications = 0;
  library.addListener(() => notifications++);

  expect(
    () => library.addQuestions('target', const [
      Question(
        id: 'new',
        category: 'General',
        prompt: 'New',
        options: ['A', 'B', 'C', 'D'],
        correctIndex: 0,
        explanation: '',
      ),
    ]),
    throwsA(isA<StateError>()),
  );
  await Future<void>.delayed(Duration.zero);
  expect(library.setById('target')!.questions, isEmpty);
  expect(repository.studySets.single.questions, isEmpty);
  expect(notifications, 0);
});

test('empty addQuestions is a no-op and a missing target throws', () async {
  final repository = ControlledBatchRepository();
  final library = LibraryController(repository: repository);
  await library.load();
  var notifications = 0;
  library.addListener(() => notifications++);

  await library.addQuestions('missing', const []);
  expect(repository.batchCalls, 0);
  expect(notifications, 0);
  expect(
    () => library.addQuestions('missing', const [
      Question(
        id: 'new',
        category: 'General',
        prompt: 'New',
        options: ['A', 'B', 'C', 'D'],
        correctIndex: 0,
        explanation: '',
      ),
    ]),
    throwsA(isA<StateError>()),
  );
});
```

- [ ] **Step 2: Run controller tests and confirm the missing-method failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_controller_test.dart`

Expected: FAIL because `LibraryController.addQuestions` and `LibraryRepository.insertQuestions` do not exist.

- [ ] **Step 3: Write failing SQLite ordering and rollback tests**

Append to `test/persistence_test.dart`:

```dart
test('batch questions append in order and survive restart', () async {
  final repo = SqliteLibraryRepository(databaseName: dbPath);
  await repo.insertFolder(const StudyFolder(id: 'batch', name: 'Batch'));
  await repo.insertStudySet(
    const StudySet(
      id: 'batch-set',
      title: 'Original title',
      folderId: 'batch',
      source: StudySetSource.manual,
      questions: [
        Question(
          id: 'existing',
          category: 'General',
          prompt: 'Existing',
          options: ['A', 'B', 'C', 'D'],
          correctIndex: 0,
          explanation: '',
        ),
      ],
    ),
  );
  await repo.insertQuestions('batch-set', const [
    Question(
      id: 'new-1',
      category: 'General',
      prompt: 'First new',
      options: ['A', 'B', 'C', 'D'],
      correctIndex: 1,
      explanation: '',
    ),
    Question(
      id: 'new-2',
      category: 'General',
      prompt: 'Second new',
      options: ['A', 'B', 'C', 'D'],
      correctIndex: 2,
      explanation: '',
    ),
  ]);
  await repo.close();

  final reopened = SqliteLibraryRepository(databaseName: dbPath);
  final saved = (await reopened.loadStudySets())
      .singleWhere((set) => set.id == 'batch-set');
  expect(saved.questions.map((question) => question.id),
      ['existing', 'new-1', 'new-2']);
  expect(saved.title, 'Original title');
  expect(saved.source, StudySetSource.manual);
  await reopened.close();
});

test('duplicate ID rolls back the whole batch and missing target writes nothing', () async {
  final repo = SqliteLibraryRepository(databaseName: dbPath);
  await repo.insertFolder(const StudyFolder(id: 'rollback', name: 'Rollback'));
  await repo.insertStudySet(
    const StudySet(
      id: 'rollback-set',
      title: 'Keep unchanged',
      folderId: 'rollback',
      source: StudySetSource.manual,
      questions: [
        Question(
          id: 'existing',
          category: 'General',
          prompt: 'Existing',
          options: ['A', 'B', 'C', 'D'],
          correctIndex: 0,
          explanation: '',
        ),
      ],
    ),
  );

  expect(
    () => repo.insertQuestions('rollback-set', const [
      Question(
        id: 'would-be-new',
        category: 'General',
        prompt: 'Must roll back',
        options: ['A', 'B', 'C', 'D'],
        correctIndex: 0,
        explanation: '',
      ),
      Question(
        id: 'existing',
        category: 'General',
        prompt: 'Duplicate',
        options: ['A', 'B', 'C', 'D'],
        correctIndex: 0,
        explanation: '',
      ),
    ]),
    throwsA(isA<DatabaseException>()),
  );
  expect(
    () => repo.insertQuestions('deleted-set', const [
      Question(
        id: 'orphan',
        category: 'General',
        prompt: 'Must not persist',
        options: ['A', 'B', 'C', 'D'],
        correctIndex: 0,
        explanation: '',
      ),
    ]),
    throwsA(isA<StateError>()),
  );

  final saved = (await repo.loadStudySets())
      .singleWhere((set) => set.id == 'rollback-set');
  expect(saved.questions.map((question) => question.id), ['existing']);
  expect((await repo.loadStudySets()).any((set) => set.id == 'deleted-set'), isFalse);
  await repo.close();
});
```

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/persistence_test.dart test/pdf_import_controller_test.dart`

Expected: FAIL during compilation because `insertQuestions` and `addQuestions` do not exist.

- [ ] **Step 4: Implement repository and controller batch append**

Add to the abstract `LibraryRepository` immediately after `insertQuestion`:

```dart
/// Appends questions in list order. Empty input is a no-op; failure persists none.
Future<void> insertQuestions(String studySetId, List<Question> questions);
```

Add to `InMemoryLibraryRepository` immediately after its `insertQuestion`:

```dart
@override
Future<void> insertQuestions(
  String studySetId,
  List<Question> questions,
) async {
  if (questions.isEmpty) return;
  final index = studySets.indexWhere((set) => set.id == studySetId);
  if (index < 0) throw StateError('Study set not found');
  final usedIds = studySets[index].questions.map((question) => question.id).toSet();
  for (final question in questions) {
    if (!usedIds.add(question.id)) {
      throw StateError('Question IDs must be unique');
    }
  }
  studySets[index] = studySets[index].copyWith(
    questions: [...studySets[index].questions, ...questions],
  );
}
```

Add to `SqliteLibraryRepository` immediately after `insertQuestion`:

```dart
@override
Future<void> insertQuestions(
  String studySetId,
  List<Question> questions,
) async {
  if (questions.isEmpty) return;
  final db = await _database();
  await db.transaction((txn) async {
    final target = await txn.query(
      'study_sets',
      columns: const ['id'],
      where: 'id = ?',
      whereArgs: [studySetId],
    );
    if (target.isEmpty) throw StateError('Study set not found');
    final result = await txn.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS next '
      'FROM questions WHERE set_id = ?',
      [studySetId],
    );
    final firstPosition = result.first['next'] as int;
    for (var index = 0; index < questions.length; index++) {
      await txn.insert(
        'questions',
        _questionRow(studySetId, questions[index], firstPosition + index),
      );
    }
  });
}
```

Add to `LibraryController` before `deleteQuestion`:

```dart
Future<void> addQuestions(
  String studySetId,
  List<Question> questions,
) async {
  if (questions.isEmpty) return;
  final set = setById(studySetId);
  if (set == null) throw StateError('Study set not found');
  await repository.insertQuestions(studySetId, questions);
  _replaceSet(
    set.copyWith(questions: [...set.questions, ...questions]),
  );
}
```

- [ ] **Step 5: Run batch-append tests**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/persistence_test.dart test/pdf_import_controller_test.dart`

Expected: PASS; the rollback test leaves only `existing`, and controller failure emits no notification.

### Task 3: Mode-Aware Multi-File Import and Save Retry

**Files:**
- Modify: `lib/views/pdf_import_screen.dart`
- Modify: `lib/views/set_editor.dart:16-31,195-205` for the review label only
- Test: `test/pdf_import_widget_test.dart`

**Interfaces:**
- Consumes: `PdfPicker.pickPdfs()`, `prepareCombinedPdfText`, and `LibraryController.addQuestions` from Tasks 1–2.
- Produces: `PdfImportMode { newSet, existingSet }`.
- Produces: default `PdfImportScreen` for new sets and `PdfImportScreen.existingSet` with required `String setId` and `String setTitle` for appending.
- Produces: `SetEditorScreen.draft(..., saveLabel: 'Save set' | 'Add questions')`.
- Route result is created title `String` in new-set mode and added count `int` in existing-set mode.

- [ ] **Step 1: Write failing multi-file selection and extraction tests**

Update `pumpImport` to accept an optional target and use the named constructor:

```dart
Future<void> pumpImport(
  WidgetTester tester, {
  required LibraryController library,
  required AiSettingsStore store,
  required PdfPicker picker,
  required PdfTextService textService,
  required QuestionGenerator generator,
  StudySet? existingSet,
}) async {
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
            )
          : PdfImportScreen.existingSet(
              library: library,
              settingsStore: store,
              picker: picker,
              textService: textService,
              generator: generator,
              setId: existingSet.id,
              setTitle: existingSet.title,
            ),
    ),
  );
  await tester.pumpAndSettle();
}
```

Change `choosePdf` to tap `Select PDFs`. Update the existing busy-state assertion from `find.textContaining('Extracting PDF')` to `find.textContaining('Extracting 1 of 1')`. Update the existing cancelled-selection and replacement-generation assertions to the new filename-labelled content:

```dart
expect(generator.lastText, 'File: COMP4521.pdf Original prepared text');
expect(generator.lastText, 'File: New.pdf Text from /new.pdf');
```

Then add:

```dart
testWidgets('ten files extract sequentially and use one shared AI request', (
  tester,
) async {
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
  expect(find.textContaining('1 of 10'), findsOneWidget);
  firstExtraction.complete(const PreparedPdfText('First text', false));
  await tester.pumpAndSettle();

  expect(textService.paths, files.map((file) => file.path).toList());
  expect(find.text('10.pdf'), findsOneWidget);
  await tester.enterText(find.byType(TextField).last, '7');
  await tester.ensureVisible(find.text('Generate questions'));
  await tester.tap(find.text('Generate questions'));
  await tester.pumpAndSettle();

  expect(generator.calls, 1);
  expect(generator.lastCount, 7);
  expect(generator.lastText, contains('File: 1.pdf'));
  expect(generator.lastText, contains('File: 10.pdf'));
  expect(find.text('AI draft'), findsOneWidget);
});

testWidgets('over-limit and cancelled selections preserve the valid preparation', (
  tester,
) async {
  final library = await makeImportLibrary();
  final results = <List<PickedPdf>>[
    const [PickedPdf(name: 'valid.pdf', path: '/valid.pdf')],
    [for (var index = 0; index < 11; index++)
      PickedPdf(name: '$index.pdf', path: '/$index.pdf')],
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
});

testWidgets('duplicate paths are removed but equal names at new paths remain', (
  tester,
) async {
  final library = await makeImportLibrary();
  final textService = FakePdfTextService(
    (path) async => PreparedPdfText('Text from $path', false),
  );
  await pumpImport(
    tester,
    library: library,
    store: await configuredSettingsStore(),
    picker: FakePdfPicker(() async => const [
      PickedPdf(name: 'same.pdf', path: '/one.pdf'),
      PickedPdf(name: 'same.pdf', path: '/one.pdf'),
      PickedPdf(name: 'same.pdf', path: '/two.pdf'),
    ]),
    textService: textService,
    generator: successfulGenerator(),
  );

  await choosePdf(tester);

  expect(textService.paths, ['/one.pdf', '/two.pdf']);
  expect(find.text('same.pdf'), findsNWidgets(2));
});

testWidgets('a failed file is named and blocks all generation', (tester) async {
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
    picker: FakePdfPicker(() async => const [
      PickedPdf(name: 'good.pdf', path: '/good.pdf'),
      PickedPdf(name: 'scanned.pdf', path: '/scanned.pdf'),
      PickedPdf(name: 'never.pdf', path: '/never.pdf'),
    ]),
    textService: textService,
    generator: generator,
  );

  await choosePdf(tester);

  expect(find.textContaining('scanned.pdf'), findsWidgets);
  expect(find.textContaining('No embedded text found'), findsOneWidget);
  expect(textService.paths, ['/good.pdf', '/scanned.pdf']);
  expect(
    tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Generate questions'),
    ).onPressed,
    isNull,
  );
  expect(generator.calls, 0);
  expect(library.importCalls, 0);
});
```

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart --plain-name 'ten files extract sequentially and use one shared AI request'`

Expected: FAIL because `Select PDFs`, `pickPdfs`, and the multi-file state do not exist.

- [ ] **Step 2: Write failing existing-set retry, collision, and cancellation tests**

Extend `CountingLibraryController`:

```dart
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
```

Add:

```dart
testWidgets('existing-set save retry reuses reviewed questions and unique IDs', (
  tester,
) async {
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
  expect(
    saved.questions.map((question) => question.id),
    ['collision', 'collision-2', 'collision-3'],
  );
  expect(saved.title, before.title);
  expect(saved.folderId, before.folderId);
  expect(saved.source, before.source);
  expect(saved.lastReviewed, before.lastReviewed);
});

testWidgets('cancelled existing-set review and deleted target save nothing', (
  tester,
) async {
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
});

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
  expect(find.text('Retry save'), findsOneWidget);

  await choosePdf(tester);

  expect(find.text('Retry save'), findsNothing);
  expect(generator.calls, 1);
});
```

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart --plain-name 'existing-set save retry reuses reviewed questions and unique IDs'`

Expected: FAIL because `PdfImportScreen.existingSet`, **Add questions**, pending review, and **Retry save** do not exist.

- [ ] **Step 3: Implement explicit modes and multi-file state**

At the top of `lib/views/pdf_import_screen.dart`, add:

```dart
enum PdfImportMode { newSet, existingSet }
```

Replace the widget constructors and fields with:

```dart
class PdfImportScreen extends StatefulWidget {
  const PdfImportScreen({
    super.key,
    required this.library,
    required this.settingsStore,
    required this.picker,
    required this.textService,
    required this.generator,
  }) : mode = PdfImportMode.newSet,
       existingSetId = null,
       existingSetTitle = null;

  const PdfImportScreen.existingSet({
    super.key,
    required this.library,
    required this.settingsStore,
    required this.picker,
    required this.textService,
    required this.generator,
    required String setId,
    required String setTitle,
  }) : mode = PdfImportMode.existingSet,
       existingSetId = setId,
       existingSetTitle = setTitle;

  final LibraryController library;
  final AiSettingsStore settingsStore;
  final PdfPicker picker;
  final PdfTextService textService;
  final QuestionGenerator generator;
  final PdfImportMode mode;
  final String? existingSetId;
  final String? existingSetTitle;

  @override
  State<PdfImportScreen> createState() => _PdfImportScreenState();
}
```

Replace the single-file state and busy getter with:

```dart
List<PickedPdf> _selectedFiles = const [];
PreparedPdfText? _preparedText;
StudySet? _pendingReview;
_PdfImportPhase _phase = _PdfImportPhase.idle;
bool _picking = false;
bool _saving = false;
bool _truncated = false;
String _status = 'Select 1–10 PDFs to extract their text.';
String? _error;

bool get _isExisting => widget.mode == PdfImportMode.existingSet;
bool get _isBusy =>
    _picking ||
    _saving ||
    _phase == _PdfImportPhase.extracting ||
    _phase == _PdfImportPhase.generating;
```

Replace `_selectPdf` with:

```dart
Future<void> _selectPdfs() async {
  if (_isBusy) return;
  setState(() => _picking = true);
  late final List<PickedPdf> picked;
  try {
    picked = await widget.picker.pickPdfs();
  } catch (error) {
    if (!mounted) return;
    setState(() {
      _picking = false;
      _error = error.toString();
    });
    return;
  }
  if (!mounted) return;
  if (picked.isEmpty) {
    setState(() => _picking = false);
    return;
  }
  if (picked.length > 10) {
    setState(() {
      _picking = false;
      _error = 'Choose up to 10 PDFs at a time. Your previous selection was kept.';
    });
    return;
  }

  final selected = <PickedPdf>[];
  final paths = <String>{};
  for (final file in picked) {
    if (paths.add(file.path)) selected.add(file);
  }
  final previousDefaultTitle = _selectedFiles.isEmpty
      ? _defaultTitle
      : _titleFromFilename(_selectedFiles.first.name);
  final deriveTitle = _titleController.text == _defaultTitle ||
      _titleController.text == previousDefaultTitle;
  setState(() {
    _picking = false;
    _selectedFiles = selected;
    _preparedText = null;
    _pendingReview = null;
    _truncated = false;
    _error = null;
    _phase = _PdfImportPhase.extracting;
    if (deriveTitle) {
      _titleController.text = _titleFromFilename(selected.first.name);
    }
  });

  final documents = <PreparedPdfDocument>[];
  for (var index = 0; index < selected.length; index++) {
    final file = selected[index];
    setState(() => _status =
        'Extracting ${index + 1} of ${selected.length}: ${file.name}');
    try {
      final prepared = await widget.textService.extract(file.path);
      if (!mounted) return;
      documents.add(PreparedPdfDocument(file: file, prepared: prepared));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _PdfImportPhase.idle;
        _preparedText = null;
        _status = 'Extraction failed';
        _error = '${file.name}: $error';
      });
      return;
    }
  }

  try {
    final prepared = prepareCombinedPdfText(documents);
    if (!mounted) return;
    setState(() {
      _preparedText = prepared;
      _truncated = prepared.truncated;
      _phase = _PdfImportPhase.ready;
      _status = 'PDF text ready';
    });
  } catch (error) {
    if (!mounted) return;
    setState(() {
      _phase = _PdfImportPhase.idle;
      _preparedText = null;
      _status = 'Extraction failed';
      _error = error.toString();
    });
  }
}
```

Replace the picker button's handler with `_selectPdfs` and its label with `Select PDFs`.

- [ ] **Step 4: Implement one generation request, mode-specific review, and retry**

Replace `_generateQuestions` and add `_saveReviewedDraft`/`_retrySave`:

```dart
Future<void> _generateQuestions() async {
  final prepared = _preparedText;
  if (_isBusy || prepared == null) return;
  final target = _isExisting
      ? widget.library.setById(widget.existingSetId!)
      : null;
  if (_isExisting && target == null) {
    setState(() => _error = 'The target study set no longer exists. Nothing was added.');
    return;
  }
  final folderId = target?.folderId ?? _selectedFolderId;
  if (folderId == null) return;
  final title = target?.title ?? _titleController.text.trim();
  final count = int.tryParse(_countController.text);
  if (!_isExisting && title.isEmpty) {
    setState(() => _error = 'Enter a study set title');
    return;
  }
  if (count == null || count < 5 || count > 20) {
    setState(() => _error = 'Choose between 5 and 20 questions');
    return;
  }

  setState(() {
    _phase = _PdfImportPhase.generating;
    _status = 'Generating questions…';
    _error = null;
  });
  late final List<QuestionDraft> generatedDrafts;
  try {
    final settings = await widget.settingsStore.load();
    if (!mounted) return;
    final validationError = settings.validationError;
    if (validationError != null) {
      setState(() {
        _phase = _PdfImportPhase.ready;
        _status = 'Generation unavailable';
        _error = validationError == 'Enter an API key'
            ? 'Add an API key before generating questions.'
            : 'Check AI Settings: $validationError';
      });
      return;
    }
    generatedDrafts = await widget.generator.generate(
      settings: settings,
      text: prepared.text,
      count: count,
    );
    if (!mounted) return;
  } catch (error) {
    if (!mounted) return;
    setState(() {
      _phase = _PdfImportPhase.ready;
      _status = 'Generation failed';
      _error = error.toString();
    });
    return;
  }

  final questionIds = <String>{
    if (target != null)
      for (final question in target.questions) question.id,
  };
  final draft = StudySet(
    id: target?.id ?? 'draft',
    title: title,
    folderId: folderId,
    source: target?.source ?? StudySetSource.pdfAi,
    questions: [
      for (final question in generatedDrafts)
        question.toQuestion(_newDraftQuestionId(questionIds)),
    ],
  );
  setState(() {
    _phase = _PdfImportPhase.ready;
    _status = 'Review the generated questions before saving.';
  });
  final reviewed = await Navigator.push<StudySet>(
    context,
    MaterialPageRoute(
      builder: (_) => SetEditorScreen.draft(
        draftSet: draft,
        library: widget.library,
        saveLabel: _isExisting ? 'Add questions' : 'Save set',
      ),
    ),
  );
  if (!mounted) return;
  if (reviewed == null) {
    setState(() => _status = _isExisting
        ? 'Draft cancelled. No questions were added.'
        : 'Draft cancelled. No study set was saved.');
    return;
  }
  await _saveReviewedDraft(reviewed);
}

Future<void> _saveReviewedDraft(StudySet reviewed) async {
  if (_saving) return;
  setState(() {
    _pendingReview = reviewed;
    _saving = true;
    _status = _isExisting ? 'Adding questions…' : 'Saving study set…';
    _error = null;
  });
  try {
    if (_isExisting) {
      final target = widget.library.setById(widget.existingSetId!);
      if (target == null) throw StateError('Study set not found');
      await widget.library.addQuestions(target.id, reviewed.questions);
      if (!mounted) return;
      _pendingReview = null;
      Navigator.pop(context, reviewed.questions.length);
    } else {
      final saved = await widget.library.importStudySet(reviewed);
      if (!mounted) return;
      _pendingReview = null;
      Navigator.pop(context, saved.title);
    }
  } catch (_) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _status = _isExisting ? 'Could not add questions' : 'Could not save study set';
      _error = 'Your reviewed draft is still here. Choose Retry save to try again.';
    });
  }
}

Future<void> _retrySave() async {
  final reviewed = _pendingReview;
  if (reviewed != null && !_isBusy) await _saveReviewedDraft(reviewed);
}
```

Add the optional draft label to `SetEditorScreen`:

```dart
const SetEditorScreen.draft({
  Key? key,
  required StudySet draftSet,
  required LibraryController library,
  String saveLabel = 'Save set',
}) : this._(
       key: key,
       draftSet: draftSet,
       library: library,
       saveLabel: saveLabel,
     );
```

Add `this.saveLabel = 'Save set'` to `SetEditorScreen._`, declare `final String saveLabel;`, and replace the draft app-bar `Text('Save set')` with `Text(widget.saveLabel)`. Keep draft **+ Add Question** wired directly to `_openQuestionForm`.

- [ ] **Step 5: Update mode-specific presentation**

Replace the file-card contents with a compact list:

```dart
Text(
  _selectedFiles.isEmpty
      ? 'No PDFs selected'
      : '${_selectedFiles.length} PDF${_selectedFiles.length == 1 ? '' : 's'} selected',
  style: inter(fontSize: 14, fontWeight: FontWeight.w600),
),
for (final file in _selectedFiles)
  Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      file.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: inter(color: colors.onSurfaceVariant, fontSize: 12),
    ),
  ),
const SizedBox(height: 4),
Text(
  _preparedText != null
      ? 'PDF · Text extracted on-device'
      : _phase == _PdfImportPhase.extracting
          ? 'Extracting text on-device…'
          : 'Choose 1–10 text-based PDFs',
  style: inter(color: colors.onSurfaceVariant, fontSize: 12),
),
const SizedBox(height: 10),
OutlinedButton(
  onPressed: _isBusy ? null : _selectPdfs,
  style: OutlinedButton.styleFrom(
    padding: EdgeInsets.zero,
    minimumSize: const Size(0, 40),
    side: BorderSide.none,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  ),
  child: const Text('Select PDFs'),
),
```

Replace the title/folder section with:

```dart
if (_isExisting)
  Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      'Adding to ${widget.existingSetTitle}',
      style: inter(fontSize: 14, fontWeight: FontWeight.w600),
    ),
  )
else ...[
  const SizedBox(height: 12),
  const _FormLabel('Study-set title'),
  TextField(
    controller: _titleController,
    enabled: !_isBusy,
    decoration: InputDecoration(
      filled: true,
      fillColor: colors.surfaceContainer,
    ),
  ),
  const SizedBox(height: 8),
  const _FormLabel('Destination folder'),
  DropdownButtonFormField<String>(
    initialValue: _selectedFolderId,
    decoration: InputDecoration(
      filled: true,
      fillColor: colors.surfaceContainer,
    ),
    items: [
      for (final folder in folders)
        DropdownMenuItem(value: folder.id, child: Text(folder.name)),
    ],
    onChanged: _isBusy
        ? null
        : (folderId) => setState(() => _selectedFolderId = folderId),
  ),
  if (folders.isEmpty) ...[
    const SizedBox(height: 8),
    Text(
      'Create a folder first',
      style: inter(color: colors.error, fontSize: 12),
    ),
  ],
],
```

Use this generation-button condition and retry/copy additions:

```dart
onPressed: !_isBusy &&
        _preparedText != null &&
        (_isExisting || _selectedFolderId != null)
    ? _generateQuestions
    : null,
```

```dart
if (_pendingReview != null && !_isBusy)
  OutlinedButton(
    onPressed: _retrySave,
    child: const Text('Retry save'),
  ),
```

```dart
Text(
  _isExisting
      ? 'Next: review only the new questions. Nothing is added until you choose Add questions.'
      : 'Next: review MCQ and True/False drafts. Nothing is saved until you choose Save set.',
  style: inter(color: colors.onSurfaceVariant, fontSize: 12, height: 1.42),
),
```

Change the truncation message to:

```dart
'Only the first part of the combined documents (60,000 characters total) will be used. Per-file limits may also apply. Choose shorter PDFs for full coverage.',
```

- [ ] **Step 6: Run the complete import widget suite**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart`

Expected: PASS. Retry increments only repository calls, cancelled review adds nothing, deleted targets create no set, and new-set regressions still pass.

### Task 4: Editor Choices and Dependency Wiring

**Files:**
- Modify: `lib/views/set_editor.dart:1-35,57-92,195-205,259-288`
- Modify: `lib/views/dashboard.dart:88-118,214-223`
- Modify: `lib/views/folder_detail.dart:1-27,128-147`
- Test: `test/widget_test.dart:203-237,356-390`
- Test: `test/pdf_import_widget_test.dart`

**Interfaces:**
- Consumes: `PdfImportScreen.existingSet` and `saveLabel` from Task 3.
- Produces: saved `SetEditorScreen` requiring the four existing AI dependencies; draft construction needs none of them.
- Produces: matching required dependencies on `FolderDetailScreen`, supplied by `Dashboard`.

- [ ] **Step 1: Update manual-flow tests and add failing choice-sheet tests**

Add to `test/widget_test.dart`:

```dart
Future<void> openManualQuestionForm(WidgetTester tester) async {
  await tester.tap(find.text('+ Add Question'));
  await tester.pumpAndSettle();
  expect(find.text('Create question'), findsOneWidget);
  expect(find.text('Generate from PDF'), findsOneWidget);
  await tester.tap(find.text('Create question'));
  await tester.pumpAndSettle();
}
```

In the existing **Adding a question via the editor grows the set** and **Adding and re-editing a True/False question via the editor** tests, replace the tap/pump immediately after opening the editor with `await openManualQuestionForm(tester);`. Keep all subsequent form assertions unchanged. Add to `addReviewedQuestion` in `test/pdf_import_widget_test.dart` immediately after tapping draft **+ Add Question**:

```dart
expect(find.text('Generate from PDF'), findsNothing);
expect(find.text('Add Question'), findsOneWidget);
```

Add these integration tests to `importFlowTests()`:

```dart
testWidgets('dashboard editor opens existing-set PDF mode', (tester) async {
  final library = await makeImportLibrary();
  await library.createStudySet(title: 'Existing set', folderId: library.folders.single.id);
  await tester.pumpWidget(
    MaterialApp(
      theme: mindScrollDarkTheme,
      home: Dashboard(
        library: library,
        settingsStore: await configuredSettingsStore(),
        pdfPicker: FakePdfPicker(() async => const []),
        pdfTextService: FakePdfTextService(
          (_) async => const PreparedPdfText('Text', false),
        ),
        questionGenerator: successfulGenerator(),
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

testWidgets('folder-detail editor opens the same existing-set mode', (tester) async {
  final library = await makeImportLibrary();
  await library.createStudySet(title: 'Existing set', folderId: library.folders.single.id);
  await tester.pumpWidget(
    MaterialApp(
      theme: mindScrollDarkTheme,
      home: Dashboard(
        library: library,
        settingsStore: await configuredSettingsStore(),
        pdfPicker: FakePdfPicker(() async => const []),
        pdfTextService: FakePdfTextService(
          (_) async => const PreparedPdfText('Text', false),
        ),
        questionGenerator: successfulGenerator(),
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
```

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/widget_test.dart test/pdf_import_widget_test.dart`

Expected: FAIL because the saved editor still opens the form directly, no PDF choice exists, and the new constructors/dependencies are absent.

- [ ] **Step 2: Write the failing no-new-set integration regression**

Add to `importFlowTests()`:

```dart
testWidgets('reviewed PDF additions return to the same editor without a new set', (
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
  final before = library.setById(target.id)!;
  final generator = successfulGenerator();
  await tester.pumpWidget(
    MaterialApp(
      theme: mindScrollDarkTheme,
      home: Dashboard(
        library: library,
        settingsStore: await configuredSettingsStore(),
        pdfPicker: FakePdfPicker(() async => const [
          PickedPdf(name: 'one.pdf', path: '/one.pdf'),
          PickedPdf(name: 'two.pdf', path: '/two.pdf'),
        ]),
        pdfTextService: FakePdfTextService(
          (path) async => PreparedPdfText('Text from $path', false),
        ),
        questionGenerator: generator,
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
  expect(after.questions.map((question) => question.id).toSet(), hasLength(3));
});
```

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart --plain-name 'reviewed PDF additions return to the same editor without a new set'`

Expected: FAIL because **Generate from PDF** and the existing-set editor route do not exist.

- [ ] **Step 3: Implement the saved-set choice sheet and PDF route**

Add imports for `AiSettingsStore`, `PdfPicker`, `PdfTextService`, `QuestionGenerator`, and `pdf_import_screen.dart` to `set_editor.dart`. Add above `SetEditorScreen`:

```dart
enum _AddQuestionChoice { manual, pdf }
```

Replace the constructors and fields with:

```dart
const SetEditorScreen({
  Key? key,
  required String setId,
  required LibraryController library,
  required AiSettingsStore settingsStore,
  required PdfPicker pdfPicker,
  required PdfTextService pdfTextService,
  required QuestionGenerator questionGenerator,
}) : this._(
       key: key,
       setId: setId,
       library: library,
       settingsStore: settingsStore,
       pdfPicker: pdfPicker,
       pdfTextService: pdfTextService,
       questionGenerator: questionGenerator,
     );

const SetEditorScreen.draft({
  Key? key,
  required StudySet draftSet,
  required LibraryController library,
  String saveLabel = 'Save set',
}) : this._(
       key: key,
       draftSet: draftSet,
       library: library,
       saveLabel: saveLabel,
     );

const SetEditorScreen._({
  super.key,
  this.setId,
  this.draftSet,
  required this.library,
  this.settingsStore,
  this.pdfPicker,
  this.pdfTextService,
  this.questionGenerator,
  this.saveLabel = 'Save set',
});

final String? setId;
final StudySet? draftSet;
final LibraryController library;
final AiSettingsStore? settingsStore;
final PdfPicker? pdfPicker;
final PdfTextService? pdfTextService;
final QuestionGenerator? questionGenerator;
final String saveLabel;
```

Add `_openAddChoice` to the state:

```dart
Future<void> _openAddChoice() async {
  final set = widget.library.setById(widget.setId!);
  if (set == null) return;
  final choice = await showModalBottomSheet<_AddQuestionChoice>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Create question'),
            subtitle: const Text('Add one question manually'),
            onTap: () => Navigator.pop(context, _AddQuestionChoice.manual),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('Generate from PDF'),
            subtitle: const Text('Review AI questions before adding them'),
            onTap: () => Navigator.pop(context, _AddQuestionChoice.pdf),
          ),
        ],
      ),
    ),
  );
  if (!mounted || choice == null) return;
  if (choice == _AddQuestionChoice.manual) {
    await _openQuestionForm(context);
    return;
  }

  final added = await Navigator.push<int>(
    context,
    MaterialPageRoute(
      builder: (_) => PdfImportScreen.existingSet(
        library: widget.library,
        settingsStore: widget.settingsStore!,
        picker: widget.pdfPicker!,
        textService: widget.pdfTextService!,
        generator: widget.questionGenerator!,
        setId: set.id,
        setTitle: set.title,
      ),
    ),
  );
  if (added != null && mounted) {
    _showMessage(
      context,
      '$added ${added == 1 ? 'question' : 'questions'} added',
    );
  }
}
```

Change only saved-mode **+ Add Question** to `onPressed: _openAddChoice`; leave draft add and question-edit actions unchanged. Update the draft banner to:

```dart
Text(
  widget.saveLabel == 'Add questions'
      ? 'Review every answer. Add questions appends only these new questions.'
      : 'Review every answer. Save set creates the study set once.',
  style: inter(fontSize: 12, height: 1.4),
),
```

- [ ] **Step 4: Wire dependencies through dashboard and folder detail**

Add the same service imports to `folder_detail.dart`, extend its constructor/fields, and pass them to the editor:

```dart
const FolderDetailScreen({
  super.key,
  required this.folderId,
  required this.library,
  required this.settingsStore,
  required this.pdfPicker,
  required this.pdfTextService,
  required this.questionGenerator,
});

final String folderId;
final LibraryController library;
final AiSettingsStore settingsStore;
final PdfPicker pdfPicker;
final PdfTextService pdfTextService;
final QuestionGenerator questionGenerator;
```

```dart
SetEditorScreen(
  setId: studySet.id,
  library: _library,
  settingsStore: widget.settingsStore,
  pdfPicker: widget.pdfPicker,
  pdfTextService: widget.pdfTextService,
  questionGenerator: widget.questionGenerator,
)
```

In `dashboard.dart`, use that same `SetEditorScreen` argument set for `_onSetAction`, and construct folder detail as:

```dart
FolderDetailScreen(
  folderId: folder.id,
  library: _library,
  settingsStore: widget.settingsStore,
  pdfPicker: widget.pdfPicker,
  pdfTextService: widget.pdfTextService,
  questionGenerator: widget.questionGenerator,
)
```

Do not instantiate new services in either view and do not change the Import PDF tab's default `PdfImportScreen` constructor.

- [ ] **Step 5: Run editor and integration regressions**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/widget_test.dart test/pdf_import_widget_test.dart test/pdf_import_controller_test.dart test/persistence_test.dart`

Expected: PASS for both entry points, manual choice, manual-only draft add, ordered append, and the existing new-set flow creating exactly one set.

### Task 5: Full Verification, Android Install, and Report Documentation

**Files:**
- Verify: all files changed in Tasks 1–4
- Modify: `docs/progress-log.md`
- Modify: `docs/AI-HANDOFF.md`

**Interfaces:**
- Consumes: the completed implementation and focused test evidence.
- Produces: reproducible verification evidence and an accurate report/handoff; no new runtime API.

- [ ] **Step 1: Format and inspect the scoped diff**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format lib test
/c/Projects/flutter_sdk/flutter/bin/dart format --output=none --set-exit-if-changed lib test
git diff --check
git status --short
```

Expected: second format command exits 0 with 0 changes; `git diff --check` emits nothing. Confirm generated plugin registrants and unrelated pre-existing Sprint 3 changes are not rewritten or accidentally claimed by this feature.

- [ ] **Step 2: Run static analysis and the full hermetic suite**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter analyze
/c/Projects/flutter_sdk/flutter/bin/flutter test
```

Expected: `No issues found!` and `All tests passed!`. Record the actual test count from the command output. Do not run a live AI request as part of this gate.

- [ ] **Step 3: Build and install the standard Android profile APK**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter build apk --profile --target-platform android-arm64
adb devices -l
adb install -r build/app/outputs/flutter-apk/app-profile.apk
```

Expected: build succeeds without a `-P` override and produces `build/app/outputs/flutter-apk/app-profile.apk`; the connected device installs with `Success` while preserving app data. If no device is connected, keep host/build results but state that installation and device checks were not run.

On the installed app, without pressing **Generate questions** solely for verification:

1. Open a saved set from Recent Study Sets, choose **+ Add Question**, and verify **Create question** and **Generate from PDF** appear.
2. Open **Generate from PDF** and verify the target title, hidden new-set metadata fields, multi-select picker, and up-to-10 feedback.
3. Repeat entry through a folder detail screen.
4. Open the Import PDF tab and verify title/folder fields and new-set navigation remain.
5. Use host/fake tests for generation, review, append, rollback, and retry evidence; explicitly distinguish those from native picker/extraction and live API evidence.

- [ ] **Step 4: Update report and handoff with observed facts**

Prepend a dated **Sprint 3 follow-up — multi-PDF and existing-set generation** section to `docs/progress-log.md`. Document the approved one-request/5–20-total decision, 1–10 picker limit, sequential all-or-nothing extraction, shared 60,000-character limit, add-choice sheet, explicit import modes, atomic append, retry without regeneration, actual red/green regressions, exact final commands/results, APK size/install result, and unverified live/native behavior. Add a corresponding **Kimi Code CLI (AI coding assistant)** bullet under the Sprint 3 AI Tool Usage Log, noting inline implementation, fake-based verification, and avoidance of live verification requests to conserve credits.

Refresh `docs/AI-HANDOFF.md` in place:

- Update timestamp, working-tree state, focused/full test counts, build/install evidence, and current focus.
- State that SQLite remains schema v4, new-set Import PDF still calls `importStudySet`, and existing-set mode calls only `addQuestions`.
- Record any native/live checks not exercised and that no commit/push occurred unless the user separately requested one.
- Preserve prior entries and do not claim that Sprint 4 started.

- [ ] **Step 5: Clean verification artifacts and review the final deliverable**

Run:

```bash
git status --short
git diff --check
```

Remove only temporary screenshots, database exports, logs, or probe files created by this task. Do not remove user files, existing build outputs needed for installation, or pre-existing generated registrant changes. Re-read the final diff against the design spec and confirm every failure path persists nothing, only reviewed additions reach the target, and no verification step required a live AI credit.

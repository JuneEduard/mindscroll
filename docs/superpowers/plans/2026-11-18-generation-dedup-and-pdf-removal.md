# Generation Deduplication, Per-PDF Question Limit, and PDF Removal Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prevent duplicate questions when appending to an existing set, scale the question cap to 20 per selected PDF, and let users remove individual PDFs before generating.

**Architecture:** Extend `QuestionGenerator.generate` with an optional existing-question list, build a bounded prompt context and filter normalized duplicate prompts inside `DeepSeekQuestionGenerator`, and update `PdfImportScreen` with a dynamic count cap plus a per-file preparation cache so removals recombine text locally and only fall back to re-extraction when needed.

**Tech Stack:** Flutter/Dart 3.13.7, Material 3, `ChangeNotifier`, `file_picker` 11.x, `read_pdf_text` 0.3.x, `flutter_test`, `sqflite_common_ffi`.

## Global Constraints

- Question minimum stays **5**. Maximum is **`20 × selected PDF count`** when files are selected, with a **20** baseline when none are selected; Generate remains disabled without files.
- It remains **one AI request for the chosen total**; no per-file quota, chunking, or extra API calls.
- Existing-question prompt context includes at most the **100 most recently appended** questions, each prompt truncated to **200 characters**, formatted `[MCQ|True/False | category] prompt`. Options, correct answers and explanations are never sent.
- Duplicate matching is trim + lowercase + collapse whitespace + exact compare against the **full** existing set and within the generated batch. No fuzzy matching.
- Parsing still requires exactly `count` valid drafts with both MCQ and True/False **before** duplicate filtering.
- Zero drafts after filtering: existing-set copy is exactly `The AI only returned questions that already exist in this set. Try again with new PDF content.`; new-set copy is exactly `The AI only returned duplicate questions. Try again with new PDF content.`
- Removing a file that lowers the cap clamps the count and shows exactly `The selection lowered the maximum to <max> questions; the count was reduced to <max>.`
- Accept 1–10 PDFs; keep the existing cancellation, over-limit, sequential all-or-nothing extraction, shared 60,000-character limit, retry and atomic append behavior.
- No database schema, dependency, repository, service-construction or navigation changes.
- Follow TDD: observe each focused test fail for the intended reason before implementing.
- Avoid live AI calls solely for verification. Use fakes/host tests and record live/native behavior as unverified.
- Work in the current workspace; do not create a worktree. **Do not commit or push unless the user explicitly requests it.**
- Run commands from `C:/Projects/IntelliJ/MindScroll` using `/c/Projects/flutter_sdk/flutter/bin`.
- Leave the six pre-existing generated plugin-registrant modifications outside scoped changes.

---

## File Map

- `lib/services/question_generator.dart`: optional existing-question parameter, bounded prompt context builder, normalized duplicate filtering.
- `lib/views/pdf_import_screen.dart`: dynamic 20-per-PDF cap, clamp notice, preparation cache, file removal, re-extraction fallback, duplicate wiring and empty-result error.
- `lib/views/set_editor.dart`: optional `duplicatesRemoved` and review-banner notice.
- `test/question_generator_test.dart`: prompt-context, cap/truncation and duplicate-filtering unit tests.
- `test/pdf_import_widget_test.dart`: cap/validation, removal, title, busy, fallback, retry-clearing, context-passing and duplicate-notice tests; fake generator captures `existingQuestions`.
- `test/test_doubles.dart`: fake generator signature update.
- `docs/progress-log.md`, `docs/AI-HANDOFF.md`: implementation and verification evidence.

### Task 1: Existing-Question Context and Duplicate Filtering

**Files:**
- Modify: `lib/services/question_generator.dart:36-42,105-169`
- Modify: `test/test_doubles.dart:22-31`
- Modify: `test/pdf_import_widget_test.dart:189-208`
- Test: `test/question_generator_test.dart`

**Interfaces:**
- Produces: `QuestionGenerator.generate({required AiSettings settings, required String text, required int count, List<Question> existingQuestions = const []})`.
- Produces: `DeepSeekQuestionGenerator` returns only drafts whose normalized prompts are new.
- Produces: `FakeQuestionGenerator.lastExistingQuestions: List<Question>` in `test/pdf_import_widget_test.dart`.

- [ ] **Step 1: Write failing generator tests**

Add these constants after the existing `trueFalse` map in `test/question_generator_test.dart`:

```dart
const existingHotReload = Question(
  id: 'existing-mcq',
  category: 'Mobile apps',
  prompt: 'What is hot reload?',
  options: ['Hot reload', 'Cold start', 'Tree shaking', 'Null safety'],
  correctIndex: 0,
  explanation: 'Injects code into a running VM.',
);
const existingStaticTyping = Question(
  id: 'existing-tf',
  category: 'Dart',
  prompt: 'Dart is statically typed.',
  type: QuestionType.trueFalse,
  options: ['True', 'False'],
  correctIndex: 0,
  explanation: 'Dart checks types at compile time.',
);
```

Add this helper after `validMixedPayload`:

```dart
String systemMessage(FakeTransport transport) {
  final messages = transport.body['messages']! as List;
  return (messages.first as Map)['content'] as String;
}
```

Append these tests inside `main()`:

```dart
test('existing questions include type, category and prompt but no answers', () async {
  final transport = FakeTransport(AiHttpResponse(200, validMixedPayload));
  await DeepSeekQuestionGenerator(transport: transport).generate(
    settings: const AiSettings(apiKey: 'secret'),
    text: 'PDF text',
    count: 2,
    existingQuestions: const [existingHotReload, existingStaticTyping],
  );

  final system = systemMessage(transport);
  expect(system, contains('[MCQ | Mobile apps] What is hot reload?'));
  expect(system, contains('[True/False | Dart] Dart is statically typed.'));
  expect(system, contains('Do not repeat or closely paraphrase'));
  expect(system, isNot(contains('Cold start')));
  expect(system, isNot(contains('Injects code')));
  expect(system, isNot(contains('compile time')));
});

test('no existing-question guidance is sent for an empty list', () async {
  final transport = FakeTransport(AiHttpResponse(200, validMixedPayload));
  await DeepSeekQuestionGenerator(transport: transport).generate(
    settings: const AiSettings(apiKey: 'secret'),
    text: 'PDF text',
    count: 2,
  );

  final system = systemMessage(transport);
  expect(system, isNot(contains('Do not repeat')));
  expect(system, isNot(contains('Existing questions')));
});

test('existing prompt context caps at 100 recent questions and 200 characters', () async {
  final existing = [
    for (var index = 0; index <= 100; index++)
      Question(
        id: 'existing-$index',
        category: 'Topic',
        prompt: index == 100 ? 'a' * 300 : 'Question $index',
        options: const ['A', 'B', 'C', 'D'],
        correctIndex: 0,
        explanation: '',
      ),
  ];
  final transport = FakeTransport(AiHttpResponse(200, validMixedPayload));
  await DeepSeekQuestionGenerator(transport: transport).generate(
    settings: const AiSettings(apiKey: 'secret'),
    text: 'PDF text',
    count: 2,
    existingQuestions: existing,
  );

  final system = systemMessage(transport);
  expect('[MCQ | Topic]'.allMatches(system).length, 100);
  expect(system, isNot(contains('Question 0')));
  expect(system, contains('a' * 200));
  expect(system, isNot(contains('a' * 201)));
});

test('removes normalized duplicates against existing questions', () async {
  final payload = chatPayload(
    jsonEncode([
      {...mcq, 'prompt': '  WHAT   is hot reload? '},
      {...trueFalse, 'prompt': 'A new statement.'},
    ]),
  );
  final drafts = await DeepSeekQuestionGenerator(
    transport: FakeTransport(AiHttpResponse(200, payload)),
  ).generate(
    settings: const AiSettings(apiKey: 'secret'),
    text: 'PDF text',
    count: 2,
    existingQuestions: const [existingHotReload],
  );

  expect(drafts.map((draft) => draft.prompt), ['A new statement.']);
});

test('removes duplicate prompts within one generated batch', () async {
  final payload = chatPayload(
    jsonEncode([
      {...mcq, 'prompt': 'Repeat me'},
      {
        ...mcq,
        'prompt': '  repeat   ME ',
        'options': ['One', 'Two', 'Three', 'Four'],
      },
      {...trueFalse, 'prompt': 'Unique statement.'},
    ]),
  );
  final drafts = await DeepSeekQuestionGenerator(
    transport: FakeTransport(AiHttpResponse(200, payload)),
  ).generate(
    settings: const AiSettings(apiKey: 'secret'),
    text: 'PDF text',
    count: 3,
  );

  expect(drafts.map((draft) => draft.prompt), [
    'Repeat me',
    'Unique statement.',
  ]);
});

test('returns an empty list when every draft already exists', () async {
  final payload = chatPayload(
    jsonEncode([
      {...mcq, 'prompt': 'What is hot reload?'},
      {...trueFalse, 'prompt': 'Dart is statically typed.'},
    ]),
  );
  final drafts = await DeepSeekQuestionGenerator(
    transport: FakeTransport(AiHttpResponse(200, payload)),
  ).generate(
    settings: const AiSettings(apiKey: 'secret'),
    text: 'PDF text',
    count: 2,
    existingQuestions: const [existingHotReload, existingStaticTyping],
  );

  expect(drafts, isEmpty);
});
```

- [ ] **Step 2: Run the generator tests and confirm the missing-parameter failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/question_generator_test.dart`

Expected: FAIL during compilation because `generate` has no `existingQuestions` parameter.

- [ ] **Step 3: Implement the parameter, prompt context, and filter**

Replace the abstract interface in `lib/services/question_generator.dart` with:

```dart
abstract class QuestionGenerator {
  Future<List<QuestionDraft>> generate({
    required AiSettings settings,
    required String text,
    required int count,
    List<Question> existingQuestions = const [],
  });
}
```

Replace `DeepSeekQuestionGenerator.generate` with:

```dart
  @override
  Future<List<QuestionDraft>> generate({
    required AiSettings settings,
    required String text,
    required int count,
    List<Question> existingQuestions = const [],
  }) async {
    try {
      if (!settings.configured) {
        throw const QuestionGenerationException(
          'Configure an API key before generating questions',
        );
      }
      final response = await transport
          .postJson(
            uri: Uri.parse(settings.endpoint.trim()),
            headers: {
              'Authorization': 'Bearer ${settings.apiKey.trim()}',
              'Content-Type': 'application/json',
            },
            body: {
              'model': settings.model.trim(),
              'messages': [
                {
                  'role': 'system',
                  'content': _buildSystemPrompt(count, existingQuestions),
                },
                {'role': 'user', 'content': text},
              ],
            },
          )
          .timeout(
            timeout,
            onTimeout: () async {
              await transport.cancelActiveRequests();
              throw TimeoutException('AI request timed out', timeout);
            },
          );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw QuestionGenerationException(
          'AI request failed (${response.statusCode}): ${response.body}',
        );
      }
      final envelope = jsonDecode(response.body);
      final content = envelope['choices'][0]['message']['content'] as String;
      return _removeDuplicatePrompts(
        parseGeneratedQuestions(content, count),
        existingQuestions,
      );
    } catch (error) {
      final secret = settings.apiKey.trim();
      final raw = error.toString();
      final safe = secret.isEmpty ? raw : raw.replaceAll(secret, '[redacted]');
      throw QuestionGenerationException(safe);
    }
  }
```

Add these top-level declarations immediately after the `DeepSeekQuestionGenerator` class (before `parseGeneratedQuestions`):

```dart
const _existingPromptLimit = 100;
const _existingPromptCharacters = 200;

String _buildSystemPrompt(int count, List<Question> existingQuestions) {
  final buffer = StringBuffer(
    'Return only a JSON array of exactly $count questions. Include both mcq '
    'and trueFalse. Use fields type, category, prompt, options, correctIndex, '
    'explanation; trueFalse may use answer.',
  );
  if (existingQuestions.isEmpty) return buffer.toString();

  final start = existingQuestions.length <= _existingPromptLimit
      ? 0
      : existingQuestions.length - _existingPromptLimit;
  buffer
    ..write(
      '\n\nDo not repeat or closely paraphrase any of the existing '
      'questions. Generate only new questions.\nExisting questions:\n',
    );
  for (var index = start; index < existingQuestions.length; index++) {
    final question = existingQuestions[index];
    final prompt = question.prompt.length <= _existingPromptCharacters
        ? question.prompt
        : question.prompt.substring(0, _existingPromptCharacters);
    final type = question.type == QuestionType.trueFalse ? 'True/False' : 'MCQ';
    buffer.writeln('- [$type | ${question.category}] $prompt');
  }
  return buffer.toString();
}

List<QuestionDraft> _removeDuplicatePrompts(
  List<QuestionDraft> drafts,
  List<Question> existingQuestions,
) {
  final seen = {
    for (final question in existingQuestions) _normalizePrompt(question.prompt),
  };
  final unique = <QuestionDraft>[];
  for (final draft in drafts) {
    if (seen.add(_normalizePrompt(draft.prompt))) unique.add(draft);
  }
  return unique;
}

String _normalizePrompt(String prompt) =>
    prompt.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
```

Update `test/test_doubles.dart`: add `import 'package:mindscroll/models/questions.dart';` and replace the fake generator with:

```dart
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
```

Replace the fake generator in `test/pdf_import_widget_test.dart` with:

```dart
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
```

- [ ] **Step 4: Run the focused tests**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/question_generator_test.dart`

Expected: PASS, including context content, 100/200 caps, both duplicate directions, and the all-duplicate empty result.

### Task 2: Dynamic 20-per-PDF Question Cap

**Files:**
- Modify: `lib/views/pdf_import_screen.dart:67-84,137-148,193-196,229-232,483-535,542-571`
- Test: `test/pdf_import_widget_test.dart`

**Interfaces:**
- Produces: `_maxQuestions` (`20 × selected PDFs`, or 20 with no files).
- Produces: `_clampQuestionCount()` which lowers an oversized count and sets `_limitNotice`.
- Consumes: existing `pumpImport`, `FakePdfPicker`, `FakePdfTextService`, `successfulGenerator`.

- [ ] **Step 1: Write failing cap tests**

Add these tests inside `importFlowTests()` in `test/pdf_import_widget_test.dart`:

```dart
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
    tester.widget<TextButton>(find.widgetWithText(TextButton, '+')).onPressed,
    isNull,
  );
  await tester.tap(find.text('Generate questions'));
  await tester.pumpAndSettle();
  expect(generator.calls, 1);
  expect(generator.lastCount, 40);
});
```

- [ ] **Step 2: Run the cap tests and confirm failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart --plain-name 'one PDF caps the question count at 20'`

Expected: FAIL because the subtitle is still `5–20 questions` and the cap is fixed at 20.

- [ ] **Step 3: Implement the dynamic cap and notice**

Add these state members after `_questionCount` in `_PdfImportScreenState`:

```dart
  String? _limitNotice;

  int get _maxQuestions =>
      _selectedFiles.isEmpty ? 20 : 20 * _selectedFiles.length;

  void _clampQuestionCount() {
    final max = _maxQuestions;
    if (_questionCount <= max) {
      _limitNotice = null;
      return;
    }
    _countController.text = '$max';
    _limitNotice =
        'The selection lowered the maximum to $max questions; '
        'the count was reduced to $max.';
  }
```

In `_selectPdfs`, add `_clampQuestionCount();` inside the main `setState`, immediately after the title-derivation block:

```dart
      if (deriveTitle) {
        _titleController.text = _titleFromFilename(selected.first.name);
      }
      _clampQuestionCount();
```

Replace `_changeQuestionCount` with:

```dart
  void _changeQuestionCount(int delta) {
    final count = (_questionCount + delta).clamp(5, _maxQuestions);
    setState(() {
      _countController.text = '$count';
      _limitNotice = null;
    });
  }
```

Replace the count validation in `_generateQuestions` with:

```dart
    if (count == null || count < 5 || count > _maxQuestions) {
      setState(() => _error = 'Choose between 5 and $_maxQuestions questions');
      return;
    }
```

In the question-count row, replace the subtitle:

```dart
                      Text(
                        _selectedFiles.isEmpty
                            ? '5–20 questions'
                            : '5–$_maxQuestions total · 20 per PDF',
                        style: inter(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
```

Replace the increase-button condition with:

```dart
                        onPressed: !_isBusy && _questionCount < _maxQuestions
                            ? () => _changeQuestionCount(1)
                            : null,
```

Replace the count field's `onChanged` with:

```dart
                          onChanged: (_) =>
                              setState(() => _limitNotice = null),
```

Immediately after the question-count `Row` (before the status `Row` that starts with `if (_isBusy)`), add:

```dart
            if (_limitNotice != null) ...[
              const SizedBox(height: 8),
              Text(
                _limitNotice!,
                style: inter(
                  color: _warningColor,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
```

- [ ] **Step 4: Run the import widget suite**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart`

Expected: PASS for both new cap tests and all existing import tests.

### Task 3: Individual PDF Removal with Local Recomputation

**Files:**
- Modify: `lib/views/pdf_import_screen.dart:67-75,98-191,389-401`
- Test: `test/pdf_import_widget_test.dart`

**Interfaces:**
- Produces: `_preparedByPath: Map<String, PreparedPdfText>`.
- Produces: `_extractSelection(List<PickedPdf>)` and `_applyPreparedDocuments(List<PickedPdf>)`.
- Produces: `_removePdf(PickedPdf)` and remove controls tooltipped `Remove <filename>`.
- Consumes: Task 2's `_clampQuestionCount` and `_limitNotice`.

- [ ] **Step 1: Write failing removal tests**

Add these tests inside `importFlowTests()`:

```dart
testWidgets('removing a PDF recombines cached text without re-reading files', (
  tester,
) async {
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
});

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

testWidgets('removing the last PDF resets preparation and disables generation', (
  tester,
) async {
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
  expect(find.text('Select 1–10 PDFs to extract their text.'), findsOneWidget);
  expect(find.text('5–20 questions'), findsOneWidget);
  expect(
    tester
        .widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Generate questions'),
        )
        .onPressed,
    isNull,
  );
});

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
```

Also update the ten-file test's scroll target so the taller rows do not make the finder offstage:

```dart
      await tester.ensureVisible(
        find.text('Generate questions', skipOffstage: false),
      );
```

Extend the existing `busy states prevent concurrent extraction and generation` test. After the assertion `expect(generator.calls, 1);` that follows the generation tap, add:

```dart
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
```

- [ ] **Step 2: Run the removal tests and confirm failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart --plain-name 'removing a PDF recombines cached text without re-reading files'`

Expected: FAIL because no `Remove <filename>` control exists.

- [ ] **Step 3: Implement the preparation cache, removal, and re-extraction fallback**

Add the cache field after `_selectedFiles`:

```dart
  final _preparedByPath = <String, PreparedPdfText>{};
```

Replace the complete `_selectPdfs` method with:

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
        _error =
            'Choose up to 10 PDFs at a time. Your previous selection was kept.';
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
    final deriveTitle =
        _titleController.text == _defaultTitle ||
        _titleController.text == previousDefaultTitle;
    setState(() {
      _picking = false;
      _selectedFiles = selected;
      _preparedByPath.clear();
      _preparedText = null;
      _pendingReview = null;
      _truncated = false;
      _error = null;
      _phase = _PdfImportPhase.extracting;
      if (deriveTitle) {
        _titleController.text = _titleFromFilename(selected.first.name);
      }
      _clampQuestionCount();
    });

    await _extractSelection(selected);
  }
```

Add these methods after `_selectPdfs`:

```dart
  Future<void> _extractSelection(List<PickedPdf> files) async {
    for (var index = 0; index < files.length; index++) {
      final file = files[index];
      setState(
        () => _status =
            'Extracting ${index + 1} of ${files.length}: ${file.name}',
      );
      try {
        final prepared = await widget.textService.extract(file.path);
        if (!mounted) return;
        _preparedByPath[file.path] = prepared;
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
    _applyPreparedDocuments(files);
  }

  void _applyPreparedDocuments(List<PickedPdf> files) {
    if (!mounted) return;
    try {
      final prepared = prepareCombinedPdfText([
        for (final file in files)
          PreparedPdfDocument(file: file, prepared: _preparedByPath[file.path]!),
      ]);
      setState(() {
        _preparedText = prepared;
        _truncated = prepared.truncated;
        _phase = _PdfImportPhase.ready;
        _status = 'PDF text ready';
        _error = null;
      });
    } catch (error) {
      setState(() {
        _phase = _PdfImportPhase.idle;
        _preparedText = null;
        _status = 'Extraction failed';
        _error = error.toString();
      });
    }
  }

  Future<void> _removePdf(PickedPdf file) async {
    if (_isBusy ||
        !_selectedFiles.any((selected) => selected.path == file.path)) {
      return;
    }
    final previousDefaultTitle = _selectedFiles.isEmpty
        ? _defaultTitle
        : _titleFromFilename(_selectedFiles.first.name);
    final deriveTitle =
        _titleController.text == _defaultTitle ||
        _titleController.text == previousDefaultTitle;
    final remaining = [
      for (final selected in _selectedFiles)
        if (selected.path != file.path) selected,
    ];

    if (remaining.isEmpty) {
      setState(() {
        _selectedFiles = const [];
        _preparedByPath.clear();
        _preparedText = null;
        _pendingReview = null;
        _truncated = false;
        _phase = _PdfImportPhase.idle;
        _status = 'Select 1–10 PDFs to extract their text.';
        _error = null;
        _clampQuestionCount();
      });
      return;
    }

    setState(() {
      _selectedFiles = remaining;
      _preparedByPath.remove(file.path);
      _preparedText = null;
      _pendingReview = null;
      _truncated = false;
      _error = null;
      if (deriveTitle) {
        _titleController.text = _titleFromFilename(remaining.first.name);
      }
      _clampQuestionCount();
    });

    if (remaining.every(
      (selected) => _preparedByPath.containsKey(selected.path),
    )) {
      _applyPreparedDocuments(remaining);
      return;
    }

    setState(() => _phase = _PdfImportPhase.extracting);
    await _extractSelection(remaining);
  }
```

Replace the filename loop in the PDF card with:

```dart
                  for (final file in _selectedFiles)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              file.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: inter(
                                color: colors.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 22,
                            height: 22,
                            child: IconButton(
                              tooltip: 'Remove ${file.name}',
                              onPressed: _isBusy
                                  ? null
                                  : () => _removePdf(file),
                              padding: EdgeInsets.zero,
                              iconSize: 14,
                              constraints: const BoxConstraints(
                                minWidth: 22,
                                minHeight: 22,
                              ),
                              icon: const Icon(Icons.close),
                            ),
                          ),
                        ],
                      ),
                    ),
```

- [ ] **Step 4: Run the complete import widget suite**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart`

Expected: PASS for cached recomputation, title behavior, last-file reset, busy disabling, clamp notice, failed-file fallback, and all existing tests.

### Task 4: Duplicate Wiring, Empty Result, and Review Notice

**Files:**
- Modify: `lib/views/pdf_import_screen.dart:254-258,269-297`
- Modify: `lib/views/set_editor.dart:16-31,65-67,296-331`
- Test: `test/pdf_import_widget_test.dart`

**Interfaces:**
- Consumes: Task 1's `existingQuestions` parameter and `FakeQuestionGenerator.lastExistingQuestions`.
- Produces: `SetEditorScreen.draft(..., int duplicatesRemoved = 0)`.
- Produces: review banner copy for removed duplicates.

- [ ] **Step 1: Write failing wiring and notice tests**

Add these tests inside `importFlowTests()`:

```dart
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

testWidgets('new-set generation sends no existing questions', (tester) async {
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

testWidgets('duplicate removal is reported and only unique questions are saved', (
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
});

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
```

- [ ] **Step 2: Run the wiring tests and confirm failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart --plain-name 'existing-set generation sends the current questions'`

Expected: FAIL because the generator receives no existing questions.

- [ ] **Step 3: Implement context passing, the empty-result guard, and the banner**

In `_generateQuestions`, replace the generator call with:

```dart
      generatedDrafts = await widget.generator.generate(
        settings: settings,
        text: prepared.text,
        count: count,
        existingQuestions: target?.questions ?? const [],
      );
```

Immediately after the generation `try/catch` block and before `final questionIds`, add:

```dart
    if (generatedDrafts.isEmpty) {
      setState(() {
        _phase = _PdfImportPhase.ready;
        _status = 'Generation failed';
        _error = _isExisting
            ? 'The AI only returned questions that already exist in this '
                  'set. Try again with new PDF content.'
            : 'The AI only returned duplicate questions. Try again with new '
                  'PDF content.';
      });
      return;
    }
    final duplicatesRemoved = count - generatedDrafts.length;
```

Pass the count to the draft editor:

```dart
        builder: (_) => SetEditorScreen.draft(
          draftSet: draft,
          library: widget.library,
          saveLabel: _isExisting ? 'Add questions' : 'Save set',
          duplicatesRemoved: duplicatesRemoved,
        ),
```

In `lib/views/set_editor.dart`, replace the draft constructor with:

```dart
  const SetEditorScreen.draft({
    Key? key,
    required StudySet draftSet,
    required LibraryController library,
    String saveLabel = 'Save set',
    int duplicatesRemoved = 0,
  }) : this._(
         key: key,
         draftSet: draftSet,
         library: library,
         saveLabel: saveLabel,
         duplicatesRemoved: duplicatesRemoved,
       );
```

Add `this.duplicatesRemoved = 0,` to `SetEditorScreen._` after `this.saveLabel = 'Save set',` and add the field after `final String saveLabel;`:

```dart
  final int duplicatesRemoved;
```

In the draft banner, immediately after the existing review-copy `Text` (the one ending with `style: inter(fontSize: 12, height: 1.4),`), add:

```dart
                          if (widget.duplicatesRemoved > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              widget.duplicatesRemoved == 1
                                  ? '1 duplicate question removed.'
                                  : '${widget.duplicatesRemoved} duplicate '
                                        'questions removed.',
                              style: inter(
                                fontSize: 12,
                                height: 1.4,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
```

- [ ] **Step 4: Run the affected suites**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart test/question_generator_test.dart`

Expected: PASS for context passing in both modes, the duplicate notice with unique-only append, the all-duplicate error, and all prior tests.

### Task 5: Full Verification, Android Install, and Report Documentation

**Files:**
- Verify: all files changed in Tasks 1–4
- Modify: `docs/progress-log.md`
- Modify: `docs/AI-HANDOFF.md`

**Interfaces:**
- Consumes: completed implementation and focused evidence.
- Produces: reproducible verification evidence and an accurate handoff.

- [ ] **Step 1: Format and inspect the scoped diff**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format lib test
/c/Projects/flutter_sdk/flutter/bin/dart format --output=none --set-exit-if-changed lib test
git diff --check
git status --short
```

Expected: the second format command exits 0 with 0 changes; `git diff --check` emits no whitespace errors (LF/CRLF notices are acceptable). Confirm the generated plugin registrants were not deliberately edited.

- [ ] **Step 2: Run static analysis and the full hermetic suite**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter analyze
/c/Projects/flutter_sdk/flutter/bin/flutter test
```

Expected: `No issues found!` and `All tests passed!`. Record the exact test count. Do not make a live AI request.

- [ ] **Step 3: Build and install the standard Android profile APK**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter build apk --profile --target-platform android-arm64
adb devices -l
adb install -r build/app/outputs/flutter-apk/app-profile.apk
```

Expected: build succeeds without a `-P` override; the connected device installs with `Success` and preserves app data. If no device is connected, keep host/build evidence and state that install/device checks were not run.

On the installed app, without selecting real PDFs solely for verification:

1. Open the Import PDF tab and confirm `No PDFs selected`, `Select PDFs`, the `5–20 questions` subtitle and the disabled Generate button.
2. Open a saved set from Recent Study Sets, choose **+ Add Question** → **Generate from PDF**, and confirm `Adding to [set]`, the same empty card and the count row.
3. Do **not** trigger a live generation. Removal, multi-file caps, duplicate filtering and the review notice are covered by host/fake tests; native picker/extraction remains unverified unless the user separately exercises it.

- [ ] **Step 4: Update the report and handoff with observed facts**

Prepend a dated **Sprint 3 follow-up — generation deduplication, per-PDF cap, and PDF removal** section to `docs/progress-log.md`. Document:

- The optional existing-question contract, the 100/200 prompt bounds, the exact normalization rule, within-batch filtering, the zero-draft error and the review notice.
- The 5–`20 × N` cap, one-request behavior, clamp notice copy and provider-output limitation.
- Per-file removal, cached recompute, re-extraction fallback, last-file reset and title behavior.
- Red/green focused evidence, exact final commands/results, APK size/install result and unverified live/native behavior.
- A **Claude Code (AI coding assistant)** bullet under the Sprint 3 AI Tool Usage Log noting inline TDD, fake-based verification and no live AI requests.

Refresh `docs/AI-HANDOFF.md` in place: timestamp, working-tree state, focused/full test counts, build/install evidence, current focus, and unverified areas. State that SQLite remains schema v4, new-set mode still uses `importStudySet`, existing-set mode still uses only `addQuestions`, and no commit/push occurred. Do not claim Sprint 4 started.

- [ ] **Step 5: Clean artifacts and review the final deliverable**

Run:

```bash
git status --short
git diff --check
```

Remove only temporary screenshots, database exports, logs or probe files created by this task. Re-read the final diff against the spec and confirm: duplicate filtering never touches the existing set, removed files disappear from the combined text, the count never exceeds `20 × N`, no failure path persists partial data, and no verification step spent a live AI request.

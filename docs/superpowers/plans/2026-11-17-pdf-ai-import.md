# PDF and AI Question Import Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the deferred Sprint 3 PDF-to-quiz flow with on-device extraction, DeepSeek-compatible MCQ/True–False generation, editable in-memory review, and one transactional save.

**Architecture:** Keep the existing native Flutter MVVM and repository patterns. Small settings, picker, extraction, transport, and generation interfaces isolate plugins and network access from testable logic; the existing set editor gains a draft mode, and `LibraryController` persists only the reviewed `StudySetSource.pdfAi` set.

**Tech Stack:** Flutter/Dart 3.13.7, Material 3, SQLite schema v4, file_picker 11.x, read_pdf_text 0.3.x, flutter_secure_storage 9.2.x, dart:io/dart:convert, flutter_test, sqflite_common_ffi.

## Global Constraints

- Use on-device PDF extraction and direct DeepSeek-compatible API access; no backend, OCR, Syncfusion license, or additional HTTP/state-management package.
- The first UI is barebones: existing Midnight Violet theme, Inter, Material controls, safe areas, and single-column layouts; no unrelated visual redesign.
- API key, endpoint, and model persist locally through `flutter_secure_storage`; never log or expose the API key.
- Default endpoint is `https://api.deepseek.com/chat/completions`; default model is `deepseek-chat`; endpoints must be absolute HTTPS URIs with a host; API timeout is 60 seconds.
- Question count defaults to 10 and accepts 5 through 20; each response contains exactly the requested count and at least one MCQ and one True/False question.
- Send at most 60,000 extracted characters and visibly disclose truncation.
- Generated questions remain in memory until **Save set**; cancellation and all failures persist nothing.
- SQLite remains schema v4. Insert a reviewed set and all attached questions in one transaction.
- Follow TDD: run each focused test and observe its expected failure before implementation.
- Run commands from `C:/Projects/IntelliJ/MindScroll` with the SDK at `/c/Projects/flutter_sdk/flutter/bin`.

---

## File Map

- `pubspec.yaml`, `pubspec.lock`: add file picker, PDF extraction, and secure-storage dependencies.
- `lib/models/ai_settings.dart`: immutable settings, defaults, and validation.
- `lib/data/ai_settings_store.dart`: settings storage interface, secure implementation, and in-memory implementation.
- `lib/models/question_draft.dart`: generated question data without persistence IDs.
- `lib/services/pdf_picker.dart`: single-PDF picker abstraction and file_picker implementation.
- `lib/services/pdf_text_service.dart`: extraction abstraction, read_pdf_text implementation, normalization/truncation.
- `lib/services/question_generator.dart`: HTTP transport, DeepSeek-compatible request, strict response parsing.
- `lib/controllers/library_controller.dart`: import a reviewed draft as one PDF/AI set.
- `lib/data/library_repository.dart`: document and mirror attached-question insertion.
- `lib/data/sqlite_library_repository.dart`: transactional set/question insertion.
- `lib/views/ai_settings_screen.dart`: barebones settings form.
- `lib/views/pdf_import_screen.dart`: barebones selection, extraction, generation, review, and save flow.
- `lib/views/set_editor.dart`: existing immediate mode plus isolated draft mode.
- `lib/views/dashboard.dart`, `lib/main.dart`: production dependency wiring and navigation.
- `android/app/src/main/AndroidManifest.xml`: production internet permission.
- `test/ai_settings_test.dart`, `test/pdf_text_service_test.dart`, `test/question_generator_test.dart`, `test/pdf_import_controller_test.dart`, `test/pdf_import_widget_test.dart`: focused coverage.
- `test/widget_test.dart`, `test/persistence_test.dart`: app fixture and SQLite attached-question coverage.
- `README.md`, `docs/progress-log.md`, `docs/AI-HANDOFF.md`: final behavior, AI usage, verification, and handoff.

### Task 1: AI Settings Model and Storage

**Files:**
- Modify: `pubspec.yaml`
- Create: `lib/models/ai_settings.dart`
- Create: `lib/data/ai_settings_store.dart`
- Create: `test/ai_settings_test.dart`

**Interfaces:**
- Produces: `AiSettings({apiKey, endpoint, model})`, `AiSettings.validationError`, `AiSettings.configured`, `AiSettings.copyWith(...)`.
- Produces: `AiSettingsStore.load()`, `save(AiSettings)`, `clearApiKey()`; concrete `SecureAiSettingsStore` and `InMemoryAiSettingsStore`.

- [ ] **Step 1: Add compatible dependencies and write the failing tests**

Add to `pubspec.yaml` dependencies, then run `flutter pub get`:

```yaml
  file_picker: ^11.0.2
  read_pdf_text: ^0.3.0
  flutter_secure_storage: ^9.2.4
```

Create `test/ai_settings_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/models/ai_settings.dart';

void main() {
  test('defaults are empty key with DeepSeek endpoint and model', () {
    const settings = AiSettings();
    expect(settings.configured, isFalse);
    expect(settings.endpoint, 'https://api.deepseek.com/chat/completions');
    expect(settings.model, 'deepseek-chat');
  });

  test('validation requires key, endpoint, model and absolute HTTPS URI', () {
    expect(const AiSettings().validationError, contains('API key'));
    expect(
      const AiSettings(apiKey: 'k', endpoint: 'not a uri').validationError,
      contains('HTTPS'),
    );
    expect(
      const AiSettings(apiKey: 'k', model: ' ').validationError,
      contains('model'),
    );
    expect(const AiSettings(apiKey: 'k').validationError, isNull);
  });

  test('store round-trips settings and clearing preserves endpoint/model', () async {
    final store = InMemoryAiSettingsStore();
    await store.save(
      const AiSettings(apiKey: 'secret', endpoint: 'https://example.com/v1', model: 'm'),
    );
    expect((await store.load()).apiKey, 'secret');
    await store.clearApiKey();
    final cleared = await store.load();
    expect(cleared.apiKey, isEmpty);
    expect(cleared.endpoint, 'https://example.com/v1');
    expect(cleared.model, 'm');
  });
}
```

- [ ] **Step 2: Run the test and confirm the missing-type failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/ai_settings_test.dart`

Expected: FAIL because `AiSettings` and the stores do not exist.

- [ ] **Step 3: Implement settings validation**

Create `lib/models/ai_settings.dart`:

```dart
class AiSettings {
  static const defaultEndpoint = 'https://api.deepseek.com/chat/completions';
  static const defaultModel = 'deepseek-chat';

  final String apiKey;
  final String endpoint;
  final String model;

  const AiSettings({
    this.apiKey = '',
    this.endpoint = defaultEndpoint,
    this.model = defaultModel,
  });

  bool get configured => apiKey.trim().isNotEmpty;

  String? get validationError {
    if (apiKey.trim().isEmpty) return 'Enter an API key';
    if (model.trim().isEmpty) return 'Enter a model';
    final uri = Uri.tryParse(endpoint.trim());
    if (uri == null || !uri.isAbsolute ||
        uri.scheme != 'https' || uri.host.isEmpty) {
      return 'Enter an absolute HTTPS endpoint';
    }
    return null;
  }

  AiSettings copyWith({String? apiKey, String? endpoint, String? model}) {
    return AiSettings(
      apiKey: apiKey ?? this.apiKey,
      endpoint: endpoint ?? this.endpoint,
      model: model ?? this.model,
    );
  }
}
```

- [ ] **Step 4: Implement secure and in-memory stores**

Create `lib/data/ai_settings_store.dart`:

```dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/ai_settings.dart';

abstract class AiSettingsStore {
  Future<AiSettings> load();
  Future<void> save(AiSettings settings);
  Future<void> clearApiKey();
}

class SecureAiSettingsStore implements AiSettingsStore {
  SecureAiSettingsStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'ai_api_key';
  static const _endpoint = 'ai_endpoint';
  static const _model = 'ai_model';
  final FlutterSecureStorage _storage;

  @override
  Future<AiSettings> load() async {
    final values = await Future.wait([
      _storage.read(key: _key),
      _storage.read(key: _endpoint),
      _storage.read(key: _model),
    ]);
    return AiSettings(
      apiKey: values[0] ?? '',
      endpoint: values[1] ?? AiSettings.defaultEndpoint,
      model: values[2] ?? AiSettings.defaultModel,
    );
  }

  @override
  Future<void> save(AiSettings settings) async {
    await Future.wait([
      _storage.write(key: _key, value: settings.apiKey.trim()),
      _storage.write(key: _endpoint, value: settings.endpoint.trim()),
      _storage.write(key: _model, value: settings.model.trim()),
    ]);
  }

  @override
  Future<void> clearApiKey() => _storage.delete(key: _key);
}

class InMemoryAiSettingsStore implements AiSettingsStore {
  AiSettings _settings = const AiSettings();

  @override
  Future<AiSettings> load() async => _settings;

  @override
  Future<void> save(AiSettings settings) async {
    _settings = AiSettings(
      apiKey: settings.apiKey.trim(),
      endpoint: settings.endpoint.trim(),
      model: settings.model.trim(),
    );
  }

  @override
  Future<void> clearApiKey() async {
    _settings = _settings.copyWith(apiKey: '');
  }
}
```

- [ ] **Step 5: Run the tests and commit**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/ai_settings_test.dart`
Expected: 3 PASS.

```bash
git add pubspec.yaml pubspec.lock lib/models/ai_settings.dart lib/data/ai_settings_store.dart test/ai_settings_test.dart
git commit -m "AI: add locally persisted generation settings"
```

### Task 2: PDF Selection and Text Preparation

**Files:**
- Create: `lib/services/pdf_picker.dart`
- Create: `lib/services/pdf_text_service.dart`
- Create: `test/pdf_text_service_test.dart`

**Interfaces:**
- Produces: `PickedPdf(name, path)`, `PdfPicker.pickPdf()`, `FilePdfPicker`.
- Produces: `PreparedPdfText(text, truncated)`, `PdfTextService.extract(path)`, `ReadPdfTextService`, `preparePdfText(raw)`.
- Consumes: `file_picker` and `read_pdf_text` from Task 1.

- [ ] **Step 1: Write failing normalization, limit, and empty-text tests**

Create `test/pdf_text_service_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/services/pdf_text_service.dart';

void main() {
  test('preparePdfText normalizes whitespace', () {
    final result = preparePdfText('  Chapter 1\n\nMobile\tapps  ');
    expect(result.text, 'Chapter 1 Mobile apps');
    expect(result.truncated, isFalse);
  });

  test('preparePdfText truncates at preceding whitespace and reports it', () {
    final raw = '${'a' * 59990} ${'b' * 30}';
    final result = preparePdfText(raw);
    expect(result.text.length, 59990);
    expect(result.text, 'a' * 59990);
    expect(result.truncated, isTrue);
  });

  test('preparePdfText rejects image-only or empty extraction', () {
    expect(() => preparePdfText(' \n\t '), throwsA(isA<PdfTextException>()));
  });
}
```

- [ ] **Step 2: Run the test and confirm missing implementation**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_text_service_test.dart`
Expected: FAIL because `preparePdfText` and `PdfTextException` do not exist.

- [ ] **Step 3: Implement extraction and preparation**

Create `lib/services/pdf_text_service.dart`:

```dart
import 'package:read_pdf_text/read_pdf_text.dart';

class PreparedPdfText {
  final String text;
  final bool truncated;
  const PreparedPdfText(this.text, this.truncated);
}

class PdfTextException implements Exception {
  final String message;
  const PdfTextException(this.message);
  @override
  String toString() => message;
}

PreparedPdfText preparePdfText(String raw) {
  const limit = 60000;
  final normalized = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (normalized.isEmpty) {
    throw const PdfTextException(
      'No embedded text found. Choose a text-based PDF; scanned PDFs are not supported.',
    );
  }
  if (normalized.length <= limit) return PreparedPdfText(normalized, false);
  final breakAt = normalized.lastIndexOf(' ', limit);
  final end = breakAt > 0 ? breakAt : limit;
  return PreparedPdfText(normalized.substring(0, end).trim(), true);
}

abstract class PdfTextService {
  Future<PreparedPdfText> extract(String path);
}

class ReadPdfTextService implements PdfTextService {
  @override
  Future<PreparedPdfText> extract(String path) async {
    try {
      return preparePdfText(await ReadPdfText.getPDFtext(path));
    } on PdfTextException {
      rethrow;
    } catch (error) {
      throw PdfTextException('Could not read this PDF: $error');
    }
  }
}
```

Create `lib/services/pdf_picker.dart`:

```dart
import 'package:file_picker/file_picker.dart';

class PickedPdf {
  final String name;
  final String path;
  const PickedPdf({required this.name, required this.path});
}

abstract class PdfPicker {
  Future<PickedPdf?> pickPdf();
}

class FilePdfPicker implements PdfPicker {
  @override
  Future<PickedPdf?> pickPdf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    final file = result?.files.single;
    if (file == null) return null;
    final path = file.path;
    if (path == null) {
      throw const FormatException('The selected PDF has no readable local path');
    }
    return PickedPdf(name: file.name, path: path);
  }
}
```

- [ ] **Step 4: Run focused tests and commit**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_text_service_test.dart`
Expected: 3 PASS.

```bash
git add lib/services/pdf_picker.dart lib/services/pdf_text_service.dart test/pdf_text_service_test.dart
git commit -m "PDF: select documents and prepare embedded text"
```

### Task 3: Generated Question Model and DeepSeek Service

**Files:**
- Create: `lib/models/question_draft.dart`
- Create: `lib/services/question_generator.dart`
- Create: `test/question_generator_test.dart`

**Interfaces:**
- Produces: `QuestionDraft.toQuestion(String id)`.
- Produces: `QuestionGenerator.generate({required AiSettings settings, required String text, required int count})`.
- Produces: `AiHttpTransport`, `DartIoHttpTransport`, `DeepSeekQuestionGenerator`, `QuestionGenerationException`.
- Consumes: `AiSettings` from Task 1.

- [ ] **Step 1: Write failing parser, transport, and redaction tests**

Create `test/question_generator_test.dart` with this transport and fixtures, followed by the test cases below:

```dart
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/models/ai_settings.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:mindscroll/services/question_generator.dart';

class FakeTransport implements AiHttpTransport {
  FakeTransport(this.response);
  final AiHttpResponse response;
  late Uri uri;
  late Map<String, String> headers;
  late Map<String, Object?> body;

  @override
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) async {
    this.uri = uri;
    this.headers = headers;
    this.body = body;
    return response;
  }
}

const mcq = <String, Object?>{
  'type': 'mcq', 'category': 'Flutter', 'prompt': 'Which widget lays out children vertically?',
  'options': ['Column', 'Row', 'Stack', 'Wrap'], 'correctIndex': 0, 'explanation': 'Column is vertical.',
};
const trueFalse = <String, Object?>{
  'type': 'trueFalse', 'category': 'Flutter', 'prompt': 'Flutter uses Dart.',
  'answer': true, 'explanation': '',
};
String chatPayload(String content) => jsonEncode({
  'choices': [{'message': {'content': content}}],
});
final validQuestionContent = jsonEncode([mcq, trueFalse]);
final validMixedPayload = chatPayload(validQuestionContent);
final wrongCountPayload = chatPayload(jsonEncode([mcq]));
final duplicateOptionsPayload = chatPayload(jsonEncode([
  {...mcq, 'options': ['Same', 'Same', 'C', 'D']}, trueFalse,
]));
final badAnswerPayload = chatPayload(jsonEncode([
  {...mcq, 'correctIndex': 4}, trueFalse,
]));
final oneTypePayload = chatPayload(jsonEncode([mcq, mcq]));

void main() {
  test('generates mixed validated drafts and sends configured request', () async {
    final transport = FakeTransport(const AiHttpResponse(200, validMixedPayload));
    final generator = DeepSeekQuestionGenerator(transport: transport);
    final drafts = await generator.generate(
      settings: const AiSettings(apiKey: 'secret', model: 'deepseek-chat'),
      text: 'PDF text', count: 2,
    );
    expect(drafts.map((q) => q.type), containsAll(QuestionType.values));
    expect(transport.uri.toString(), AiSettings.defaultEndpoint);
    expect(transport.headers['Authorization'], 'Bearer secret');
    expect(transport.body['model'], 'deepseek-chat');
    expect(transport.body['messages'], hasLength(2));
  });

  test('accepts one surrounding JSON code fence', () async {
    final transport = FakeTransport(AiHttpResponse(200, chatPayload('```json\n$validQuestionContent\n```')));
    final drafts = await DeepSeekQuestionGenerator(transport: transport).generate(
      settings: const AiSettings(apiKey: 'secret'), text: 'PDF text', count: 2,
    );
    expect(drafts, hasLength(2));
  });

  test('rejects wrong counts, duplicate options, bad answers, and one-type responses', () async {
    for (final payload in [wrongCountPayload, duplicateOptionsPayload, badAnswerPayload, oneTypePayload]) {
      final transport = FakeTransport(AiHttpResponse(200, payload));
      expect(
        () => DeepSeekQuestionGenerator(transport: transport).generate(
          settings: const AiSettings(apiKey: 'secret'), text: 'PDF text', count: 2,
        ),
        throwsA(isA<QuestionGenerationException>()),
      );
    }
  });

  test('redacts API key from service errors', () async {
    final transport = FakeTransport(const AiHttpResponse(401, 'bad secret'));
    expect(
      () => DeepSeekQuestionGenerator(transport: transport).generate(
        settings: const AiSettings(apiKey: 'secret'), text: 'PDF text', count: 2,
      ),
      throwsA(predicate((Object e) => !e.toString().contains('secret'))),
    );
  });
}
```

The valid fixture contains one four-option MCQ with `correctIndex: 0` and one True/False item with `answer: true`; each invalid fixture isolates its named condition.

- [ ] **Step 2: Run the test and confirm missing service**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/question_generator_test.dart`
Expected: FAIL because the transport, generator, and draft model do not exist.

- [ ] **Step 3: Implement the draft conversion**

Create `lib/models/question_draft.dart`:

```dart
import 'questions.dart';

class QuestionDraft {
  final String category;
  final String prompt;
  final QuestionType type;
  final List<String> options;
  final int correctIndex;
  final String explanation;

  const QuestionDraft({
    required this.category,
    required this.prompt,
    required this.type,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });

  Question toQuestion(String id) => Question(
    id: id, category: category, prompt: prompt, type: type,
    options: options, correctIndex: correctIndex, explanation: explanation,
  );
}
```

- [ ] **Step 4: Implement transport, request, and strict parser**

Create `lib/services/question_generator.dart` with these exact public signatures:

```dart
class AiHttpResponse {
  final int statusCode;
  final String body;
  const AiHttpResponse(this.statusCode, this.body);
}

class QuestionGenerationException implements Exception {
  final String message;
  const QuestionGenerationException(this.message);
  @override
  String toString() => message;
}

abstract class AiHttpTransport {
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
  });
}

abstract class QuestionGenerator {
  Future<List<QuestionDraft>> generate({
    required AiSettings settings,
    required String text,
    required int count,
  });
}

class DeepSeekQuestionGenerator implements QuestionGenerator {
  DeepSeekQuestionGenerator({required this.transport});
  final AiHttpTransport transport;
}
```

Implement the concrete transport exactly as follows:

```dart
class DartIoHttpTransport implements AiHttpTransport {
  DartIoHttpTransport({HttpClient? client}) : _client = client ?? HttpClient();
  final HttpClient _client;

  @override
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) async {
    final request = await _client.postUrl(uri);
    headers.forEach(request.headers.set);
    request.add(utf8.encode(jsonEncode(body)));
    final response = await request.close();
    return AiHttpResponse(
      response.statusCode,
      await response.transform(utf8.decoder).join(),
    );
  }
}
```

Implement `generate` with this request shape and error boundary:

```dart
@override
Future<List<QuestionDraft>> generate({
  required AiSettings settings,
  required String text,
  required int count,
}) async {
  try {
    if (!settings.configured) {
      throw const QuestionGenerationException('Configure an API key before generating questions');
    }
    final response = await transport.postJson(
      uri: Uri.parse(settings.endpoint.trim()),
      headers: {
        'Authorization': 'Bearer ${settings.apiKey.trim()}',
        'Content-Type': 'application/json',
      },
      body: {
        'model': settings.model.trim(),
        'messages': [
          {'role': 'system', 'content': 'Return only a JSON array of exactly $count questions. Include both mcq and trueFalse. Use fields type, category, prompt, options, correctIndex, explanation; trueFalse may use answer.'},
          {'role': 'user', 'content': text},
        ],
      },
    ).timeout(const Duration(seconds: 60));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw QuestionGenerationException('AI request failed (${response.statusCode}): ${response.body}');
    }
    final envelope = jsonDecode(response.body);
    final content = envelope['choices'][0]['message']['content'] as String;
    return parseGeneratedQuestions(content, count);
  } catch (error) {
    final secret = settings.apiKey.trim();
    final raw = error.toString();
    final safe = secret.isEmpty ? raw : raw.replaceAll(secret, '[redacted]');
    throw QuestionGenerationException(safe);
  }
}
```

Parse `choices[0].message.content`, strip one surrounding code fence, and validate with this top-level function:

```dart
List<QuestionDraft> parseGeneratedQuestions(String content, int count) {
  final fence = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$').firstMatch(content.trim());
  final decoded = jsonDecode(fence?.group(1) ?? content);
  if (decoded is! List || decoded.length != count) {
    throw const QuestionGenerationException('AI returned the wrong question count');
  }
  final drafts = [for (final item in decoded) _parseQuestion(item)];
  if (!drafts.any((q) => q.type == QuestionType.mcq) ||
      !drafts.any((q) => q.type == QuestionType.trueFalse)) {
    throw const QuestionGenerationException('AI must return both MCQ and True/False questions');
  }
  return drafts;
}
```

`_parseQuestion` must reject non-map items, unknown types, blank prompts/categories of the wrong type, MCQs without exactly four distinct non-empty strings, out-of-range indices, and invalid True/False answers. Normalize blank category to `General`, omitted explanation to `''`, and True/False options to `['True', 'False']`. Accept MCQ `correctIndex` as an integer or `answer` as an exact case-insensitive option; accept True/False `correctIndex` 0/1, `answer` as a boolean, or `'true'`/`'false'`. Wrap parsing, HTTP status, timeout, and transport failures in `QuestionGenerationException`; replace every occurrence of `settings.apiKey` in error text with `[redacted]` before exposing it.

- [ ] **Step 5: Run focused tests and commit**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/question_generator_test.dart`
Expected: all parser, request, and redaction tests PASS.

```bash
git add lib/models/question_draft.dart lib/services/question_generator.dart test/question_generator_test.dart
git commit -m "AI: generate and validate mixed question drafts"
```

### Task 4: Atomic Reviewed-Set Persistence

**Files:**
- Modify: `lib/controllers/library_controller.dart`
- Modify: `lib/data/library_repository.dart`
- Modify: `lib/data/sqlite_library_repository.dart`
- Create: `test/pdf_import_controller_test.dart`
- Modify: `test/persistence_test.dart`

**Interfaces:**
- Produces: `Future<StudySet> LibraryController.importStudySet(StudySet draft)`.
- Changes: `LibraryRepository.insertStudySet` persists both the set and `studySet.questions`.
- Consumes: `QuestionDraft.toQuestion` from Task 3 and existing `newQuestionId()`.

- [ ] **Step 1: Write failing controller and SQLite round-trip tests**

Create a controller test that builds a draft with one MCQ and one True/False question using `library.newQuestionId()` and `QuestionDraft.toQuestion`, calls `importStudySet`, and asserts:

```dart
expect(saved.source, StudySetSource.pdfAi);
expect(saved.id, isNot('draft'));
expect(saved.questions, hasLength(2));
expect(repository.studySets.single.questions, hasLength(2));
expect(repository.studySets.single.source, StudySetSource.pdfAi);
```

Add a persistence test that inserts a `StudySetSource.pdfAi` set with attached MCQ and True/False questions through `SqliteLibraryRepository.insertStudySet`, closes/reopens the repository, and asserts both questions, options, correct indices, order, and source survive.

- [ ] **Step 2: Run both tests and confirm failures**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_controller_test.dart test/persistence_test.dart`
Expected: controller FAIL because `importStudySet` is missing; SQLite FAIL because attached questions are not inserted.

- [ ] **Step 3: Implement controller import**

Add to `LibraryController`:

```dart
Future<StudySet> importStudySet(StudySet draft) async {
  final imported = StudySet(
    id: _newId('set'),
    title: draft.title,
    folderId: draft.folderId,
    source: StudySetSource.pdfAi,
    questions: draft.questions,
  );
  await repository.insertStudySet(imported);
  _studySets = [imported, ..._studySets];
  notifyListeners();
  return imported;
}
```

Update the repository interface documentation to state that `insertStudySet` inserts attached questions in their list order. The existing in-memory implementation already retains the complete object; leave its behavior unchanged.

- [ ] **Step 4: Make SQLite insertion transactional**

Replace SQLite `insertStudySet` with a transaction that inserts the existing `study_sets` row, then loops over `studySet.questions` and inserts `_questionRow(studySet.id, question, index)`. Use `DateTime.now().millisecondsSinceEpoch` for `created_at`, matching manual creation. Keep `updateStudySet` limited to set metadata.

- [ ] **Step 5: Run tests and commit**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_controller_test.dart test/persistence_test.dart`
Expected: all controller and persistence tests PASS.

```bash
git add lib/controllers/library_controller.dart lib/data/library_repository.dart lib/data/sqlite_library_repository.dart test/pdf_import_controller_test.dart test/persistence_test.dart
git commit -m "Library: persist reviewed AI sets atomically"
```

### Task 5: Barebones AI Settings Screen and Composition Root

**Files:**
- Create: `lib/views/ai_settings_screen.dart`
- Modify: `lib/views/dashboard.dart`
- Modify: `lib/main.dart`
- Modify: `test/widget_test.dart`
- Create: `test/pdf_import_widget_test.dart`

**Interfaces:**
- Produces: `AiSettingsScreen(store: AiSettingsStore)`.
- Changes: `MindScroll` and `Dashboard` require `AiSettingsStore`, `PdfPicker`, `PdfTextService`, and `QuestionGenerator` and pass them toward import navigation.
- Consumes: Tasks 1–3 interfaces.

- [ ] **Step 1: Write failing settings widget tests**

In `test/pdf_import_widget_test.dart`, use `InMemoryAiSettingsStore` and pump `MaterialApp(theme: mindScrollDarkTheme, home: AiSettingsScreen(store: store))`. Test that defaults load, invalid input shows validation, valid save persists trimmed values, show/hide toggles `obscureText`, and Clear API key removes only the key. Do not use real secure storage.

- [ ] **Step 2: Run tests and confirm missing screen**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart`
Expected: FAIL because `AiSettingsScreen` does not exist.

- [ ] **Step 3: Implement the settings form**

Implement a stateful `AiSettingsScreen` that loads `store.load()` in `initState`, owns/disposes three controllers, and uses an obscured API-key `TextField`, endpoint/model fields, a local-storage privacy note, Save settings, and Clear API key. Save uses `AiSettings.validationError`, calls `store.save`, and shows `Settings saved`. Clear calls `store.clearApiKey`, clears only the key controller, and shows `API key cleared`. Guard every post-await context use with `mounted`.

- [ ] **Step 4: Wire production dependencies and dashboard gear**

In `main()` construct `SecureAiSettingsStore`, `FilePdfPicker`, `ReadPdfTextService`, and `DeepSeekQuestionGenerator(transport: DartIoHttpTransport())`. Require these four services on `MindScroll` and `Dashboard`. The gear pushes `AiSettingsScreen(store: settingsStore)` instead of showing `Settings opened`.

Update `seededApp()` in `test/widget_test.dart` to supply `InMemoryAiSettingsStore`, a fake picker, a fake extractor, and a fake generator. Put shared fakes in `test/pdf_import_widget_test.dart` only if no import cycle results; otherwise create `test/test_doubles.dart` with exact implementations of the four interfaces.

- [ ] **Step 5: Run settings and existing widget tests, then commit**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart test/widget_test.dart`
Expected: all settings and original widget tests PASS.

```bash
git add lib/views/ai_settings_screen.dart lib/views/dashboard.dart lib/main.dart test/widget_test.dart test/pdf_import_widget_test.dart test/test_doubles.dart
git commit -m "UI: add barebones AI settings screen"
```

### Task 6: Existing Set Editor Draft Mode

**Files:**
- Modify: `lib/views/set_editor.dart`
- Modify: `test/pdf_import_widget_test.dart`

**Interfaces:**
- Keeps: `SetEditorScreen({required String setId, required LibraryController library})` immediate-save behavior.
- Produces: `SetEditorScreen.draft({required StudySet draftSet, required LibraryController library})`, returning the reviewed `StudySet` via `Navigator.pop` only on Save set.
- Consumes: `LibraryController.importStudySet` is called later by the import screen, not by draft editing.

- [ ] **Step 1: Write failing draft-isolation widget tests**

Build a `StudySetSource.pdfAi` draft containing one generated question. Pump `SetEditorScreen.draft` with an in-memory library. Test add/edit/delete changes the visible draft but not `library.studySets`; Save set pops the edited draft; an empty draft disables Save set and explains that one question is required; back after a review edit shows a discard dialog; confirm returns null and writes nothing.

- [ ] **Step 2: Run tests and confirm missing constructor**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart`
Expected: FAIL because `SetEditorScreen.draft` does not exist.

- [ ] **Step 3: Implement dual-mode editor state**

Convert `SetEditorScreen` to a `StatefulWidget` while preserving its existing public constructor. Add:

```dart
const SetEditorScreen.draft({
  super.key,
  required StudySet draftSet,
  required LibraryController library,
}) : this._(draftSet: draftSet, library: library);
```

Use nullable `setId`/`draftSet` fields and a private shared constructor. In state, initialize a mutable draft copy. Existing mode continues calling `library.saveQuestion` and `deleteQuestion`; draft mode updates only local question lists and marks `_dirty`. Both modes reuse `_QuestionTile` and `QuestionEditScreen` unchanged. Draft app-bar title is the draft title with an `AI draft` subtitle/badge and a Save set action enabled only when questions remain. Save pops the current draft object.

Use `PopScope` for draft back navigation: clean drafts can pop; dirty drafts show Cancel/Discard confirmation and pop only after Discard. Existing manual mode has no new confirmation.

- [ ] **Step 4: Run draft and original editor tests**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart test/widget_test.dart`
Expected: draft-isolation tests and all pre-existing add/edit/delete editor tests PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/views/set_editor.dart test/pdf_import_widget_test.dart
git commit -m "Editor: review AI question drafts before saving"
```

### Task 7: End-to-End Barebones PDF Import Flow

**Files:**
- Create: `lib/views/pdf_import_screen.dart`
- Modify: `lib/views/dashboard.dart`
- Modify: `android/app/src/main/AndroidManifest.xml`
- Modify: `test/pdf_import_widget_test.dart`

**Interfaces:**
- Produces: `PdfImportScreen(library, settingsStore, picker, textService, generator)`.
- Consumes: every interface from Tasks 1–6.

- [ ] **Step 1: Write failing import-flow tests**

Using fake picker/extractor/generator/store and an in-memory library, cover:

1. Import PDF opens the route without selecting a third tab.
2. Selecting `COMP4521.pdf` fills editable title `COMP4521`, extracts text, and shows the filename.
3. Generate with missing key shows configuration guidance and saves nothing.
4. Successful generation opens draft review; editing then Save set creates exactly one `pdfAi` set and returns to the dashboard with its badge.
5. Cancelling review, extraction failure, generator failure, and invalid response create no set.
6. Truncated extraction displays the first-part notice.
7. Controls prevent concurrent extraction/generation and cancelled file selection preserves the previous file.

- [ ] **Step 2: Run tests and confirm missing import screen**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/pdf_import_widget_test.dart`
Expected: FAIL because `PdfImportScreen` and dashboard navigation do not exist.

- [ ] **Step 3: Implement the import state machine**

Implement a stateful screen with idle/extracting/ready/generating states. It owns/disposes title and count controllers and stores the selected file, prepared text, selected folder ID, status, error, and truncation flag. Default folder is `library.folders.first.id`; if folders are empty, show `Create a folder first` and disable generation.

PDF selection calls `picker.pickPdf`, leaves prior state untouched on null, derives the title only while it still matches the previous filename/default, and immediately calls `textService.extract`. Generation trims title, parses count 5–20, loads and validates settings, and calls `generator.generate`. Convert drafts using `library.newQuestionId()` and `QuestionDraft.toQuestion`, create `StudySet(id: 'draft', source: StudySetSource.pdfAi, ...)`, and push `SetEditorScreen.draft`. If it returns a reviewed set, call `library.importStudySet` once and pop the import route with the saved title. Never save before that return.

Build the single-column UI exactly from the approved spec: picker card, filename, title, folder dropdown, count stepper, status/truncation/error areas, Generate questions, and AI Settings shortcut. Disable conflicting controls during asynchronous work and use `mounted` after awaits.

- [ ] **Step 4: Wire navigation and Android network access**

Dashboard Import PDF pushes `PdfImportScreen` with the required services and leaves `_selectedNavigationIndex` unchanged. Show `Study set created` after a non-null result. Add at the top level of `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.INTERNET" />
```

- [ ] **Step 5: Run the full host gate and commit**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format --output=none --set-exit-if-changed lib test
/c/Projects/flutter_sdk/flutter/bin/flutter analyze
/c/Projects/flutter_sdk/flutter/bin/flutter test
```

Expected: formatting unchanged, 0 analysis issues, all old and new tests PASS.

```bash
git add lib/views/pdf_import_screen.dart lib/views/dashboard.dart android/app/src/main/AndroidManifest.xml test/pdf_import_widget_test.dart linux/flutter/generated_plugin_registrant.cc linux/flutter/generated_plugins.cmake macos/Flutter/GeneratedPluginRegistrant.swift windows/flutter/generated_plugin_registrant.cc windows/flutter/generated_plugins.cmake ios/Runner/GeneratedPluginRegistrant.m
git commit -m "PDF: import AI-generated quizzes after review"
```

### Task 8: Device Verification and Sprint 3 Reporting

**Files:**
- Modify: `README.md`
- Modify: `docs/progress-log.md`
- Modify: `docs/AI-HANDOFF.md`

**Interfaces:**
- Consumes: the complete flow from Task 7.
- Produces: factual final feature status, exact verification results, AI-usage record, and current handoff.

- [x] **Step 1: Build the Android profile APK**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter build apk --profile --target-platform android-arm64`
Expected: `Built build/app/outputs/flutter-apk/app-profile.apk`.

Actual: the original unmodified command failed because `file_picker` Kotlin was
not compiled with `android.builtInKotlin=false`. The permanent follow-up fix
sets `android.builtInKotlin=true` in `android/gradle.properties` while retaining
`android.newDsl=false`. Re-running the exact standard command above with no
`-P` override passed and built the 40.3 MB APK successfully.

- [ ] **Step 2: Verify on the Android 15 device**

Connect the documented wireless ADB device, install with `adb install -r build/app/outputs/flutter-apk/app-profile.apk`, and use a real text-based PDF. Verify settings restart persistence, PDF selection/extraction, truncation notice when applicable, mixed draft review, edit/delete, one transactional save, source badge, and force-stop/relaunch persistence. Use a deterministic HTTPS mock endpoint for the device end-to-end run so no real key is embedded in test artifacts. Exercise empty/scanned PDF behavior if such a file is available.

Actual: not run. The documented wireless device was not connected or
discoverable, and its mDNS name did not resolve. All device checks remain open.

- [x] **Step 3: Verify the live API only if credentials are supplied**

If the user enters a DeepSeek-compatible key, run one real generation and record model/endpoint, question types, review/save, and any error without recording the key. If no key is supplied, explicitly record `Live external API verification: not run (no user credentials supplied)`; do not claim the mocked run proves the live service.

- [x] **Step 4: Re-run the final host gate and inspect generated files**

Run the format/analyze/test commands from Task 7 Step 5 and `git status --short`. Keep substantive generated plugin registrations required by the new plugins, remove only temporary artifacts created by verification, and never discard unrelated user files.

- [x] **Step 5: Update documentation and commit**

Update README feature statuses and test count, prepend actual Sprint 3 completion/verification details to `docs/progress-log.md`, append Kimi Code CLI AI-usage facts including the Figma prompt and barebones-first strategy, and refresh the Snapshot/current focus/next steps plus a new handoff entry in `docs/AI-HANDOFF.md`. Sprint 4 remains not started.

```bash
git add README.md docs/progress-log.md docs/AI-HANDOFF.md docs/superpowers/plans/2026-11-17-pdf-ai-import.md
git commit -m "Docs: complete Sprint 3 PDF and AI import"
```

### Final review hardening

The final implementation supersedes the earlier settings and transport snippets:
endpoints must be absolute HTTPS URIs with a host; `AiHttpTransport` exposes
`cancelActiveRequests()`; `DartIoHttpTransport` tracks a client per request and
aborts/closes active work; and `DeepSeekQuestionGenerator` awaits cancellation
on timeout before returning an error. Its production `defaultTimeout` remains
`const Duration(seconds: 60)`, with constructor injection for delayed tests.

AI Settings disables fields and actions during initial loading and mutations,
tracks input revisions so stale loads cannot overwrite edits, serializes
save/clear with a busy guard, and shows controlled storage-failure feedback.
Focused tests cover HTTP rejection, missing HTTPS hosts, the exact production
timeout, delayed cancellation/non-overlapping retry, delayed stores, concurrent
save/clear attempts, and all three storage-failure paths. Future device mock
verification uses HTTPS; no cleartext platform traffic was enabled.

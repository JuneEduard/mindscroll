# Note Authoring Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Match the note authoring screen to the supplied Figma layout in the dark theme, with rich text, optional folder assignment, save-in-place behavior, and non-destructive persistence migration.

**Architecture:** Keep the existing MVVM/repository flow. `Note` carries nullable folder and Quill Delta JSON fields alongside its plain-text body; `LibraryController` writes both repositories through the existing interface. Only `NoteEditorScreen` and private supporting widgets change visually, using `flutter_quill` and the existing Midnight Violet theme.

**Tech Stack:** Flutter 3.47.8, Dart 3.13.7, Material 3, flutter_quill 11.5.1, SQLite/sqflite schema v4, flutter_test, sqflite_common_ffi.

## Global Constraints

- Do not change the visual design of the notes list, dashboard, folder screens, quiz screens, or any screen other than note authoring.
- Use the existing Midnight Violet dark theme and semantic color roles; do not add a runtime light theme.
- Leave `Figma/Week 2/Note Authoring` unchanged as the archived light-theme reference.
- **No folder** is the default. Folder deletion preserves notes and resets their folder IDs to null.
- Store Quill Delta JSON plus a plain-text snapshot. Existing v3 notes retain their content and migrate with null folder/content JSON.
- Save stays in the editor, shows confirmation, and repeated saves update the same note.
- Use native Flutter/ChangeNotifier state management; do not add another state-management package.
- Follow TDD: write and run each failing test before its implementation.

---

## File Map

- `pubspec.yaml` / `pubspec.lock`: add flutter_quill and Flutter localization SDK wiring.
- `lib/main.dart`: register localization delegates without visual changes.
- `lib/models/note.dart`: add folder/rich-content fields and nullable-copy semantics.
- `lib/controllers/library_controller.dart`: note save return ID, folder assignment, folder-delete note preservation.
- `lib/data/library_repository.dart`: preserve folder-linked notes in the in-memory repository.
- `lib/data/sqlite_library_repository.dart`: schema v4, note field mapping, migration.
- `lib/views/notes_screen.dart`: replace only `NoteEditorScreen` and its state; add private editor helpers/widgets below it.
- `test/note_controller_test.dart`: focused model/controller tests.
- `test/persistence_test.dart`: v4 round-trip and v3 migration tests.
- `test/widget_test.dart`: update note flow for save-in-place and cover new authoring controls.
- `README.md`, `docs/progress-log.md`, `docs/AI-HANDOFF.md`: record actual final behavior and verification after implementation.

### Task 1: Note Folder and Rich-Content Model

**Files:**
- Create: `test/note_controller_test.dart`
- Modify: `lib/models/note.dart`
- Modify: `lib/controllers/library_controller.dart:72-78,155-187`
- Modify: `lib/data/library_repository.dart:65-69`

**Interfaces:**
- Produces: `Note.folderId` (`String?`), `Note.contentJson` (`String?`).
- Produces: `Future<String?> LibraryController.saveNote({String? id, required String title, required String body, String? folderId, String? contentJson})`.
- Consumes: existing seeded `comp4521` folder and repository write-through behavior.

- [ ] **Step 1: Write the failing controller tests**

Create `test/note_controller_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/data/library_repository.dart';

void main() {
  test('saveNote stores folder and rich content and returns a stable ID', () async {
    final repository = InMemoryLibraryRepository();
    final library = LibraryController(repository: repository);
    await library.load();

    final id = await library.saveNote(
      title: 'Architecture',
      body: 'Plain preview',
      folderId: 'comp4521',
      contentJson: '[{"insert":"Rich text\\n"}]',
    );
    final updatedId = await library.saveNote(
      id: id,
      title: 'Architecture updated',
      body: 'Updated preview',
      folderId: null,
      contentJson: '[{"insert":"Updated\\n"}]',
    );

    expect(id, isNotNull);
    expect(updatedId, id);
    expect(library.notes, hasLength(1));
    expect(library.notes.single.folderId, isNull);
    expect(library.notes.single.contentJson, '[{"insert":"Updated\\n"}]');
    expect(repository.notes.single.title, 'Architecture updated');
  });

  test('deleting a folder preserves its notes as No folder', () async {
    final repository = InMemoryLibraryRepository();
    final library = LibraryController(repository: repository);
    await library.load();
    final id = await library.saveNote(
      title: 'Keep me',
      body: 'Note body',
      folderId: 'comp4521',
    );

    await library.deleteFolder('comp4521');

    expect(library.notes.single.id, id);
    expect(library.notes.single.folderId, isNull);
    expect(repository.notes.single.folderId, isNull);
  });
}
```

- [ ] **Step 2: Run the tests and confirm the compile failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/note_controller_test.dart`

Expected: FAIL because `saveNote` does not accept `folderId`/`contentJson` or return an ID.

- [ ] **Step 3: Implement the model fields and nullable folder copy**

Replace `lib/models/note.dart` with:

```dart
class Note {
  final String id;
  final String title;
  final String body;
  final String? folderId;
  final String? contentJson;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Note({
    required this.id,
    required this.title,
    required this.body,
    this.folderId,
    this.contentJson,
    required this.createdAt,
    required this.updatedAt,
  });

  static const _unset = Object();

  Note copyWith({
    String? id,
    String? title,
    String? body,
    Object? folderId = _unset,
    String? contentJson,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      folderId: identical(folderId, _unset)
          ? this.folderId
          : folderId as String?,
      contentJson: contentJson ?? this.contentJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
```

- [ ] **Step 4: Implement controller save and folder-delete behavior**

Change `saveNote` to return the created/updated ID and pass all fields:

```dart
Future<String?> saveNote({
  String? id,
  required String title,
  required String body,
  String? folderId,
  String? contentJson,
}) async {
  final now = DateTime.now();
  if (id == null) {
    final note = Note(
      id: _newId('note'),
      title: title,
      body: body,
      folderId: folderId,
      contentJson: contentJson,
      createdAt: now,
      updatedAt: now,
    );
    await repository.insertNote(note);
    _notes = [note, ..._notes];
    notifyListeners();
    return note.id;
  }

  final index = _notes.indexWhere((n) => n.id == id);
  if (index < 0) return null;
  final updated = _notes[index].copyWith(
    title: title,
    body: body,
    folderId: folderId,
    contentJson: contentJson,
    updatedAt: now,
  );
  await repository.updateNote(updated);
  _notes = [updated, ..._notes.where((n) => n.id != id)];
  notifyListeners();
  return updated.id;
}
```

In `deleteFolder`, before `notifyListeners()`, reset affected notes:

```dart
_notes = [
  for (final note in _notes)
    if (note.folderId == folderId) note.copyWith(folderId: null) else note,
];
```

In `InMemoryLibraryRepository.deleteFolder`, mirror the database's future SET NULL behavior:

```dart
for (var i = 0; i < notes.length; i++) {
  if (notes[i].folderId == folderId) {
    notes[i] = notes[i].copyWith(folderId: null);
  }
}
```

Update the old standalone/plain-text comments in the model, controller, and repository to describe optional folder linking and Delta JSON.

- [ ] **Step 5: Run the focused tests**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/note_controller_test.dart`

Expected: 2 tests PASS.

- [ ] **Step 6: Commit the model/controller unit**

```bash
git add lib/models/note.dart lib/controllers/library_controller.dart lib/data/library_repository.dart test/note_controller_test.dart
git commit -m "Notes: add rich content and optional folder model"
```

### Task 2: SQLite Schema v4 and Migration

**Files:**
- Modify: `lib/data/sqlite_library_repository.dart:12-16,41-56,93-101,314-355`
- Test: `test/persistence_test.dart`

**Interfaces:**
- Consumes: `Note.folderId` and `Note.contentJson` from Task 1.
- Produces: v4 columns `notes.folder_id TEXT NULL REFERENCES folders(id) ON DELETE SET NULL` and `notes.content_json TEXT NULL`.

- [ ] **Step 1: Add failing round-trip and migration tests**

Append to `test/persistence_test.dart`:

```dart
test('rich note and folder survive restart; folder delete sets null', () async {
  final repo = SqliteLibraryRepository(databaseName: dbPath);
  final now = DateTime(2026, 11, 8, 12);
  const delta = '[{"insert":"Bold","attributes":{"bold":true}},'
      '{"insert":" text\\n"}]';
  await repo.insertNote(
    Note(
      id: 'rich-note',
      title: 'Rich',
      body: 'Bold text',
      folderId: 'comp4521',
      contentJson: delta,
      createdAt: now,
      updatedAt: now,
    ),
  );
  await repo.close();

  final reopened = SqliteLibraryRepository(databaseName: dbPath);
  var note = (await reopened.loadNotes()).single;
  expect(note.folderId, 'comp4521');
  expect(note.contentJson, delta);
  expect(note.body, 'Bold text');

  await reopened.deleteFolder('comp4521');
  note = (await reopened.loadNotes()).single;
  expect(note.folderId, isNull);
  expect(note.contentJson, delta);
  await reopened.close();
});

test('v3 notes migrate to v4 without losing plain-text content', () async {
  final v3 = await databaseFactory.openDatabase(
    dbPath,
    options: OpenDatabaseOptions(
      version: 3,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE folders (id TEXT PRIMARY KEY, name TEXT NOT NULL)',
        );
        await db.execute('''
          CREATE TABLE notes (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            body TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.insert('folders', {'id': 'legacy-folder', 'name': 'Legacy'});
        await db.insert('notes', {
          'id': 'legacy-note',
          'title': 'Legacy note',
          'body': 'Preserve this text',
          'created_at': 1000,
          'updated_at': 2000,
        });
      },
    ),
  );
  await v3.close();

  final repo = SqliteLibraryRepository(databaseName: dbPath);
  final note = (await repo.loadNotes()).single;
  expect(note.title, 'Legacy note');
  expect(note.body, 'Preserve this text');
  expect(note.folderId, isNull);
  expect(note.contentJson, isNull);
  expect(note.createdAt.millisecondsSinceEpoch, 1000);
  expect(note.updatedAt.millisecondsSinceEpoch, 2000);
  await repo.close();
});
```

- [ ] **Step 2: Run the persistence tests and confirm failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/persistence_test.dart`

Expected: the two new tests FAIL because v4 columns are absent.

- [ ] **Step 3: Implement schema v4 and note mapping**

Change `version: 3` to `version: 4`. Add this after the v3 migration block:

```dart
if (oldVersion < 4) {
  await db.execute(
    'ALTER TABLE notes ADD COLUMN folder_id TEXT NULL '
    'REFERENCES folders(id) ON DELETE SET NULL',
  );
  await db.execute('ALTER TABLE notes ADD COLUMN content_json TEXT NULL');
}
```

Use this for `_notesTableSql`:

```dart
static const _notesTableSql = '''
  CREATE TABLE notes (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    body TEXT NOT NULL,
    folder_id TEXT NULL REFERENCES folders(id) ON DELETE SET NULL,
    content_json TEXT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )
''';
```

Add both fields to update, insert, and read mappings:

```dart
// updateNote's map:
'folder_id': note.folderId,
'content_json': note.contentJson,

// _noteRow:
'folder_id': note.folderId,
'content_json': note.contentJson,

// _noteFromRow's Note arguments:
folderId: row['folder_id'] as String?,
contentJson: row['content_json'] as String?,
```

Update the repository schema comment to v4 and describe the two new columns.

- [ ] **Step 4: Run all persistence and controller tests**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/persistence_test.dart test/note_controller_test.dart`

Expected: all tests PASS, including older migrations.

- [ ] **Step 5: Commit the migration**

```bash
git add lib/data/sqlite_library_repository.dart test/persistence_test.dart
git commit -m "Notes: persist rich content and folders in SQLite v4"
```

### Task 3: Dark Figma Editor and Functional Quill Toolbar

**Files:**
- Modify: `pubspec.yaml:30-43`
- Modify: `pubspec.lock` via `flutter pub get`
- Modify: `lib/main.dart:1-28`
- Modify: `lib/views/notes_screen.dart:287-415`
- Test: `test/widget_test.dart:1-8,398-452`

**Interfaces:**
- Consumes: `LibraryController.saveNote` and the `Note` fields from Tasks 1–2.
- Produces: authoring title `New study note`/`Edit study note`, `No folder` dropdown default, Quill Delta save, save-in-place status, authoring delete menu, and seven toolbar controls.

- [ ] **Step 1: Update the existing widget test for save-in-place and add the new authoring test**

Add imports:

```dart
import 'package:flutter_quill/flutter_quill.dart';
```

In the existing notes test, immediately after each Save, expect the editor to remain open. Navigate back before asserting the notes list:

```dart
await tester.tap(find.text('Save'));
await tester.pumpAndSettle();
expect(find.text('All changes saved'), findsOneWidget);
await tester.tap(find.byTooltip('Go back'));
await tester.pumpAndSettle();
```

Add this test after the existing notes flow:

```dart
testWidgets('Note editor assigns folders, formats text and re-saves one note', (
  WidgetTester tester,
) async {
  usePhoneViewport(tester);
  final library = LibraryController(repository: InMemoryLibraryRepository());
  await library.load();
  await tester.pumpWidget(MindScroll(library: library));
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
    ChangeSource.local,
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

  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
  expect(library.notes, hasLength(1));

  await tester.tap(find.byTooltip('Undo'));
  await tester.pump();
  expect(
    editor.controller.document.toDelta().toJson().first['attributes'],
    isNull,
  );
});
```

- [ ] **Step 2: Run the widget tests and confirm failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/widget_test.dart`

Expected: FAIL on missing flutter_quill import/new authoring labels and the old Save-pop behavior.

- [ ] **Step 3: Add and resolve the editor dependencies**

Add under `dependencies` in `pubspec.yaml`:

```yaml
  flutter_localizations:
    sdk: flutter
  flutter_quill: ^11.5.1
```

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter pub get`

Expected: resolution succeeds and `pubspec.lock` records flutter_quill 11.5.1 or a compatible 11.x patch/minor release. If resolution selects a newer major or fails, stop and report rather than silently switching editor libraries.

- [ ] **Step 4: Register localization delegates without changing other screens**

Add imports to `lib/main.dart`:

```dart
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
```

Add to `MaterialApp`:

```dart
localizationsDelegates: const [
  GlobalMaterialLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  FlutterQuillLocalizations.delegate,
],
```

- [ ] **Step 5: Implement the editor state, loading, save, and metadata**

Add `dart:convert` and `package:flutter_quill/flutter_quill.dart` imports to `notes_screen.dart`. Replace `_NoteEditorScreenState` fields and lifecycle with:

```dart
static const _noFolder = '__no_folder__';

late final TextEditingController _titleController =
    TextEditingController(text: widget.existing?.title ?? '');
late final QuillController _quillController = QuillController(
  document: _loadDocument(widget.existing),
  selection: const TextSelection.collapsed(offset: 0),
);
late String _folderValue = widget.existing?.folderId ?? _noFolder;
String? _savedNoteId = widget.existing?.id;
DateTime? _savedAt = widget.existing?.updatedAt;
bool _saved = false;

static Document _loadDocument(Note? note) {
  if (note == null) return Document();
  final json = note.contentJson;
  if (json != null) return Document.fromJson(jsonDecode(json) as List);
  return Document()..insert(0, note.body);
}

String get _plainBody {
  final text = _quillController.document.toPlainText();
  return text.endsWith('\n') ? text.substring(0, text.length - 1) : text;
}

int get _wordCount => RegExp(r'\S+').allMatches(_plainBody).length;

void _editingChanged() {
  if (!mounted) return;
  setState(() => _saved = false);
}

@override
void initState() {
  super.initState();
  _titleController.addListener(_editingChanged);
  _quillController.addListener(_editingChanged);
}

@override
void dispose() {
  _titleController.dispose();
  _quillController.dispose();
  super.dispose();
}

Future<void> _save() async {
  final title = _titleController.text.trim();
  final body = _plainBody;
  if (title.isEmpty && body.trim().isEmpty) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Nothing to save')));
    return;
  }
  final id = await widget.library.saveNote(
    id: _savedNoteId,
    title: title.isEmpty ? 'Untitled note' : title,
    body: body,
    folderId: _folderValue == _noFolder ? null : _folderValue,
    contentJson: jsonEncode(_quillController.document.toDelta().toJson()),
  );
  if (!mounted || id == null) return;
  final savedNote = widget.library.notes.firstWhere((note) => note.id == id);
  setState(() {
    _savedNoteId = id;
    _savedAt = savedNote.updatedAt;
    _saved = true;
  });
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Note saved')));
}

Future<void> _delete() async {
  final id = _savedNoteId;
  if (id == null) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete note?'),
      content: const Text('This cannot be undone.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  await widget.library.deleteNote(id);
  if (mounted) Navigator.pop(context);
}

String _metadataDate(BuildContext context) {
  final timestamp = _savedAt ?? DateTime.now();
  final now = DateTime.now();
  final time = TimeOfDay.fromDateTime(timestamp).format(context);
  final sameDay = timestamp.year == now.year &&
      timestamp.month == now.month &&
      timestamp.day == now.day;
  if (sameDay) return 'Today, $time';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${timestamp.day} ${months[timestamp.month - 1]}, $time';
}
```

- [ ] **Step 6: Build the dark Figma layout and toolbar**

Replace the old Scaffold build with an AppBar using back tooltip `Go back`, a two-line title, `FilledButton.icon` Save, and a PopupMenuButton with `Delete note` enabled only when `_savedNoteId != null`. Build the body with 20px horizontal padding, a folder dropdown, divider, borderless title, metadata, and expanded Quill editor:

```dart
DropdownButtonFormField<String>(
  initialValue: _folderValue,
  decoration: const InputDecoration(
    labelText: 'FOLDER',
    prefixIcon: Icon(Icons.folder_outlined),
  ),
  items: [
    const DropdownMenuItem(value: _noFolder, child: Text('No folder')),
    for (final folder in widget.library.folders)
      DropdownMenuItem(value: folder.id, child: Text(folder.name)),
  ],
  onChanged: (value) {
    if (value == null) return;
    setState(() {
      _folderValue = value;
      _saved = false;
    });
  },
),
TextField(
  controller: _titleController,
  textCapitalization: TextCapitalization.sentences,
  style: inter(
    fontSize: 30,
    height: 38 / 30,
    fontWeight: FontWeight.w700,
  ),
  decoration: const InputDecoration(
    hintText: 'Note title',
    filled: false,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    contentPadding: EdgeInsets.zero,
  ),
),
Text('${_metadataDate(context)}  •  $_wordCount words'),
Expanded(
  child: QuillEditor.basic(
    controller: _quillController,
    config: QuillEditorConfig(
      placeholder: 'Start writing…',
      expands: true,
      padding: EdgeInsets.zero,
      customStyles: DefaultStyles(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  ),
),
```

Use 28px spacing above the folder selector, 28px around the divider, 12px below the title, and 28px above the body. Keep the title/body scrollable and the toolbar clear of the keyboard via the Scaffold's normal bottom-inset handling.

Implement `_toggleFormat` and selected-state lookup:

```dart
bool _isActive(Attribute<Object?> attribute) =>
    _quillController.getSelectionStyle().attributes.containsKey(attribute.key);

void _toggleFormat(Attribute<Object?> attribute) {
  _quillController.formatSelection(
    _isActive(attribute) ? Attribute.clone(attribute, null) : attribute,
  );
}
```

Set `bottomNavigationBar` to a SafeArea-wrapped, 64px-high rounded container with border `outlineVariant`, color `surfaceContainerHigh`, 12px outer padding, and these controls in order:

```dart
_ToolbarButton(
  tooltip: 'Bold',
  active: _isActive(Attribute.bold),
  onPressed: () => _toggleFormat(Attribute.bold),
  child: const Text('B', style: TextStyle(fontWeight: FontWeight.w700)),
),
_ToolbarButton(
  tooltip: 'Italic',
  active: _isActive(Attribute.italic),
  onPressed: () => _toggleFormat(Attribute.italic),
  child: const Text('I', style: TextStyle(fontStyle: FontStyle.italic)),
),
_ToolbarButton(
  tooltip: 'Heading',
  active: _isActive(Attribute.h2),
  onPressed: () => _toggleFormat(Attribute.h2),
  child: const Text('H1', style: TextStyle(fontWeight: FontWeight.w700)),
),
_ToolbarButton(
  tooltip: 'Bullet list',
  active: _isActive(Attribute.ul),
  onPressed: () => _toggleFormat(Attribute.ul),
  child: const Icon(Icons.format_list_bulleted),
),
_ToolbarButton(
  tooltip: 'Code block',
  active: _isActive(Attribute.codeBlock),
  onPressed: () => _toggleFormat(Attribute.codeBlock),
  child: const Icon(Icons.code),
),
// Vertical divider, then controller.undo() and controller.redo().
```

Define `_ToolbarButton` as a private stateless widget with required tooltip/child/onPressed and optional active=false. Use an Expanded 40px-high InkWell, 12px radius, active `primaryContainer`/`onPrimaryContainer`, inactive `onSurfaceVariant`, and a semantic button label from the tooltip. Undo and Redo use the same widget with `Icons.undo`/`Icons.redo`.

- [ ] **Step 7: Format and run focused tests**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format lib/main.dart lib/models/note.dart lib/controllers/library_controller.dart lib/data lib/views/notes_screen.dart test
/c/Projects/flutter_sdk/flutter/bin/flutter test test/widget_test.dart test/note_controller_test.dart test/persistence_test.dart
```

Expected: all tests PASS with no rendering overflow or Quill exceptions.

- [ ] **Step 8: Run static analysis**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter analyze`

Expected: `No issues found!`. Fix only issues introduced by this feature.

- [ ] **Step 9: Commit the authoring implementation**

```bash
git add pubspec.yaml pubspec.lock lib/main.dart lib/views/notes_screen.dart test/widget_test.dart
git commit -m "Notes: match Figma authoring with rich text and folders"
```

### Task 4: Documentation and End-to-End Verification

**Files:**
- Modify: `README.md`
- Modify: `docs/progress-log.md`
- Modify: `docs/AI-HANDOFF.md`

**Interfaces:**
- Consumes: completed Tasks 1–3.
- Produces: verified feature documentation and a clean committed working tree.

- [ ] **Step 1: Verify the complete suite on the actual deliverable**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format --output=none --set-exit-if-changed lib test
/c/Projects/flutter_sdk/flutter/bin/flutter analyze
/c/Projects/flutter_sdk/flutter/bin/flutter test
```

Expected: formatting unchanged, analysis clean, and all existing plus new tests PASS. Record the actual test count.

- [ ] **Step 2: Build and install the Android profile app**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter build apk --profile --target-platform android-arm64
adb -s adb-9eb0028f-52LqU1._adb-tls-connect._tcp install -r build/app/outputs/flutter-apk/app-profile.apk
```

Expected: build succeeds and the in-place install preserves the existing v3 database. If the connected device serial differs, use the serial reported by `adb devices`.

- [ ] **Step 3: Exercise the authoring scenario on-device**

Force-stop and relaunch `com.jetalledo.mindscroll`. Open Notes, create a note, verify No folder default, choose a folder, enter title/body, apply bold and a block format, save twice, and reopen the note. Confirm no duplicate note, formatting/folder persistence, correct word count, save status, and existing data after the v3-to-v4 upgrade. Delete only test notes created during this verification. Do not change or inspect unrelated screens for redesign work.

Expected: the flow works without overflow, data loss, duplicate saves, or editor exceptions.

- [ ] **Step 4: Update project documentation to actual behavior**

In README, describe notes as optional-folder rich text with Quill Delta persistence, schema v4, save-in-place, and the actual test count. In `docs/progress-log.md`, record the redesign, dependency, migration, test, and device results. In `docs/AI-HANDOFF.md`, update the Snapshot/current focus and prepend a factual handoff entry with commands and results. Leave the archived Figma source unchanged.

- [ ] **Step 5: Review scope and commit docs**

Run:

```bash
git status --short
git diff --stat
git diff -- lib/views/dashboard.dart lib/views/folder_detail.dart lib/views/reel_quiz_feed.dart lib/views/session_summary.dart lib/views/set_editor.dart
```

Expected: no diffs in other screen files and no generated artifacts staged. Then:

```bash
git add README.md docs/progress-log.md docs/AI-HANDOFF.md docs/superpowers/plans/2026-11-08-note-authoring.md
git commit -m "Docs: rich note authoring verification and handoff"
```

Expected: code, tests, and docs committed; working tree clean unless the user has unrelated files.

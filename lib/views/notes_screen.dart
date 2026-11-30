import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../controllers/library_controller.dart';
import '../data/ai_settings_store.dart';
import '../models/note.dart';
import '../services/internet_connection.dart';
import '../services/question_generator.dart';
import '../theme/mindscroll_theme.dart';
import 'note_quiz_destination_sheet.dart';
import 'note_quiz_screen.dart';

/// Notes tab (bottom-nav index 1) — rich-text notes with optional folders.
/// Rendered as the dashboard's body, so it is NOT a Scaffold: the dashboard
/// owns the Scaffold and the bottom navigation bar.
class NotesScreen extends StatelessWidget {
  const NotesScreen({
    super.key,
    required this.library,
    required this.settingsStore,
    required this.questionGenerator,
    required this.internetConnection,
  });

  final LibraryController library;
  final AiSettingsStore settingsStore;
  final QuestionGenerator questionGenerator;
  final InternetConnectionChecker internetConnection;

  static String _formatEdited(DateTime updatedAt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(updatedAt.year, updatedAt.month, updatedAt.day);
    final daysAgo = today.difference(date).inDays;
    if (daysAgo == 0) return 'Edited today';
    if (daysAgo == 1) return 'Edited yesterday';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return 'Edited ${updatedAt.day} ${months[updatedAt.month - 1]}';
  }

  Future<void> _openEditor(BuildContext context, {Note? existing}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NoteEditorScreen(
          existing: existing,
          library: library,
          settingsStore: settingsStore,
          questionGenerator: questionGenerator,
          internetConnection: internetConnection,
        ),
      ),
    );
  }

  Future<void> _openNoteQuiz(BuildContext context, Note note) async {
    final destination = await showNoteQuizDestinationSheet(context, library);
    if (destination == null || !context.mounted) return;
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => NoteQuizScreen(
          title: note.title,
          body: note.body,
          folderId: destination.studySet?.folderId ?? destination.folderId,
          targetSet: destination.studySet,
          library: library,
          settingsStore: settingsStore,
          generator: questionGenerator,
          internetConnection: internetConnection,
        ),
      ),
    );
    if (result != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(result)));
    }
  }

  Future<void> _confirmDelete(BuildContext context, Note note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${note.title}"?'),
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
    if (confirmed == true) await library.deleteNote(note.id);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      bottom: false,
      child: AnimatedBuilder(
        animation: library,
        builder: (context, _) {
          final notes = library.notes;

          return CustomScrollView(
            slivers: [
              // Header matches the dashboard's 88px title band.
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 88,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Notes',
                        style: inter(fontSize: 22, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                sliver: SliverList.list(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${notes.length} Notes',
                            style: inter(
                              fontSize: 16,
                              height: 22 / 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _openEditor(context),
                          style: TextButton.styleFrom(
                            minimumSize: Size.zero,
                            padding: EdgeInsets.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            '+ New Note',
                            style: inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (notes.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 36,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.note_alt_outlined,
                              color: colors.primary,
                              size: 32,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No notes yet',
                              style: inter(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Jot down lecture notes here — they can become '
                              'quiz questions in a later update.',
                              textAlign: TextAlign.center,
                              style: inter(
                                color: colors.onSurfaceVariant,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 18),
                            FilledButton(
                              onPressed: () => _openEditor(context),
                              child: const Text('New Note'),
                            ),
                          ],
                        ),
                      )
                    else
                      Column(
                        children: [
                          for (
                            var index = 0;
                            index < notes.length;
                            index++
                          ) ...[
                            _NoteCard(
                              note: notes[index],
                              editedLabel: _formatEdited(
                                notes[index].updatedAt,
                              ),
                              onEdit: () =>
                                  _openEditor(context, existing: notes[index]),
                              onAddToDestination: () =>
                                  _openNoteQuiz(context, notes[index]),
                              onDelete: () =>
                                  _confirmDelete(context, notes[index]),
                            ),
                            if (index != notes.length - 1)
                              const SizedBox(height: 12),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.note,
    required this.editedLabel,
    required this.onEdit,
    required this.onAddToDestination,
    required this.onDelete,
  });

  final Note note;
  final String editedLabel;
  final VoidCallback onEdit;
  final VoidCallback onAddToDestination;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 4, 16),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: InkWell(
              onTap: onEdit,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: inter(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    note.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: inter(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    editedLabel,
                    style: inter(color: colors.onSurfaceVariant, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Note options',
            icon: Icon(
              Icons.more_vert,
              color: colors.onSurfaceVariant,
              size: 20,
            ),
            onSelected: (action) {
              if (action == 'edit') onEdit();
              if (action == 'add') onAddToDestination();
              if (action == 'delete') onDelete();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(
                value: 'add',
                child: Text('Add to study set / folder'),
              ),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}

/// Rich-text note authoring with optional folder linking.
class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({
    super.key,
    required this.existing,
    required this.library,
    required this.settingsStore,
    required this.questionGenerator,
    required this.internetConnection,
  });

  /// Null when creating a new note.
  final Note? existing;
  final LibraryController library;
  final AiSettingsStore settingsStore;
  final QuestionGenerator questionGenerator;
  final InternetConnectionChecker internetConnection;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  static const _noFolder = '__no_folder__';

  late final TextEditingController _titleController = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final QuillController _quillController = QuillController(
    document: _loadDocument(widget.existing),
    selection: const TextSelection.collapsed(offset: 0),
  );
  late final FocusNode _quillFocusNode = FocusNode();
  late final ScrollController _quillScrollController = ScrollController();
  late String _folderValue = widget.existing?.folderId ?? _noFolder;
  late String? _savedNoteId = widget.existing?.id;
  late DateTime? _savedAt = widget.existing?.updatedAt;
  late String _lastTitle = _titleController.text;
  late String _lastDocument = _documentJson;
  bool _saved = false;
  bool _saving = false;
  int _revision = 0;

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

  String get _documentJson =>
      jsonEncode(_quillController.document.toDelta().toJson());

  int get _wordCount => RegExp(r'\S+').allMatches(_plainBody).length;

  void _editingChanged() {
    if (!mounted) return;
    setState(() {
      _revision++;
      _saved = false;
    });
  }

  void _titleChanged() {
    final title = _titleController.text;
    if (title == _lastTitle) return;
    _lastTitle = title;
    _editingChanged();
  }

  void _quillChanged() {
    if (!mounted) return;
    final document = _documentJson;
    if (document == _lastDocument) {
      setState(() {});
      return;
    }
    _lastDocument = document;
    _editingChanged();
  }

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_titleChanged);
    _quillController.addListener(_quillChanged);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _quillController.dispose();
    _quillFocusNode.dispose();
    _quillScrollController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _titleController.text.trim();
    final body = _plainBody;
    if (title.isEmpty && body.trim().isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Nothing to save')));
      return;
    }
    final revision = _revision;
    setState(() => _saving = true);
    try {
      final id = await widget.library.saveNote(
        id: _savedNoteId,
        title: title.isEmpty ? 'Untitled note' : title,
        body: body,
        folderId: _folderValue == _noFolder ? null : _folderValue,
        contentJson: _documentJson,
      );
      if (!mounted || id == null) return;
      final savedNote = widget.library.notes.firstWhere(
        (note) => note.id == id,
      );
      setState(() {
        _savedNoteId = id;
        _savedAt = savedNote.updatedAt;
        _saved = revision == _revision;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Note saved')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addToDestination() async {
    if (_plainBody.trim().isEmpty && _titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Write something first')));
      return;
    }
    final destination = await showNoteQuizDestinationSheet(
      context,
      widget.library,
    );
    if (destination == null || !mounted) return;
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => NoteQuizScreen(
          title: _titleController.text.trim(),
          body: _plainBody,
          folderId: destination.studySet?.folderId ?? destination.folderId,
          targetSet: destination.studySet,
          library: widget.library,
          settingsStore: widget.settingsStore,
          generator: widget.questionGenerator,
          internetConnection: widget.internetConnection,
        ),
      ),
    );
    if (result != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(result)));
    }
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
    final sameDay =
        timestamp.year == now.year &&
        timestamp.month == now.month &&
        timestamp.day == now.day;
    if (sameDay) return 'Today, $time';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${timestamp.day} ${months[timestamp.month - 1]}, $time';
  }

  bool _isActive(Attribute<Object?> attribute) => _quillController
      .getSelectionStyle()
      .attributes
      .containsKey(attribute.key);

  void _toggleFormat(Attribute<Object?> attribute) {
    _quillController.formatSelection(
      _isActive(attribute) ? Attribute.clone(attribute, null) : attribute,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isEdit = widget.existing != null;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        leading: IconButton(
          tooltip: 'Go back',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isEdit ? 'Edit study note' : 'New study note',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: inter(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              _saved ? 'All changes saved' : 'Editing',
              style: inter(
                color: colors.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check, size: 18),
              label: const Text('Save'),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More options',
            onSelected: (action) {
              if (action == 'generate') _addToDestination();
              if (action == 'delete') _delete();
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'generate',
                enabled: _plainBody.trim().isNotEmpty,
                child: const Text('Add to study set / folder'),
              ),
              PopupMenuItem(
                value: 'delete',
                enabled: _savedNoteId != null,
                child: const Text('Delete note'),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 28),
              DropdownButtonFormField<String>(
                initialValue: _folderValue,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'FOLDER',
                  prefixIcon: Icon(Icons.folder_outlined),
                ),
                items: [
                  const DropdownMenuItem(
                    value: _noFolder,
                    child: Text('No folder'),
                  ),
                  for (final folder in widget.library.folders)
                    DropdownMenuItem(
                      value: folder.id,
                      child: Text(folder.name),
                    ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  _folderValue = value;
                  _editingChanged();
                },
              ),
              const SizedBox(height: 28),
              const Divider(height: 1),
              const SizedBox(height: 28),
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
              const SizedBox(height: 12),
              Wrap(
                children: [
                  Text(
                    _metadataDate(context),
                    style: inter(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    '  •  ',
                    style: inter(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    '$_wordCount words',
                    style: inter(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Expanded(
                child: QuillEditor.basic(
                  controller: _quillController,
                  focusNode: _quillFocusNode,
                  scrollController: _quillScrollController,
                  config: QuillEditorConfig(
                    placeholder: 'Start writing…',
                    expands: true,
                    padding: EdgeInsets.zero,
                    customStyles: DefaultStyles(color: colors.onSurfaceVariant),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            12,
            12,
            12,
            12 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                _ToolbarButton(
                  tooltip: 'Bold',
                  active: _isActive(Attribute.bold),
                  onPressed: () => _toggleFormat(Attribute.bold),
                  child: const Text(
                    'B',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                _ToolbarButton(
                  tooltip: 'Italic',
                  active: _isActive(Attribute.italic),
                  onPressed: () => _toggleFormat(Attribute.italic),
                  child: const Text(
                    'I',
                    style: TextStyle(fontStyle: FontStyle.italic),
                  ),
                ),
                _ToolbarButton(
                  tooltip: 'Heading',
                  active: _isActive(Attribute.h2),
                  onPressed: () => _toggleFormat(Attribute.h2),
                  child: const Text(
                    'H1',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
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
                Container(
                  width: 1,
                  height: 28,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  color: colors.outline,
                ),
                _ToolbarButton(
                  tooltip: 'Undo',
                  onPressed: _quillController.undo,
                  child: const Icon(Icons.undo),
                ),
                _ToolbarButton(
                  tooltip: 'Redo',
                  onPressed: _quillController.redo,
                  child: const Icon(Icons.redo),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.tooltip,
    required this.child,
    required this.onPressed,
    this.active = false,
  });

  final String tooltip;
  final Widget child;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = active
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;

    return Expanded(
      child: SizedBox(
        height: 40,
        child: Semantics(
          button: true,
          label: tooltip,
          child: Tooltip(
            message: tooltip,
            child: Material(
              color: active ? colors.primaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: onPressed,
                borderRadius: BorderRadius.circular(12),
                child: IconTheme(
                  data: IconThemeData(color: foreground, size: 20),
                  child: DefaultTextStyle(
                    style: TextStyle(color: foreground),
                    child: Center(child: child),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

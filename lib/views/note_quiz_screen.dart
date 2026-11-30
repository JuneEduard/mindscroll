import 'package:flutter/material.dart';

import '../controllers/library_controller.dart';
import '../data/ai_settings_store.dart';
import '../models/question_draft.dart';
import '../models/questions.dart';
import '../services/internet_connection.dart';
import '../services/question_generator.dart';
import '../theme/mindscroll_theme.dart';
import 'ai_settings_screen.dart';
import 'set_editor.dart';

/// Turns a note's plain text into an AI draft set using the same generation,
/// validation and review pipeline as PDF import.
class NoteQuizScreen extends StatefulWidget {
  const NoteQuizScreen({
    super.key,
    required this.title,
    required this.body,
    required this.folderId,
    required this.library,
    required this.settingsStore,
    required this.generator,
    required this.internetConnection,
    this.targetSet,
  });

  final String title;
  final String body;
  final String? folderId;
  final StudySet? targetSet;
  final LibraryController library;
  final AiSettingsStore settingsStore;
  final QuestionGenerator generator;
  final InternetConnectionChecker internetConnection;

  @override
  State<NoteQuizScreen> createState() => _NoteQuizScreenState();
}

class _NoteQuizScreenState extends State<NoteQuizScreen> {
  static const _minQuestions = 5;
  static const _maxQuestions = 20;

  late String? _folderId =
      widget.targetSet?.folderId ??
      (widget.library.folderById(widget.folderId ?? '') != null
          ? widget.folderId
          : (widget.library.folders.isEmpty
                ? null
                : widget.library.folders.first.id));
  int _count = 10;
  bool _busy = false;
  String? _error;

  bool get _hasFolders =>
      widget.targetSet != null || widget.library.folders.isNotEmpty;

  void _changeCount(int delta) {
    setState(() {
      _count = (_count + delta).clamp(_minQuestions, _maxQuestions);
      _error = null;
    });
  }

  String _nextQuestionId(Set<String> used) {
    var id = widget.library.newQuestionId();
    while (!used.add(id)) {
      id = '${widget.library.newQuestionId()}-${used.length}';
    }
    return id;
  }

  Future<void> _generate() async {
    if (_busy) return;
    final target = widget.targetSet == null
        ? null
        : widget.library.setById(widget.targetSet!.id);
    if (widget.targetSet != null && target == null) {
      setState(() => _error = 'The target study set no longer exists.');
      return;
    }
    final folderId = target?.folderId ?? _folderId;
    if (folderId == null) {
      setState(() => _error = 'Create a folder first.');
      return;
    }
    if (widget.body.trim().isEmpty && widget.title.trim().isEmpty) {
      setState(() => _error = 'Write something in the note first.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final online = await widget.internetConnection.isOnline();
      if (!mounted) return;
      if (!online) {
        setState(() {
          _busy = false;
          _error = 'Please connect to the internet.';
        });
        return;
      }
      final settings = await widget.settingsStore.load();
      if (!mounted) return;
      final validationError = settings.validationError;
      if (validationError != null) {
        setState(() {
          _busy = false;
          _error = validationError == 'Enter an API key'
              ? 'Add an API key before generating questions.'
              : 'Check AI Settings: $validationError';
        });
        return;
      }

      final drafts = await widget.generator.generate(
        settings: settings,
        text: [
          if (widget.title.trim().isNotEmpty) widget.title.trim(),
          widget.body.trim(),
        ].join('\n\n'),
        count: _count,
        existingQuestions:
            target?.questions ??
            [
              for (final set in widget.library.setsInFolder(folderId))
                ...set.questions,
            ],
      );
      if (!mounted) return;
      if (drafts.isEmpty) {
        setState(() {
          _busy = false;
          _error =
              'The AI returned no new questions. Try different note content.';
        });
        return;
      }

      final usedIds = <String>{};
      final draft = StudySet(
        id: 'draft',
        title:
            target?.title ??
            (widget.title.trim().isEmpty ? 'Note quiz' : widget.title.trim()),
        folderId: folderId,
        source: target?.source ?? StudySetSource.noteAi,
        questions: [
          for (final QuestionDraft question in drafts)
            question.toQuestion(_nextQuestionId(usedIds)),
        ],
      );
      final reviewed = await Navigator.push<StudySet>(
        context,
        MaterialPageRoute(
          builder: (_) => SetEditorScreen.draft(
            draftSet: draft,
            library: widget.library,
            saveLabel: target == null ? 'Save set' : 'Add questions',
            duplicatesRemoved: _count - drafts.length,
          ),
        ),
      );
      if (!mounted) return;
      if (reviewed == null) {
        setState(() {
          _busy = false;
          _error = 'Draft cancelled. Nothing was saved.';
        });
        return;
      }
      if (target != null) {
        await widget.library.addQuestions(target.id, reviewed.questions);
        if (!mounted) return;
        final count = reviewed.questions.length;
        Navigator.pop(
          context,
          '$count ${count == 1 ? 'question' : 'questions'} added to '
          '${target.title}',
        );
        return;
      }
      final saved = await widget.library.importStudySet(reviewed);
      if (!mounted) return;
      Navigator.pop(context, saved.title);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final canGenerate =
        !_busy &&
        _hasFolders &&
        _folderId != null &&
        (widget.body.trim().isNotEmpty || widget.title.trim().isNotEmpty);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.targetSet == null
              ? 'Generate from note'
              : 'Add questions from note',
          style: inter(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title.trim().isEmpty
                        ? 'Untitled note'
                        : widget.title,
                    style: inter(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.body.trim().isEmpty
                        ? 'This note has no body text yet.'
                        : widget.body,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: inter(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (widget.targetSet != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Adding to: ${widget.targetSet!.title}',
                  style: inter(
                    color: colors.onPrimaryContainer,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else if (!_hasFolders)
              Text(
                'Create a folder before generating questions.',
                style: inter(color: colors.error, fontSize: 13),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: _folderId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'DESTINATION FOLDER',
                  prefixIcon: Icon(Icons.folder_outlined),
                ),
                items: [
                  for (final folder in widget.library.folders)
                    DropdownMenuItem(
                      value: folder.id,
                      child: Text(folder.name),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        _folderId = value;
                        _error = null;
                      }),
              ),
            const SizedBox(height: 20),
            Text(
              'Questions',
              style: inter(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: 'Decrease question count',
                  onPressed: _busy || _count <= _minQuestions
                      ? null
                      : () => _changeCount(-1),
                  icon: const Icon(Icons.remove),
                ),
                Expanded(
                  child: Text(
                    '$_count',
                    textAlign: TextAlign.center,
                    style: inter(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Increase question count',
                  onPressed: _busy || _count >= _maxQuestions
                      ? null
                      : () => _changeCount(1),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: canGenerate ? _generate : null,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome),
              label: Text(
                _busy ? 'Generating questions…' : 'Generate questions',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: inter(color: colors.error, fontSize: 13, height: 1.4),
              ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            AiSettingsScreen(store: widget.settingsStore),
                      ),
                    ),
              child: const Text('AI Settings'),
            ),
            const SizedBox(height: 4),
            Text(
              widget.targetSet == null
                  ? 'Next: review every generated question. Nothing is saved '
                        'until you choose Save set.'
                  : 'Next: review only the new questions. Nothing is added '
                        'until you choose Add questions.',
              textAlign: TextAlign.center,
              style: inter(
                color: colors.onSurfaceVariant,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

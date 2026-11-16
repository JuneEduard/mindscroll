import 'package:flutter/material.dart';

import '../controllers/library_controller.dart';
import '../data/ai_settings_store.dart';
import '../models/question_draft.dart';
import '../models/questions.dart';
import '../services/pdf_picker.dart';
import '../services/pdf_text_service.dart';
import '../services/question_generator.dart';
import '../theme/mindscroll_theme.dart';
import 'ai_settings_screen.dart';
import 'set_editor.dart';

enum _PdfImportPhase { idle, extracting, ready, generating }

class PdfImportScreen extends StatefulWidget {
  const PdfImportScreen({
    super.key,
    required this.library,
    required this.settingsStore,
    required this.picker,
    required this.textService,
    required this.generator,
  });

  final LibraryController library;
  final AiSettingsStore settingsStore;
  final PdfPicker picker;
  final PdfTextService textService;
  final QuestionGenerator generator;

  @override
  State<PdfImportScreen> createState() => _PdfImportScreenState();
}

class _PdfImportScreenState extends State<PdfImportScreen> {
  static const _defaultTitle = 'PDF study set';

  late final _titleController = TextEditingController(text: _defaultTitle);
  late final _countController = TextEditingController(text: '10');
  late String? _selectedFolderId = widget.library.folders.isEmpty
      ? null
      : widget.library.folders.first.id;

  PickedPdf? _selectedFile;
  PreparedPdfText? _preparedText;
  _PdfImportPhase _phase = _PdfImportPhase.idle;
  bool _picking = false;
  bool _truncated = false;
  String _status = 'Select a PDF to extract its text.';
  String? _error;

  bool get _isBusy =>
      _picking ||
      _phase == _PdfImportPhase.extracting ||
      _phase == _PdfImportPhase.generating;

  int get _questionCount => int.tryParse(_countController.text) ?? 10;

  @override
  void dispose() {
    _titleController.dispose();
    _countController.dispose();
    super.dispose();
  }

  String _titleFromFilename(String filename) {
    final title = filename.replaceFirst(RegExp(r'\.pdf$'), '').trim();
    return title.isEmpty ? _defaultTitle : title;
  }

  Future<void> _selectPdf() async {
    if (_isBusy) return;
    setState(() => _picking = true);
    try {
      final picked = await widget.picker.pickPdf();
      if (!mounted) return;
      if (picked == null) {
        setState(() => _picking = false);
        return;
      }

      final previousDefaultTitle = _selectedFile == null
          ? _defaultTitle
          : _titleFromFilename(_selectedFile!.name);
      final deriveTitle =
          _titleController.text == _defaultTitle ||
          _titleController.text == previousDefaultTitle;
      setState(() {
        _picking = false;
        _selectedFile = picked;
        _preparedText = null;
        _truncated = false;
        _error = null;
        _phase = _PdfImportPhase.extracting;
        _status = 'Extracting PDF…';
        if (deriveTitle) {
          _titleController.text = _titleFromFilename(picked.name);
        }
      });

      final prepared = await widget.textService.extract(picked.path);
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
        _picking = false;
        if (_phase == _PdfImportPhase.extracting) {
          _phase = _PdfImportPhase.idle;
          _preparedText = null;
          _status = 'Extraction failed';
        }
        _error = error.toString();
      });
    }
  }

  void _changeQuestionCount(int delta) {
    final count = (_questionCount + delta).clamp(5, 20);
    setState(() => _countController.text = '$count');
  }

  String _newDraftQuestionId(Set<String> usedIds) {
    final baseId = widget.library.newQuestionId();
    var candidate = baseId;
    var suffix = 1;
    while (!usedIds.add(candidate)) {
      candidate = '$baseId-${++suffix}';
    }
    return candidate;
  }

  Future<void> _generateQuestions() async {
    final prepared = _preparedText;
    final folderId = _selectedFolderId;
    if (_isBusy || prepared == null || folderId == null) return;

    final title = _titleController.text.trim();
    final count = int.tryParse(_countController.text);
    if (title.isEmpty) {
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

    final questionIds = <String>{};
    final draft = StudySet(
      id: 'draft',
      title: title,
      folderId: folderId,
      source: StudySetSource.pdfAi,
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
        builder: (_) =>
            SetEditorScreen.draft(draftSet: draft, library: widget.library),
      ),
    );
    if (!mounted) return;
    if (reviewed == null) {
      setState(() => _status = 'Draft cancelled. No study set was saved.');
      return;
    }

    setState(() {
      _phase = _PdfImportPhase.generating;
      _status = 'Saving study set…';
    });
    try {
      final saved = await widget.library.importStudySet(reviewed);
      if (!mounted) return;
      Navigator.pop(context, saved.title);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _PdfImportPhase.ready;
        _status = 'Could not save study set';
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final folders = widget.library.folders;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: _isBusy ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(
          'Import PDF',
          style: inter(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: _isBusy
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
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PDF document',
                      style: inter(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _selectedFile?.name ?? 'No PDF selected',
                      style: inter(
                        color: colors.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _isBusy ? null : _selectPdf,
                      icon: const Icon(Icons.upload_file_outlined),
                      label: const Text('Select PDF'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _titleController,
              enabled: !_isBusy,
              decoration: const InputDecoration(labelText: 'Study set title'),
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              initialValue: _selectedFolderId,
              decoration: const InputDecoration(
                labelText: 'Destination folder',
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
            const SizedBox(height: 20),
            Text(
              'Question count',
              style: inter(
                color: colors.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton(
                  tooltip: 'Decrease question count',
                  onPressed: !_isBusy && _questionCount > 5
                      ? () => _changeQuestionCount(-1)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                SizedBox(
                  width: 88,
                  child: TextField(
                    controller: _countController,
                    enabled: !_isBusy,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(labelText: 'Questions'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                IconButton(
                  tooltip: 'Increase question count',
                  onPressed: !_isBusy && _questionCount < 20
                      ? () => _changeQuestionCount(1)
                      : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                if (_isBusy) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    _status,
                    style: inter(color: colors.onSurfaceVariant, fontSize: 13),
                  ),
                ),
              ],
            ),
            if (_truncated) ...[
              const SizedBox(height: 8),
              Text(
                'Only the first part of the document will be used.',
                style: inter(color: colors.onSurfaceVariant, fontSize: 12),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: inter(color: colors.error, fontSize: 13, height: 1.4),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed:
                  !_isBusy && _preparedText != null && _selectedFolderId != null
                  ? _generateQuestions
                  : null,
              child: const Text('Generate questions'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

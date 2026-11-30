import 'package:flutter/material.dart';

import '../controllers/library_controller.dart';
import '../data/ai_settings_store.dart';
import '../models/question_draft.dart';
import '../models/questions.dart';
import '../services/internet_connection.dart';
import '../services/pdf_picker.dart';
import '../services/pdf_text_service.dart';
import '../services/question_generator.dart';
import '../theme/mindscroll_theme.dart';
import 'ai_settings_screen.dart';
import 'set_editor.dart';

enum _PdfImportPhase { idle, extracting, ready, generating }

enum PdfImportMode { newSet, existingSet }

class PdfImportScreen extends StatefulWidget {
  const PdfImportScreen({
    super.key,
    required this.library,
    required this.settingsStore,
    required this.picker,
    required this.textService,
    required this.generator,
    required this.internetConnection,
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
    required this.internetConnection,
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
  final InternetConnectionChecker internetConnection;
  final PdfImportMode mode;
  final String? existingSetId;
  final String? existingSetTitle;

  @override
  State<PdfImportScreen> createState() => _PdfImportScreenState();
}

class _PdfImportScreenState extends State<PdfImportScreen> {
  static const _defaultTitle = 'PDF study set';
  static const _successColor = Color(0xFF4CAF50);
  static const _warningColor = Color(0xFFE7CA8E);
  static const _readyStatus = 'PDF text ready';
  static const _offlineStatus = 'Please connect to the internet';

  late final _titleController = TextEditingController(text: _defaultTitle);
  late final _countController = TextEditingController(text: '10');
  late String? _selectedFolderId = widget.library.folders.isEmpty
      ? null
      : widget.library.folders.first.id;

  List<PickedPdf> _selectedFiles = const [];
  final _preparedByPath = <String, PreparedPdfText>{};
  PreparedPdfText? _preparedText;
  StudySet? _pendingReview;
  _PdfImportPhase _phase = _PdfImportPhase.idle;
  bool _picking = false;
  bool _saving = false;
  bool _truncated = false;
  int _connectionCheckId = 0;
  String _status = 'Select 1–10 PDFs to extract their text.';
  String? _error;

  bool get _isExisting => widget.mode == PdfImportMode.existingSet;
  bool get _isBusy =>
      _picking ||
      _saving ||
      _phase == _PdfImportPhase.extracting ||
      _phase == _PdfImportPhase.generating;

  int get _questionCount => int.tryParse(_countController.text) ?? 10;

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
    await _applyPreparedDocuments(files);
  }

  Future<void> _applyPreparedDocuments(List<PickedPdf> files) async {
    if (!mounted) return;
    final checkId = ++_connectionCheckId;
    late final PreparedPdfText prepared;
    try {
      prepared = prepareCombinedPdfText([
        for (final file in files)
          PreparedPdfDocument(
            file: file,
            prepared: _preparedByPath[file.path]!,
          ),
      ]);
    } catch (error) {
      setState(() {
        _phase = _PdfImportPhase.idle;
        _preparedText = null;
        _status = 'Extraction failed';
        _error = error.toString();
      });
      return;
    }

    setState(() {
      _preparedText = prepared;
      _truncated = prepared.truncated;
      _phase = _PdfImportPhase.extracting;
      _status = 'Checking connection…';
      _error = null;
    });

    bool online;
    try {
      online = await widget.internetConnection.isOnline();
    } catch (_) {
      online = false;
    }
    if (!mounted || checkId != _connectionCheckId) return;
    setState(() {
      _phase = _PdfImportPhase.ready;
      _status = online ? _readyStatus : _offlineStatus;
    });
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
      await _applyPreparedDocuments(remaining);
      return;
    }

    setState(() => _phase = _PdfImportPhase.extracting);
    await _extractSelection(remaining);
  }

  void _changeQuestionCount(int delta) {
    final count = (_questionCount + delta).clamp(5, _maxQuestions);
    setState(() {
      _countController.text = '$count';
      _limitNotice = null;
    });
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
    if (_isBusy || prepared == null) return;
    final target = _isExisting
        ? widget.library.setById(widget.existingSetId!)
        : null;
    if (_isExisting && target == null) {
      setState(
        () => _error =
            'The target study set no longer exists. Nothing was added.',
      );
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
    if (count == null || count < 5 || count > _maxQuestions) {
      setState(() => _error = 'Choose between 5 and $_maxQuestions questions');
      return;
    }

    // Re-check every time: the device can lose connectivity after the PDF was
    // extracted, and we should not wait for the AI request to time out.
    setState(() {
      _phase = _PdfImportPhase.generating;
      _status = 'Checking connection…';
      _error = null;
    });
    bool online;
    try {
      online = await widget.internetConnection.isOnline();
    } catch (_) {
      online = false;
    }
    if (!mounted) return;
    if (!online) {
      setState(() {
        _phase = _PdfImportPhase.ready;
        _status = _offlineStatus;
        _error = null;
      });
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
        existingQuestions: target?.questions ?? const [],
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
          duplicatesRemoved: duplicatesRemoved,
        ),
      ),
    );
    if (!mounted) return;
    if (reviewed == null) {
      setState(
        () => _status = _isExisting
            ? 'Draft cancelled. No questions were added.'
            : 'Draft cancelled. No study set was saved.',
      );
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
        _status = _isExisting
            ? 'Could not add questions'
            : 'Could not save study set';
        _error = 'Your reviewed draft is still here. Choose Retry save to try again.';
      });
    }
  }

  Future<void> _retrySave() async {
    final reviewed = _pendingReview;
    if (reviewed != null && !_isBusy) await _saveReviewedDraft(reviewed);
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
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceContainer,
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selectedFiles.isEmpty
                        ? 'No PDFs selected'
                        : '${_selectedFiles.length} PDF'
                              '${_selectedFiles.length == 1 ? '' : 's'} '
                              'selected',
                    style: inter(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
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
                            width: 48,
                            height: 48,
                            child: IconButton(
                              tooltip: 'Remove ${file.name}',
                              onPressed: _isBusy
                                  ? null
                                  : () => _removePdf(file),
                              padding: EdgeInsets.zero,
                              iconSize: 14,
                              constraints: const BoxConstraints.tightFor(
                                width: 48,
                                height: 48,
                              ),
                              icon: const Icon(Icons.close),
                            ),
                          ),
                        ],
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
                ],
              ),
            ),
            if (_isExisting)
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 12),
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
                    DropdownMenuItem(
                      value: folder.id,
                      child: Text(folder.name),
                    ),
                ],
                onChanged: _isBusy
                    ? null
                    : (folderId) =>
                          setState(() => _selectedFolderId = folderId),
              ),
              if (folders.isEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Create a folder first',
                  style: inter(color: colors.error, fontSize: 12),
                ),
              ],
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Questions',
                        style: inter(fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                      Text(
                        _selectedFiles.isEmpty
                            ? '5–20 questions'
                            : '5–$_maxQuestions total · 20 per PDF',
                        style: inter(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      _StepButton(
                        label: '−',
                        tooltip: 'Decrease question count',
                        onPressed: !_isBusy && _questionCount > 5
                            ? () => _changeQuestionCount(-1)
                            : null,
                      ),
                      SizedBox(
                        width: 50,
                        child: TextField(
                          controller: _countController,
                          enabled: !_isBusy,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: inter(
                            fontSize: 18,
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: const InputDecoration(
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            isDense: true,
                          ),
                          onChanged: (_) => setState(() => _limitNotice = null),
                        ),
                      ),
                      _StepButton(
                        label: '+',
                        tooltip: 'Increase question count',
                        onPressed: !_isBusy && _questionCount < _maxQuestions
                            ? () => _changeQuestionCount(1)
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_limitNotice != null) ...[
              const SizedBox(height: 8),
              Text(
                _limitNotice!,
                style: inter(color: _warningColor, fontSize: 12, height: 1.4),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                if (_isBusy)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (_status == _readyStatus)
                  const Icon(
                    Icons.check_circle_outline,
                    color: _successColor,
                    size: 16,
                  )
                else if (_status == _offlineStatus)
                  const Icon(
                    Icons.wifi_off_rounded,
                    color: _warningColor,
                    size: 16,
                  ),
                if (_isBusy ||
                    _status == _readyStatus ||
                    _status == _offlineStatus)
                  const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _status,
                    style: inter(
                      color: _status == _readyStatus
                          ? _successColor
                          : _status == _offlineStatus
                          ? _warningColor
                          : colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            if (_truncated) ...[
              const SizedBox(height: 8),
              Text(
                'Only the first part of the combined documents '
                '(60,000 characters total) will be used. Per-file limits may '
                'also apply. Choose shorter PDFs for full coverage.',
                style: inter(color: _warningColor, fontSize: 12, height: 1.4),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: inter(color: colors.error, fontSize: 13, height: 1.4),
              ),
            ],
            const SizedBox(height: 10),
            FilledButton(
              onPressed:
                  !_isBusy &&
                      _preparedText != null &&
                      (_isExisting || _selectedFolderId != null)
                  ? _generateQuestions
                  : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Generate questions'),
            ),
            if (_pendingReview != null && !_isBusy)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(
                  onPressed: _retrySave,
                  child: const Text('Retry save'),
                ),
              ),
            SizedBox(
              height: 48,
              child: TextButton(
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
            ),
            Text(
              _isExisting
                  ? 'Next: review only the new questions. Nothing is added '
                        'until you choose Add questions.'
                  : 'Next: review MCQ and True/False drafts. Nothing is saved '
                        'until you choose Save set.',
              style: inter(
                color: colors.onSurfaceVariant,
                fontSize: 12,
                height: 1.42,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _FormLabel extends StatelessWidget {
  const _FormLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: inter(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 50,
    height: 48,
    child: Tooltip(
      message: tooltip,
      child: TextButton(
        onPressed: onPressed,
        child: Text(label, style: inter(fontSize: 18)),
      ),
    ),
  );
}

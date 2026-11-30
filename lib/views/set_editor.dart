import 'package:flutter/material.dart';

import '../controllers/library_controller.dart';
import '../data/ai_settings_store.dart';
import '../models/note.dart';
import '../models/questions.dart';
import '../services/internet_connection.dart';
import '../services/pdf_picker.dart';
import '../services/pdf_text_service.dart';
import '../services/question_generator.dart';
import '../theme/mindscroll_theme.dart';
import 'math_text.dart';
import 'note_quiz_screen.dart';
import 'pdf_import_screen.dart';

enum _AddQuestionChoice { manual, pdf, note }

/// Question editor for manual sets and isolated AI draft review. Manual edits
/// write through to [LibraryController]; draft edits remain local until Save.
class SetEditorScreen extends StatefulWidget {
  const SetEditorScreen({
    Key? key,
    required String setId,
    required LibraryController library,
    required AiSettingsStore settingsStore,
    required PdfPicker pdfPicker,
    required PdfTextService pdfTextService,
    required QuestionGenerator questionGenerator,
    required InternetConnectionChecker internetConnection,
  }) : this._(
         key: key,
         setId: setId,
         library: library,
         settingsStore: settingsStore,
         pdfPicker: pdfPicker,
         pdfTextService: pdfTextService,
         questionGenerator: questionGenerator,
         internetConnection: internetConnection,
       );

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

  const SetEditorScreen._({
    super.key,
    this.setId,
    this.draftSet,
    required this.library,
    this.settingsStore,
    this.pdfPicker,
    this.pdfTextService,
    this.questionGenerator,
    this.internetConnection,
    this.saveLabel = 'Save set',
    this.duplicatesRemoved = 0,
  });

  final String? setId;
  final StudySet? draftSet;
  final LibraryController library;
  final AiSettingsStore? settingsStore;
  final PdfPicker? pdfPicker;
  final PdfTextService? pdfTextService;
  final QuestionGenerator? questionGenerator;
  final InternetConnectionChecker? internetConnection;
  final String saveLabel;
  final int duplicatesRemoved;

  @override
  State<SetEditorScreen> createState() => _SetEditorScreenState();
}

class _SetEditorScreenState extends State<SetEditorScreen> {
  late StudySet _draft = widget.draftSet!.copyWith(
    questions: List.of(widget.draftSet!.questions),
  );
  bool _dirty = false;

  bool get _isDraft => widget.draftSet != null;

  void _showMessage(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(milliseconds: 2400),
        ),
      );
  }

  Future<void> _openQuestionForm(
    BuildContext context, {
    Question? existing,
  }) async {
    final question = await Navigator.push<Question>(
      context,
      MaterialPageRoute(
        builder: (_) => QuestionEditScreen(
          existing: existing,
          newId: widget.library.newQuestionId,
        ),
      ),
    );
    if (question == null || !mounted) return;
    if (_isDraft) {
      setState(() {
        final questions = List.of(_draft.questions);
        final index = questions.indexWhere((q) => q.id == question.id);
        if (index < 0) {
          questions.add(question);
        } else {
          questions[index] = question;
        }
        _draft = _draft.copyWith(questions: questions);
        _dirty = true;
      });
    } else {
      await widget.library.saveQuestion(widget.setId!, question);
    }
    if (mounted) {
      _showMessage(
        this.context,
        existing == null ? 'Question added' : 'Question saved',
      );
    }
  }

  Future<Note?> _pickNote(BuildContext context) async {
    if (widget.library.notes.isEmpty) {
      _showMessage(context, 'No notes yet — create one first');
      return null;
    }
    return showModalBottomSheet<Note>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            children: [
              Text(
                'Choose a note',
                style: inter(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (final note in widget.library.notes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.sticky_note_2_outlined),
                  title: Text(note.title),
                  subtitle: Text(
                    note.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop(context, note),
                ),
            ],
          ),
        ),
      ),
    );
  }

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
            ListTile(
              leading: const Icon(Icons.sticky_note_2_outlined),
              title: const Text('Generate from note'),
              subtitle: const Text(
                'Turn one of your notes into reviewed questions',
              ),
              onTap: () => Navigator.pop(context, _AddQuestionChoice.note),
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
    if (choice == _AddQuestionChoice.note) {
      final note = await _pickNote(context);
      if (note == null || !mounted) return;
      final result = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => NoteQuizScreen(
            title: note.title,
            body: note.body,
            folderId: set.folderId,
            targetSet: set,
            library: widget.library,
            settingsStore: widget.settingsStore!,
            generator: widget.questionGenerator!,
            internetConnection: widget.internetConnection!,
          ),
        ),
      );
      if (result != null && mounted) _showMessage(context, result);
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
          internetConnection: widget.internetConnection!,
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

  Future<void> _confirmDelete(BuildContext context, Question question) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete question?'),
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
    if (confirmed != true || !mounted) return;
    if (_isDraft) {
      setState(() {
        _draft = _draft.copyWith(
          questions: _draft.questions
              .where((q) => q.id != question.id)
              .toList(),
        );
        _dirty = true;
      });
    } else {
      await widget.library.deleteQuestion(widget.setId!, question.id);
    }
    if (mounted) _showMessage(this.context, 'Question deleted');
  }

  Future<void> _confirmDiscard(bool didPop) async {
    if (didPop || !_isDraft || !_dirty) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard draft changes?'),
        content: const Text('Your review changes will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.library,
      builder: (context, _) {
        final set = _isDraft ? _draft : widget.library.setById(widget.setId!);
        if (set == null) {
          // The set was deleted elsewhere — nothing to edit.
          return const Scaffold(body: Center(child: Text('Set not found')));
        }
        final questions = set.questions;
        final matchingFolders = widget.library.folders.where(
          (folder) => folder.id == set.folderId,
        );

        return PopScope(
          canPop: !_isDraft || !_dirty,
          onPopInvokedWithResult: (didPop, result) => _confirmDiscard(didPop),
          child: Scaffold(
            appBar: AppBar(
              leading: IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back),
              ),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isDraft ? 'Review questions' : set.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: inter(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  if (_isDraft)
                    Text(
                      'AI draft',
                      style: inter(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
              actions: [
                if (_isDraft)
                  TextButton(
                    onPressed: questions.isEmpty
                        ? null
                        : () => Navigator.pop(context, _draft),
                    child: Text(
                      widget.saveLabel,
                      style: inter(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
            body: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  if (_isDraft) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'AI-generated draft · Unsaved',
                            style: inter(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onTertiaryContainer,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.saveLabel == 'Add questions'
                                ? 'Review every answer. Add questions appends only these new questions.'
                                : 'Review every answer. Save set creates the study set once.',
                            style: inter(fontSize: 12, height: 1.4),
                          ),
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
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      set.title,
                      style: inter(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      matchingFolders.isEmpty
                          ? 'No destination folder'
                          : matchingFolders.first.name,
                      style: inter(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${questions.length} Questions',
                          style: inter(
                            fontSize: 16,
                            height: 22 / 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (!_isDraft)
                        TextButton(
                          onPressed: _openAddChoice,
                          style: TextButton.styleFrom(
                            minimumSize: Size.zero,
                            padding: EdgeInsets.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            '+ Add Question',
                            style: inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (questions.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 36,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.quiz_outlined,
                            color: Theme.of(context).colorScheme.primary,
                            size: 32,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No questions yet',
                            style: inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _isDraft
                                ? 'At least one question is required before saving.'
                                : 'Add your first question to make this set playable.',
                            textAlign: TextAlign.center,
                            style: inter(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 12,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (
                          var index = 0;
                          index < questions.length;
                          index++
                        ) ...[
                          _QuestionTile(
                            number: index + 1,
                            question: questions[index],
                            draft: _isDraft,
                            onEdit: () => _openQuestionForm(
                              context,
                              existing: questions[index],
                            ),
                            onDelete: () =>
                                _confirmDelete(context, questions[index]),
                          ),
                          if (index != questions.length - 1)
                            const SizedBox(height: 12),
                        ],
                      ],
                    ),
                  if (_isDraft) ...[
                    if (questions.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Scroll to review all ${questions.length} questions',
                        style: inter(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => _openQuestionForm(context),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('+ Add Question'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuestionTile extends StatelessWidget {
  const _QuestionTile({
    required this.number,
    required this.question,
    required this.draft,
    required this.onEdit,
    required this.onDelete,
  });

  static const _correctColor = Color(0xFFA5D6AE);

  final int number;
  final Question question;
  final bool draft;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final correctAnswer = question.options[question.correctIndex];
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          draft
              ? '${number.toString().padLeft(2, '0')} · '
                    '${question.type == QuestionType.trueFalse ? 'T/F' : 'MCQ'}'
              : 'Q$number · ${question.category}'
                    '${question.type == QuestionType.trueFalse ? ' · T/F' : ''}',
          style: inter(
            color: draft ? colors.primary : colors.onSurfaceVariant,
            fontSize: draft ? 12 : 11,
            fontWeight: draft ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        MathText(
          question.prompt,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: inter(fontSize: 14, height: 1.42, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        MathText(
          draft
              ? question.type == QuestionType.trueFalse
                    ? 'Correct: $correctAnswer'
                    : 'Correct: ${String.fromCharCode(65 + question.correctIndex)} · $correctAnswer'
              : question.type == QuestionType.trueFalse
              ? 'Answer: $correctAnswer'
              : 'Answer: ${String.fromCharCode(65 + question.correctIndex)}',
          style: inter(
            color: draft ? _correctColor : colors.primary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );

    return Container(
      padding: draft
          ? const EdgeInsets.all(12)
          : const EdgeInsets.fromLTRB(16, 14, 4, 14),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: draft
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                details,
                Row(
                  children: [
                    SizedBox(
                      width: 88,
                      height: 48,
                      child: Tooltip(
                        message: 'Edit question',
                        child: TextButton(
                          onPressed: onEdit,
                          child: const Text('Edit'),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 88,
                      height: 48,
                      child: Tooltip(
                        message: 'Delete question',
                        child: TextButton(
                          onPressed: onDelete,
                          style: TextButton.styleFrom(
                            foregroundColor: colors.error,
                          ),
                          child: const Text('Delete'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: details),
                IconButton(
                  tooltip: 'Edit question',
                  onPressed: onEdit,
                  icon: Icon(
                    Icons.edit_outlined,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete question',
                  onPressed: onDelete,
                  icon: Icon(Icons.delete_outline, color: colors.error),
                ),
              ],
            ),
    );
  }
}

/// Add/edit form for a single question. Owns its TextEditingControllers
/// (dispose-in-own-dispose pattern, like CreateSheet) and pops with the
/// saved [Question], or null when cancelled.
class QuestionEditScreen extends StatefulWidget {
  const QuestionEditScreen({
    super.key,
    required this.existing,
    required this.newId,
  });

  /// Null when adding a new question.
  final Question? existing;

  /// Id factory for new questions (supplied by LibraryController).
  final String Function() newId;

  @override
  State<QuestionEditScreen> createState() => _QuestionEditScreenState();
}

class _QuestionEditScreenState extends State<QuestionEditScreen> {
  late final _categoryController = TextEditingController(
    text: widget.existing?.category ?? '',
  );
  late final _promptController = TextEditingController(
    text: widget.existing?.prompt ?? '',
  );
  late final List<TextEditingController> _optionControllers = [
    for (var i = 0; i < 4; i++)
      TextEditingController(
        // T/F questions only have 2 options — leave C/D empty.
        text: (widget.existing != null && widget.existing!.options.length > i)
            ? widget.existing!.options[i]
            : '',
      ),
  ];
  late final _explanationController = TextEditingController(
    text: widget.existing?.explanation ?? '',
  );
  late int _correctIndex = widget.existing?.correctIndex ?? 0;
  late QuestionType _type = widget.existing?.type ?? QuestionType.mcq;

  @override
  void dispose() {
    _categoryController.dispose();
    _promptController.dispose();
    for (final controller in _optionControllers) {
      controller.dispose();
    }
    _explanationController.dispose();
    super.dispose();
  }

  void _save() {
    final isTrueFalse = _type == QuestionType.trueFalse;
    final prompt = _promptController.text.trim();
    final options = isTrueFalse
        ? const ['True', 'False']
        : [for (final c in _optionControllers) c.text.trim()];
    if (prompt.isEmpty || (!isTrueFalse && options.any((o) => o.isEmpty))) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              isTrueFalse
                  ? 'Fill in the question'
                  : 'Fill in the question and all four options',
            ),
          ),
        );
      return;
    }

    Navigator.pop(
      context,
      Question(
        id: widget.existing?.id ?? widget.newId(),
        category: _categoryController.text.trim().isEmpty
            ? 'General'
            : _categoryController.text.trim(),
        prompt: prompt,
        type: _type,
        options: options,
        correctIndex: _correctIndex,
        explanation: _explanationController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isEdit = widget.existing != null;

    InputDecoration decoration(String hint) => InputDecoration(hintText: hint);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Cancel',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close),
        ),
        title: Text(
          isEdit ? 'Edit Question' : 'Add Question',
          style: inter(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: _save,
            child: Text(
              'Save',
              style: inter(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _FieldLabel('Question type'),
            SegmentedButton<QuestionType>(
              segments: const [
                ButtonSegment(
                  value: QuestionType.mcq,
                  label: Text('Multiple choice'),
                ),
                ButtonSegment(
                  value: QuestionType.trueFalse,
                  label: Text('True or false'),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (selection) => setState(() {
                _type = selection.first;
                // T/F only has indices 0/1 — reset an out-of-range MCQ pick.
                if (_type == QuestionType.trueFalse && _correctIndex > 1) {
                  _correctIndex = 0;
                }
              }),
            ),
            const SizedBox(height: 20),
            _FieldLabel('Category (optional)'),
            TextField(
              controller: _categoryController,
              textCapitalization: TextCapitalization.words,
              decoration: decoration('e.g. Flutter'),
            ),
            const SizedBox(height: 20),
            _FieldLabel('Question'),
            TextField(
              controller: _promptController,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: decoration('What do you want to ask?'),
            ),
            const SizedBox(height: 20),
            if (_type == QuestionType.mcq) ...[
              _FieldLabel('Options'),
              for (var i = 0; i < 4; i++) ...[
                TextField(
                  controller: _optionControllers[i],
                  textCapitalization: TextCapitalization.sentences,
                  decoration: decoration(
                    'Option ${String.fromCharCode(65 + i)}',
                  ),
                ),
                if (i != 3) const SizedBox(height: 10),
              ],
              const SizedBox(height: 20),
            ],
            _FieldLabel('Correct answer'),
            SegmentedButton<int>(
              segments: _type == QuestionType.trueFalse
                  ? const [
                      ButtonSegment(value: 0, label: Text('True')),
                      ButtonSegment(value: 1, label: Text('False')),
                    ]
                  : [
                      for (var i = 0; i < 4; i++)
                        ButtonSegment(value: i, label: Text('ABCDEFGH'[i])),
                    ],
              selected: {_correctIndex},
              onSelectionChanged: (selection) =>
                  setState(() => _correctIndex = selection.first),
            ),
            const SizedBox(height: 20),
            _FieldLabel('Explanation (optional)'),
            TextField(
              controller: _explanationController,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: decoration('Why is this the answer?'),
            ),
            const SizedBox(height: 8),
            Text(
              'The explanation appears after answering in the reel feed.',
              style: inter(
                color: colors.onSurfaceVariant,
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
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
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/library_controller.dart';
import '../controllers/streak_controller.dart';
import '../data/ai_settings_store.dart';
import '../models/questions.dart';
import '../services/feedback_sounds.dart';
import '../services/internet_connection.dart';
import '../services/pdf_picker.dart';
import '../services/pdf_text_service.dart';
import '../services/question_generator.dart';
import '../theme/mindscroll_theme.dart';
import 'create_sheet.dart';
import 'reel_quiz_feed.dart';
import 'set_editor.dart';
import 'study_set_card.dart';

/// Folder detail screen (from the Figma v2 prototype): header card with
/// folder metrics, the study sets inside the folder, and an empty state.
///
/// Content comes live from [LibraryController] — folder/set metrics refresh
/// on every mutation, here and on the dashboard behind it.
class FolderDetailScreen extends StatefulWidget {
  const FolderDetailScreen({
    super.key,
    required this.folderId,
    required this.library,
    required this.streak,
    required this.settingsStore,
    required this.pdfPicker,
    required this.pdfTextService,
    required this.questionGenerator,
    required this.internetConnection,
    required this.feedbackSounds,
  });

  final String folderId;
  final LibraryController library;
  final StreakController streak;
  final AiSettingsStore settingsStore;
  final PdfPicker pdfPicker;
  final PdfTextService pdfTextService;
  final QuestionGenerator questionGenerator;
  final InternetConnectionChecker internetConnection;
  final FeedbackSounds feedbackSounds;

  @override
  State<FolderDetailScreen> createState() => _FolderDetailScreenState();
}

class _FolderDetailScreenState extends State<FolderDetailScreen> {
  LibraryController get _library => widget.library;

  void _showMessage(String message) {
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

  Future<void> _createStudySet() async {
    final title = await CreateSheet.show(context, isFolder: false);
    if (title == null || title.trim().isEmpty || !mounted) return;

    await _library.createStudySet(
      title: title.trim(),
      folderId: widget.folderId,
    );
    if (mounted) _showMessage('Study set created');
  }

  // ---- Folder options (Sprint 2): rename / delete ----
  Future<void> _showFolderOptions() async {
    final folder = _library.folderById(widget.folderId);
    if (folder == null) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Rename folder'),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Delete folder',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;

    if (action == 'rename') {
      final name = await CreateSheet.show(
        context,
        isFolder: true,
        initialValue: folder.name,
      );
      if (name == null || name.trim().isEmpty || !mounted) return;
      await _library.renameFolder(folder.id, name.trim());
      if (mounted) _showMessage('Folder renamed');
    } else {
      final setCount = _library.setsInFolder(folder.id).length;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Delete "${folder.name}"?'),
          content: Text(
            setCount == 0
                ? 'This folder is empty.'
                : 'This also deletes the $setCount study sets inside it and their questions.',
          ),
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
      await _library.deleteFolder(folder.id);
      // The folder is gone — return to the dashboard.
      if (mounted) Navigator.of(context).pop();
    }
  }

  // ---- Study set edit / delete (Sprint 2) ----
  Future<void> _onSetAction(StudySet studySet, StudySetAction action) async {
    switch (action) {
      case StudySetAction.rename:
        final title = await CreateSheet.show(
          context,
          isFolder: false,
          initialValue: studySet.title,
        );
        if (title == null || title.trim().isEmpty || !mounted) return;
        await _library.renameStudySet(studySet.id, title.trim());
        if (mounted) _showMessage('Study set renamed');
      case StudySetAction.editQuestions:
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SetEditorScreen(
              setId: studySet.id,
              library: _library,
              settingsStore: widget.settingsStore,
              pdfPicker: widget.pdfPicker,
              pdfTextService: widget.pdfTextService,
              questionGenerator: widget.questionGenerator,
              internetConnection: widget.internetConnection,
            ),
          ),
        );
      case StudySetAction.delete:
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Delete "${studySet.title}"?'),
            content: Text(
              'The set and its ${studySet.questions.length} questions will be permanently deleted.',
            ),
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
        await _library.deleteStudySet(studySet.id);
        if (mounted) _showMessage('Study set deleted');
    }
  }

  // ---- Start quiz (Sprint 1 functionality, not in the Figma mock) ----
  void _startQuiz(StudySet studySet) {
    if (studySet.questions.isEmpty) {
      _showMessage('No questions yet — add some via Edit questions');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReelQuizFeed(
          studySet: studySet,
          feedbackSounds: widget.feedbackSounds,
          onAnswered: (question, correct) =>
              unawaited(_library.recordQuestionAttempt(question.id, correct)),
          onCompleted: () {
            unawaited(_library.markReviewed(studySet.id));
            unawaited(widget.streak.recordSessionCompleted());
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _library,
      builder: (context, _) {
        final folder = _library.folderById(widget.folderId);
        if (folder == null) {
          // Folder was deleted — this screen pops itself right after delete,
          // so this is just a guard against a stale frame.
          return const Scaffold(body: SizedBox.shrink());
        }
        final sets = _library.setsInFolder(folder.id);
        final totalQuestions = sets.fold(
          0,
          (sum, s) => sum + s.questions.length,
        );

        return Scaffold(
          // See dashboard.dart — avoid per-frame relayout when the keyboard
          // opens for the create sheet.
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
            // Colors come from the theme's appBarTheme
            // (surfaceContainerLowest / onSurface, no surface tint).
            leading: IconButton(
              tooltip: 'Back',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back),
            ),
            title: Text(
              'Folder',
              style: inter(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            actions: [
              IconButton(
                tooltip: 'Folder options',
                onPressed: _showFolderOptions,
                icon: const Icon(Icons.more_horiz),
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                // ---- Folder header card ----
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text('📁', style: TextStyle(fontSize: 22)),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        folder.name,
                        style: inter(
                          fontSize: 22,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _FolderMetric(
                              label: 'Study sets',
                              value: '${sets.length}',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _FolderMetric(
                              label: 'Questions',
                              value: '$totalQuestions',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                // ---- Study sets in this folder ----
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Study Sets',
                        style: inter(
                          fontSize: 16,
                          height: 22 / 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    // primary foreground comes from the theme's
                    // textButtonTheme.
                    TextButton(
                      onPressed: _createStudySet,
                      style: TextButton.styleFrom(
                        minimumSize: Size.zero,
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        '+ Create Study Set',
                        style: inter(fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (sets.isEmpty)
                  _EmptyFolderState(onCreatePressed: _createStudySet)
                else
                  Column(
                    children: [
                      for (var index = 0; index < sets.length; index++) ...[
                        StudySetCard(
                          studySet: sets[index],
                          mastery: _library.masteryForSet(sets[index]),
                          onStart: () => _startQuiz(sets[index]),
                          onAction: (action) =>
                              _onSetAction(sets[index], action),
                        ),
                        if (index != sets.length - 1)
                          const SizedBox(height: 12),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FolderMetric extends StatelessWidget {
  const _FolderMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: inter(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(
            label,
            style: inter(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyFolderState extends StatelessWidget {
  const _EmptyFolderState({required this.onCreatePressed});

  final VoidCallback onCreatePressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(
            Icons.menu_book_outlined,
            color: Theme.of(context).colorScheme.primary,
            size: 32,
          ),
          const SizedBox(height: 12),
          Text(
            'No study sets yet',
            style: inter(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Create your first set to start studying this folder.',
            textAlign: TextAlign.center,
            style: inter(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          // primary/onPrimary from the ColorScheme.
          FilledButton(
            onPressed: onCreatePressed,
            child: const Text('Create Study Set'),
          ),
        ],
      ),
    );
  }
}

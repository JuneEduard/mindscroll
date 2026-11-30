import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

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
import 'ai_settings_screen.dart';
import 'create_sheet.dart';
import 'folder_detail.dart';
import 'notes_screen.dart';
import 'pdf_import_screen.dart';
import 'reel_quiz_feed.dart';
import 'set_editor.dart';
import 'streak_details_sheet.dart';
import 'study_set_card.dart';

/// Dashboard (Screen 1) — UI adapted from the Figma Make prototype.
/// Pure presentation layer; content comes from [LibraryController]
/// (SQLite-backed, ChangeNotifier) which this view listens to via
/// [AnimatedBuilder].
class Dashboard extends StatefulWidget {
  const Dashboard({
    super.key,
    required this.library,
    required this.streak,
    required this.settingsStore,
    required this.pdfPicker,
    required this.pdfTextService,
    required this.questionGenerator,
    required this.internetConnection,
    required this.feedbackSounds,
  });

  final LibraryController library;
  final StreakController streak;
  final AiSettingsStore settingsStore;
  final PdfPicker pdfPicker;
  final PdfTextService pdfTextService;
  final QuestionGenerator questionGenerator;
  final InternetConnectionChecker internetConnection;
  final FeedbackSounds feedbackSounds;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  int _selectedNavigationIndex = 0;

  LibraryController get _library => widget.library;

  // ---- Derived stats ----
  int _questionCount(String folderId) => _library
      .setsInFolder(folderId)
      .fold(0, (sum, s) => sum + s.questions.length);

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

  // ---- Create folder / study set (modal bottom sheet, per Figma) ----
  Future<void> _showCreateSheet({required bool isFolder}) async {
    final title = await CreateSheet.show(context, isFolder: isFolder);
    if (title == null || title.trim().isEmpty || !mounted) return;

    if (isFolder) {
      await _library.createFolder(title.trim());
    } else {
      if (_library.folders.isEmpty) {
        _showMessage('Create a folder first');
        return;
      }
      await _library.createStudySet(
        title: title.trim(),
        folderId: _library.folders.first.id,
      );
    }
    if (mounted) {
      _showMessage(isFolder ? 'Folder created' : 'Study set created');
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
        final confirmed = await _confirmDelete(
          title: 'Delete "${studySet.title}"?',
          message:
              'The set and its ${studySet.questions.length} questions will be permanently deleted.',
        );
        if (!confirmed || !mounted) return;
        await _library.deleteStudySet(studySet.id);
        if (mounted) _showMessage('Study set deleted');
    }
  }

  // ---- Folder rename / delete (long-press the folder card) ----
  Future<void> _showFolderOptions(StudyFolder folder) async {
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
      final confirmed = await _confirmDelete(
        title: 'Delete "${folder.name}"?',
        message: setCount == 0
            ? 'This folder is empty.'
            : 'This also deletes the $setCount study sets inside it and their questions.',
      );
      if (!confirmed || !mounted) return;
      await _library.deleteFolder(folder.id);
      if (mounted) _showMessage('Folder deleted');
    }
  }

  Future<bool> _confirmDelete({
    required String title,
    required String message,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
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
    return confirmed ?? false;
  }

  // ---- Start quiz (kept from Sprint 1 — not part of the Figma mock) ----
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

  // ---- Folder detail (Figma v2) ----
  void _openFolder(StudyFolder folder) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FolderDetailScreen(
          folderId: folder.id,
          library: _library,
          streak: widget.streak,
          settingsStore: widget.settingsStore,
          pdfPicker: widget.pdfPicker,
          pdfTextService: widget.pdfTextService,
          questionGenerator: widget.questionGenerator,
          internetConnection: widget.internetConnection,
          feedbackSounds: widget.feedbackSounds,
        ),
      ),
    );
  }

  Future<void> _openPdfImport() async {
    final title = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => PdfImportScreen(
          library: _library,
          settingsStore: widget.settingsStore,
          picker: widget.pdfPicker,
          textService: widget.pdfTextService,
          generator: widget.questionGenerator,
          internetConnection: widget.internetConnection,
        ),
      ),
    );
    if (title != null && mounted) _showMessage('Study set created');
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _library,
      builder: (context, _) {
        final folders = _library.folders;
        final studySets = _library.studySets;

        return Scaffold(
          // The create sheet lifts itself above the keyboard via its own
          // viewInsets padding. Resizing the body here would relayout the
          // whole dashboard (shrinkWrap grids + slivers) on EVERY keyboard
          // animation frame — that was the lag when creating folders/sets.
          resizeToAvoidBottomInset: false,
          body: _selectedNavigationIndex == 1
              ? NotesScreen(
                  library: _library,
                  settingsStore: widget.settingsStore,
                  questionGenerator: widget.questionGenerator,
                  internetConnection: widget.internetConnection,
                )
              : SafeArea(
                  bottom: false,
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(child: _buildHeader()),
                      SliverPadding(
                        padding: const EdgeInsets.all(16),
                        sliver: SliverList.list(
                          children: [
                            _SectionHeader(
                              title: 'My Study Folders',
                              action: '+ New Folder',
                              onActionPressed: () =>
                                  _showCreateSheet(isFolder: true),
                            ),
                            const SizedBox(height: 16),
                            // 2-row grid that scrolls horizontally once it exceeds
                            // the screen width. Row height = (container - spacing) / 2;
                            // 252 gives each card 120px, comfortably fitting the
                            // ~110px of content (padding + 2-line title + subtitle).
                            SizedBox(
                              height: 252,
                              child: GridView.builder(
                                scrollDirection: Axis.horizontal,
                                shrinkWrap: true,
                                itemCount: folders.length,
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 2,
                                      mainAxisSpacing: 12,
                                      crossAxisSpacing: 12,
                                      // childAspectRatio = crossAxis/mainAxis =
                                      // height/width for a horizontal grid.
                                      // 120/0.67 ≈ 180px wide cards.
                                      childAspectRatio: 0.67,
                                    ),
                                itemBuilder: (context, index) {
                                  final folder = folders[index];
                                  return _FolderCard(
                                    title: folder.name,
                                    details:
                                        '${_library.setsInFolder(folder.id).length} Sets • ${_questionCount(folder.id)} Qs',
                                    onTap: () => _openFolder(folder),
                                    onLongPress: () =>
                                        _showFolderOptions(folder),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                        sliver: SliverList.list(
                          children: [
                            _SectionHeader(
                              title: 'Recent Study Sets',
                              action: '+ Create Study Set',
                              onActionPressed: () =>
                                  _showCreateSheet(isFolder: false),
                            ),
                            const SizedBox(height: 12),
                            // Naturally-sized cards in a single column — a
                            // fixed-height grid would reintroduce the overflow
                            // problem.
                            Column(
                              children: [
                                for (
                                  var index = 0;
                                  index < studySets.length;
                                  index++
                                ) ...[
                                  StudySetCard(
                                    studySet: studySets[index],
                                    mastery: _library.masteryForSet(
                                      studySets[index],
                                    ),
                                    onStart: () => _startQuiz(studySets[index]),
                                    onAction: (action) =>
                                        _onSetAction(studySets[index], action),
                                  ),
                                  if (index != studySets.length - 1)
                                    const SizedBox(height: 12),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
          bottomNavigationBar: _BottomNavigation(
            selectedIndex: _selectedNavigationIndex,
            onSelected: (index) {
              if (index == 2) {
                _openPdfImport();
                return;
              }
              setState(() => _selectedNavigationIndex = index);
            },
          ),
        );
      },
    );
  }

  Widget _buildHeader() {
    return SizedBox(
      height: 88,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'MindScroll',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: inter(
                  fontSize: 22,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ListenableBuilder(
              listenable: widget.streak,
              builder: (context, _) {
                final count = widget.streak.currentStreak;
                final label = count > 0
                    ? '🔥 $count Day Streak'
                    : '🔥 Start your streak';
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const Key('streak-pill'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () =>
                        StreakDetailsSheet.show(context, widget.streak),
                    // Transparent 48dp hit area around the compact pill:
                    // sizing the coloured box itself to 48dp made it expand
                    // to half the header and wrap the app title.
                    child: SizedBox(
                      height: 48,
                      child: Center(
                        widthFactor: 1,
                        child: Ink(
                          decoration: BoxDecoration(
                            color: mindScrollColors(context).streakContainer,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: inter(
                                color: mindScrollColors(context)
                                    .onStreakContainer,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 12),
            IconButton(
              tooltip: 'Open settings',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AiSettingsScreen(store: widget.settingsStore),
                ),
              ),
              icon: SvgPicture.asset(
                'assets/icons/ca951.svg',
                width: 24,
                height: 24,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Section header with action link
// ---------------------------------------------------------------------------

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.action,
    required this.onActionPressed,
  });

  final String title;
  final String action;
  final VoidCallback onActionPressed;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: inter(
              fontSize: 16,
              height: 22 / 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        // primary foreground comes from the theme's textButtonTheme.
        TextButton(
          onPressed: onActionPressed,
          style: TextButton.styleFrom(
            minimumSize: Size.zero,
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            action,
            style: inter(fontSize: 14, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Folder card — Figma design has no progress bar, just title + details
// ---------------------------------------------------------------------------

class _FolderCard extends StatelessWidget {
  const _FolderCard({
    required this.title,
    required this.details,
    required this.onTap,
    required this.onLongPress,
  });

  final String title;
  final String details;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '📁 $title',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: inter(
                  fontSize: 14,
                  height: 1.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                details,
                style: inter(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  height: 1.5,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bottom navigation — Figma SVG icons, 64px, top divider
// ---------------------------------------------------------------------------

class _BottomNavigation extends StatelessWidget {
  const _BottomNavigation({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const items = [
    ('Home', 'assets/icons/4b3cc.svg'),
    ('Notes', 'assets/icons/cabe0.svg'),
    ('Import PDF', 'assets/icons/188cc.svg'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        height: 64,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: Row(
          children: [
            for (var index = 0; index < items.length; index++)
              Expanded(
                child: _NavigationAction(
                  label: items[index].$1,
                  assetPath: items[index].$2,
                  selected: selectedIndex == index,
                  onTap: () => onSelected(index),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavigationAction extends StatelessWidget {
  const _NavigationAction({
    required this.label,
    required this.assetPath,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String assetPath;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = selected ? colors.primary : colors.onSurfaceVariant;

    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SvgPicture.asset(
              assetPath,
              width: 22,
              height: 22,
              colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: inter(
                color: color,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

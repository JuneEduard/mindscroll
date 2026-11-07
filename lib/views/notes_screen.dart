import 'package:flutter/material.dart';

import '../controllers/library_controller.dart';
import '../models/note.dart';
import '../theme/mindscroll_theme.dart';

/// Notes tab (bottom-nav index 1) — standalone plain-text notes.
/// Rendered as the dashboard's body, so it is NOT a Scaffold: the dashboard
/// owns the Scaffold and the bottom navigation bar.
class NotesScreen extends StatelessWidget {
  const NotesScreen({super.key, required this.library});

  final LibraryController library;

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
        builder: (_) => NoteEditorScreen(existing: existing, library: library),
      ),
    );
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
    required this.onDelete,
  });

  final Note note;
  final String editedLabel;
  final VoidCallback onEdit;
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
            onSelected: (action) => action == 'edit' ? onEdit() : onDelete(),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}

/// Add/edit form for a note. Owns its TextEditingControllers
/// (dispose-in-own-dispose pattern, like CreateSheet).
class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({
    super.key,
    required this.existing,
    required this.library,
  });

  /// Null when creating a new note.
  final Note? existing;
  final LibraryController library;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late final _titleController = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final _bodyController = TextEditingController(
    text: widget.existing?.body ?? '',
  );

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    if (title.isEmpty && body.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Nothing to save')));
      return;
    }

    await widget.library.saveNote(
      id: widget.existing?.id,
      title: title.isEmpty ? 'Untitled note' : title,
      body: body,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Cancel',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close),
        ),
        title: Text(
          isEdit ? 'Edit Note' : 'New Note',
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
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Title',
                style: inter(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'e.g. Week 6 recap',
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Note',
                style: inter(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: TextField(
                  controller: _bodyController,
                  expands: true,
                  maxLines: null,
                  minLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Write your note here…',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

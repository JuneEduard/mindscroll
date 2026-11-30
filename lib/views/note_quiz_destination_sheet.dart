import 'package:flutter/material.dart';

import '../controllers/library_controller.dart';
import '../models/questions.dart';
import '../theme/mindscroll_theme.dart';

/// Where a note-generated draft should go: an existing set (append) or a
/// folder (new set).
class NoteQuizDestination {
  const NoteQuizDestination.set(this.studySet) : folderId = null;

  const NoteQuizDestination.folder(this.folderId) : studySet = null;

  final StudySet? studySet;
  final String? folderId;
}

Future<NoteQuizDestination?> showNoteQuizDestinationSheet(
  BuildContext context,
  LibraryController library,
) {
  final colors = Theme.of(context).colorScheme;
  return showModalBottomSheet<NoteQuizDestination>(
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
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Add generated questions to',
              style: inter(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            if (library.studySets.isEmpty && library.folders.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Create a folder or study set first.',
                  textAlign: TextAlign.center,
                  style: inter(color: colors.onSurfaceVariant, fontSize: 13),
                ),
              ),
            if (library.studySets.isNotEmpty) ...[
              Text(
                'Existing study set',
                style: inter(
                  color: colors.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              for (final set in library.studySets)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.playlist_add_check_circle_outlined,
                    color: colors.primary,
                  ),
                  title: Text(set.title),
                  subtitle: Text(
                    '${library.folderById(set.folderId)?.name ?? 'Folder'} · '
                    '${set.questions.length} questions',
                  ),
                  onTap: () =>
                      Navigator.pop(context, NoteQuizDestination.set(set)),
                ),
            ],
            if (library.folders.isNotEmpty) ...[
              const Divider(height: 24),
              Text(
                'New study set in folder',
                style: inter(
                  color: colors.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              for (final folder in library.folders)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.create_new_folder_outlined,
                    color: colors.primary,
                  ),
                  title: Text(folder.name),
                  subtitle: Text(
                    '${library.setsInFolder(folder.id).length} existing sets',
                  ),
                  onTap: () => Navigator.pop(
                    context,
                    NoteQuizDestination.folder(folder.id),
                  ),
                ),
            ],
          ],
        ),
      ),
    ),
  );
}

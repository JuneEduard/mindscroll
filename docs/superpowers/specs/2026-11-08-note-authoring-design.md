# Note Authoring Redesign

## Goal

Update only the note authoring screen to match `Figma/Week 2/Note Authoring`,
using MindScroll's Midnight Violet dark theme. Add functional folder selection
and rich-text editing. Do not change the visual design of any other screen.

## Decisions

- Use `flutter_quill` for rich-text editing and its document model.
- Support bold, italic, heading, bullet list, code block, undo, and redo.
- Keep **No folder** as the default and allow existing standalone notes to stay
  unassigned.
- Preserve notes when their folder is deleted by resetting them to No folder.
- Save in place, as in the Figma prototype, rather than automatically leaving
  the editor.
- Keep the copied Figma source unchanged as the archived light-theme reference.
  Do not add a runtime light theme in this change.

## Authoring UI

- Header: back arrow, `New study note` or `Edit study note`, an `Editing` or
  `All changes saved` status, a pill-shaped Save button with check icon, and a
  more-options menu.
- Folder selector: leading folder icon, floating `FOLDER` label, dropdown
  containing No folder and the existing folders, using theme colors and borders.
- Content: borderless title field with `Note title` placeholder, a metadata row
  with the relevant timestamp and real word count, then an expanding rich-text
  body with `Start writing…` placeholder.
- Toolbar: floating rounded bar above the safe-area/keyboard inset with the
  seven formatting/history controls and selected-state styling.
- More options: Delete note for an existing or newly saved note, with the
  existing confirmation behavior. It is unavailable for an unsaved new note.
- Empty notes still show `Nothing to save` and are not persisted. Back without
  saving discards unsaved changes.

## Data and State

Extend `Note` with:

- Nullable `folderId`; null means No folder.
- Rich document content serialized as Quill Delta JSON.
- Existing plain-text `body`, retained as a snapshot for list previews and
  future text-based features.

On opening a legacy plain-text note, convert its body to a Quill document. On
save, derive both the Delta JSON and plain-text snapshot from the document.
Trim only for emptiness/title fallback checks; preserve meaningful whitespace
inside the rich document. An empty title remains `Untitled note`.

The editor tracks the saved note ID after the first save so subsequent saves
update that row. Save updates `updatedAt`, moves the note to the front of the
library's notes, sets the status to `All changes saved`, and shows `Note saved`
without popping the route. Metadata uses the current time for a new unsaved
note and `updatedAt` after saving or for an existing note.

`LibraryController.saveNote` accepts folder and rich-content values. Folder
deletion updates affected in-memory notes to null folder IDs as well as relying
on the database constraint.

## Persistence

Bump SQLite to schema v4:

- Add nullable `notes.folder_id` referencing `folders(id)` with
  `ON DELETE SET NULL`.
- Add nullable `notes.content_json` for the Quill Delta. Null identifies a
  legacy plain-text note until it is next edited and saved.
- Preserve existing title, body, timestamps, and folder-independent behavior
  during the v3-to-v4 migration.

Update both SQLite and in-memory repositories. No folder, study-set, question,
or dashboard schema behavior otherwise changes.

## Scope Boundaries

Production UI edits are confined to `NoteEditorScreen` and private supporting
widgets in `lib/views/notes_screen.dart`. The notes list and all other screens
retain their current appearance. Model, controller, repository, dependency,
test, and documentation changes are allowed only where required by the new
authoring behavior.

## Verification

- Existing tests remain passing, with authoring interactions updated for
  save-in-place behavior.
- Widget coverage: default No folder, choose folder, formatting controls,
  save/re-save without duplicates, metadata word count, and delete menu.
- Persistence coverage: rich content and folder round-trip, v3-to-v4 migration,
  legacy note conversion, and folder deletion resetting notes to No folder.
- Run `dart format`, `flutter analyze`, and the full `flutter test` suite.
- Build/install the Android profile app and verify create, format, folder
  assignment, save/reopen, and migration on-device without inspecting or
  altering unrelated screen designs.

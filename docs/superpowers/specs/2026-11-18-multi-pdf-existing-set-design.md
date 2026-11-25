# Multi-PDF Import and Existing-Set Question Generation

## Goal

Add two question-creation choices to the saved-set editor and allow PDF/AI
import to select up to 10 documents. Preserve the Import PDF tab's new-set flow
while supporting a distinct flow that appends reviewed questions to an existing
set without creating another set.

The user approved one AI request containing 5–20 questions across all selected
PDFs, rather than a separate request and question quota per document.

## Editor Entry Point

When **+ Add Question** is pressed in a saved set, show a modal bottom sheet:

1. **Create question** opens the existing `QuestionEditScreen` and retains its
   current validation and save behavior.
2. **Generate from PDF** opens `PdfImportScreen` in existing-set mode.

Pass the existing AI settings, picker, extraction and generator dependencies
from `Dashboard` through `FolderDetailScreen` and `SetEditorScreen`; do not use
globals or create duplicate service instances.

The review editor used for generated drafts keeps **+ Add Question** as a direct
manual-question action. It does not offer another PDF import, preventing
recursive import/review routes.

## Import Modes and Navigation

Use one `PdfImportScreen` implementation with an explicit mode:

- **New-set mode**, used by the Import PDF tab, keeps the editable title,
  destination folder, generated-draft review and `importStudySet` call. It
  returns the created title to the dashboard, which shows the existing
  confirmation.
- **Existing-set mode**, used by the saved-set editor, receives the target set
  ID and displays `Adding to [study set title]`. It hides the title and folder
  fields. After review, it calls the controller's batch-append operation and
  returns the number of added questions to the editor.

Existing-set mode never calls `importStudySet` and never changes the target's
ID, title, folder, source badge, review metadata or existing questions. If the
target no longer exists, saving reports an error and does not create a set.

Generated review contains only the new questions. Its Save action is labelled
**Save set** in new-set mode and **Add questions** in existing-set mode. Cancel
and discard behavior remain unchanged and persist nothing.

## Multi-PDF Selection and Preparation

Replace the picker contract with a multi-select operation returning a list:

- The platform picker enables multi-select and restricts files to PDF.
- One to ten files are accepted. More than ten produces an inline error and
  leaves the previous valid selection intact; never silently truncate the list.
- Picker cancellation returns an empty result and preserves the previous
  selection and prepared text.
- A new non-empty selection replaces the previous selection and any pending
  reviewed draft. Identical paths are deduplicated; equal filenames at different
  paths remain distinct.
- The screen lists selected filenames and shows extraction progress.

Extract files sequentially in selection order to keep native plugin calls and
error reporting deterministic. Normalize each document using the existing PDF
text rules. If any file is unreadable, scanned or has no embedded text, identify
that file, block generation and make no AI request. Do not silently omit bad
files or generate a partial set.

Combine the extracted sections in selection order with filename boundaries.
Apply the existing whitespace normalization and **60,000-character total limit**
to the combined content, not 60,000 characters per file. Show the truncation
notice if per-file preparation or final combination removed content. Generate
5–20 questions total in one request, retaining mixed MCQ/True–False validation
and random MCQ option shuffling.

## Transactional Append

Add a repository operation accepting a study-set ID and an ordered list of new
questions:

- SQLite computes the next position once and inserts every question in one
  transaction.
- The in-memory repository mirrors the ordered append for hermetic tests.
- Empty input is a no-op; a missing target or failed insert rolls back the whole
  batch.
- `LibraryController` updates its in-memory set and notifies listeners only
  after repository success.

Question IDs are checked against both existing-set IDs and all IDs assigned
within the generated batch. Manual single-question create/edit behavior remains
unchanged. No schema migration or new dependency is required.

## Save Failure and Retry

Keep the most recently reviewed generated draft when persistence fails. Show a
controlled inline error and a **Retry save** action that repeats only the
repository operation, without another extraction or AI request. Selecting new
PDFs clears the pending retry. Successful save clears it and exits the flow.

Missing settings, extraction errors, generation errors, invalid responses,
review cancellation and save errors never partially modify the library.

## Presentation

Extend the supplied Sprint 3 Figma presentation rather than introducing a new
visual system:

- Use a compact filename list inside the existing PDF card.
- Keep the question-count stepper, extraction/truncation feedback, AI Settings
  link and primary generation action.
- In existing-set mode, replace new-set metadata fields with a clear target-set
  label.
- Keep the unsaved-draft banner and existing review cards; change only copy
  needed to distinguish adding questions from creating a set.

## Testing and Verification

Add focused tests for:

- The editor choice sheet and manual-question route.
- Existing-set mode from both dashboard and folder-detail editor entry points.
- Multi-select, 10-file acceptance, over-limit rejection and cancellation.
- Sequential extraction, combined filename-labelled content, total character
  limiting, one request and total question count.
- Per-file failure with no generation or persistence.
- Reviewed additions appended in order with unique IDs and no new study set.
- Cancelled review, deleted target, batch rollback and controller notification
  only on success.
- Save failure followed by Retry save without another generator call.
- New-set regression coverage proving the Import PDF tab still creates exactly
  one set.

Run Dart format, `flutter analyze`, the full `flutter test` suite and the
standard arm64 profile build. Install in place on the connected device without
clearing user data. Exercise both modes with fake/host coverage first; do not
spend live AI requests solely for verification. Record implementation and AI
usage in `docs/progress-log.md` and refresh `docs/AI-HANDOFF.md`.

# Generation Deduplication, Per-PDF Question Limit, and PDF Removal

## Goal

Three related improvements to PDF/AI question generation:

1. When generating questions for an existing set, tell the AI which questions
   already exist and remove any duplicates it still returns.
2. Raise the question-count ceiling from a fixed 20 to **20 per selected PDF**,
   so the user may choose up to `20 × document count`.
3. Let the user remove an accidentally selected PDF on the import screen before
   generating, without losing the rest of the preparation.

## Scope

- The count ceiling and PDF removal apply to both import modes: the Import PDF
  tab's new-set flow and the saved-set editor's existing-set flow.
- Only existing-set mode sends existing questions to the AI. New-set mode has no
  target set and sends none.
- The append/save, retry, extraction, truncation, duplicate-filter and preview
  behavior from the Sprint 3 follow-up remain in force.
- No database schema, dependency, repository, service-construction or navigation
  changes.

## Duplicate Avoidance for Existing Sets

### Generator contract

`QuestionGenerator.generate` gains one optional parameter:

```dart
Future<List<QuestionDraft>> generate({
  required AiSettings settings,
  required String text,
  required int count,
  List<Question> existingQuestions = const [],
});
```

The same optional parameter is added to `DeepSeekQuestionGenerator` and to every
test fake. Omitting it preserves current behavior exactly.

### Prompt context

When `existingQuestions` is non-empty, the system message gains a clearly
delimited instruction: do not repeat or closely paraphrase the listed questions;
generate only new ones. Each entry is formatted as:

```text
- [MCQ | Category] Prompt text
- [True/False | Category] Prompt text
```

Rules:

- At most the **100 most recently appended** existing questions are listed;
  older ones are omitted from the prompt but still participate in local
  filtering.
- Each prompt is truncated to **200 characters**.
- Options, correct answers and explanations are never sent.
- When the list is empty, no section or instruction is added.

### Duplicate filtering

Parsing remains strict: the raw response must contain exactly `count` valid
questions, with both MCQ and True/False, even if duplicates are later removed.
After validation, `DeepSeekQuestionGenerator` removes drafts whose normalized
prompt matches:

- any question in the **full** existing set (not only the capped prompt list), or
- an earlier draft in the same generated batch.

Normalization is `trim`, lowercase, and collapse internal whitespace to one
space, followed by exact comparison. No fuzzy or similarity matching is used, so
distinctly worded questions are kept.

The generator may therefore return **fewer than `count`** drafts. Only duplicate
filtering can reduce the count, because parsing already enforced the exact
total.

### Result handling

- **Zero drafts remain:** the import screen shows the exact inline error for
  existing-set mode, `The AI only returned questions that already exist in this
  set. Try again with new PDF content.` New-set mode uses
  `The AI only returned duplicate questions. Try again with new PDF content.`
  Neither opens review or persists anything.
- **Some drafts remain:** review opens with the unique questions. The draft
  banner shows `1 duplicate question removed.` for one and
  `<N> duplicate questions removed.` for more than one.
- The duplicate-removed notice applies in either mode for within-batch
  duplicates, though it is expected mainly in existing-set mode.

## Per-PDF Question Limit

Let **N** be the number of currently selected PDFs, 1–10.

- Minimum question count stays **5**.
- Maximum is **`20 × N`** when files are selected, and a 20 baseline when N = 0
  (Generate is disabled without files).
- The stepper's `+` disables at the maximum and `−` at 5.
- Typed values are validated against the dynamic maximum; invalid input shows
  `Choose between 5 and <max> questions`.
- The count row subtitle communicates both bounds, e.g.
  `5–40 total · 20 per PDF`; with no files it remains `5–20 questions`.
- It remains **one AI request for the chosen total**. "20 per PDF" is a ceiling
  derived from the selection, not a per-file quota, and no per-file generation
  request is made. The combined text keeps its `File:` boundaries so the model
  can cover all documents.
- Adding PDFs raises the ceiling without changing the chosen count. Any change
  that lowers the ceiling — removing a file or replacing the selection with
  fewer — clamps the count to the new maximum.
- On clamping, a warning line states:
  `The selection lowered the maximum to <max> questions; the count was reduced
  to <max>.` The notice clears when the count or selection changes.
- No additional API calls, chunking or retry logic is introduced.

### Known provider limitation

Large totals may exceed a provider model's response-token limit. The existing
60-second timeout and request shape are unchanged, and the
app will surface the existing controlled generation error. The spec does not add
`max_tokens` or chunking because endpoints are user-configurable and provider
limits vary.

## Removing Individual PDFs

### Presentation

- Every filename row inside the PDF card gains a compact remove control with
  tooltip `Remove <filename>`.
- The control is disabled whenever the screen is busy: picking, extracting,
  generating or saving.
- Filename rows remain compact and ellipsized; names are not truncated in the
  data model.

### Preparation cache and recompute

- Successfully extracted per-file results are retained by path in addition to
  the selected file list.
- On removal, the path and its cached result are discarded, then:
  - If every remaining selected file has a cached result, the combined text is
    recomputed locally with the existing preparation rules. No PDF is read
    again.
  - If any remaining file lacks a cached result (for example, a preceding
    extraction failed midway), the remaining selection is re-extracted
    sequentially with the same progress and all-or-nothing error behavior.
- After a successful recompute or re-extraction, the prepared text and
  truncation flag reflect only the remaining files, and the status returns to
  `PDF text ready`.
- If re-extraction fails, that file is named, prepared text is cleared and
  generation stays blocked.

### State reset

- Removal clears the generated draft, pending review and any `Retry save`
  affordance, because the source content changed.
- Removing the last file clears prepared text, truncation and warnings, returns
  the status to `Select 1–10 PDFs to extract their text.`, and leaves Generate
  disabled. The title and destination folder are preserved.
- The question-count ceiling is recalculated and the count clamped as described
  above.

### Title behavior

- If the title still equals the auto-derived title of the previous first file
  (or the untouched default), removing the first file updates it to the new
  first file's derived title.
- A title the user edited is never overwritten.
- Removing a non-first file does not change the title.

## Error Handling

- Picker cancellation and over-limit selections still leave the selection,
  prepared text, title and pending retry untouched.
- A failed file still names itself and blocks generation; the user can now
  remove it and continue with the remaining files.
- Duplicate filtering never mutates the existing set; only the reviewed unique
  questions are appended, through the existing transactional
  `addQuestions` path.
- New-set mode still calls `importStudySet`; existing-set mode never creates or
  retitles a set.

## Testing

### Generator unit tests

- Existing questions appear in the system message with type, category and
  prompt, and without options, answers or explanations.
- No existing-question section is added for an empty list.
- The prompt list caps at the 100 most recent and truncates each prompt at 200
  characters.
- Exact and case/whitespace-normalized duplicates against existing questions are
  removed; near-but-distinct prompts are kept.
- Duplicates within one generated batch are removed.
- The method returns a shorter list rather than throwing, and returns an empty
  list when every draft is a duplicate.

### Import widget tests

- One PDF allows 5–20; two allow 5–40; the stepper, subtitle and validation use
  the dynamic maximum.
- Removing a file recomputes combined text from cached results without calling
  the text service again, drops the filename, and updates truncation/status.
- Removing a failed file when another file was never extracted re-runs
  sequential extraction for the remaining selection.
- Removing down to one PDF clamps a 40-question choice to 20 and shows the
  limit-change notice.
- Removing the last file resets to the empty state and disables Generate.
- Remove controls are disabled while extraction, generation or saving is busy.
- Auto-derived titles follow the new first file; user-edited titles do not.
- Existing-set mode passes the target's current questions; new-set mode passes
  none.
- A duplicate-containing response shows only unique questions, displays the
  removed-count notice, and appends only the unique questions.
- An all-duplicate response shows the controlled error, opens no review and
  persists nothing.

### Regression and verification

- All existing PDF import, draft review, append/rollback, retry and new-set
  regressions must keep passing.
- Run Dart format, `flutter analyze`, the full `flutter test` suite and the
  standard arm64 profile build; install in place on the connected device
  without clearing data.
- Use fakes and host tests; do not spend a live AI request solely for
  verification. Record native picker/extraction and live-generation checks as
  unverified unless the user separately exercises them.
- Work in the current workspace; do not commit or push unless the user
  explicitly requests it.

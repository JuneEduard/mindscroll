# PDF and AI Question Import

## Goal

Complete the deferred Sprint 3 scope: select a PDF, extract its text on the
device, generate multiple-choice and True/False questions through a
DeepSeek-compatible API, review the generated questions in the existing set
editor, and save the reviewed set to the offline library.

The user approved on-device extraction and direct API access on 17 November
2026. The first UI implementation is intentionally barebones and uses existing
MindScroll components. A later Figma design may refine its appearance without
changing the import behavior.

## Approach and Dependencies

- Use `file_picker` to select one local PDF.
- Use the MIT-licensed `read_pdf_text` plugin for Android/iOS text extraction.
  Do not use Syncfusion PDF, which requires a commercial or community license.
- Use Dart's built-in HTTP and JSON support for the API request; no backend or
  additional HTTP client is required.
- Use `flutter_secure_storage` for locally persisted AI settings. Select a
  version compatible with the project's Android minimum SDK rather than raising
  that SDK solely for storage.
- Keep native Flutter state management and the existing MVVM/repository
  boundaries. Add no third-party state-management package.
- Add Android's production `INTERNET` permission.

## AI Settings

The dashboard gear opens an AI Settings screen containing:

- API key, obscured by default and never written to logs or error messages.
- Endpoint, defaulting to `https://api.deepseek.com/chat/completions`.
- Model, defaulting to `deepseek-chat`.

Save all three values locally through a small settings-store abstraction so
widget and service tests can use an in-memory implementation. Settings survive
restart. Saving validates that all three trimmed values are non-empty and that
the endpoint is an absolute HTTPS URI with a host. Clearing the API key is supported
and makes generation unavailable until another key is entered. Endpoint and
model retain their defaults when cleared. Fields and actions remain disabled
until the initial load finishes, save/clear operations are serialized, stale
loads do not overwrite input, and storage failures show controlled feedback.

## Import Screen and Flow

Import PDF is an action that pushes a full-screen import route; it does not
become a third selected bottom-navigation tab. Home and Notes retain their
current behavior.

The barebones import screen contains:

1. A PDF selector and the selected filename.
2. A set-title field, initially derived from the filename without `.pdf` and
   editable by the user.
3. A required destination-folder dropdown containing the existing folders.
4. A question-count field or stepper defaulting to 10, with an allowed range of
   5 through 20.
5. Extraction/generation status and a Generate questions button.
6. An AI Settings shortcut for missing or invalid configuration.

Selecting a PDF extracts its text immediately and displays success or failure.
The flow allows only one active extraction or generation operation and disables
conflicting controls while work is running. Cancelling file selection leaves the
previous selection unchanged. Choosing a different PDF replaces the previous
text and generation state.

After successful extraction, generation sends the text and requested count to
the configured endpoint. Successful generation opens a draft review screen.
Saving that draft creates one study set with `StudySetSource.pdfAi`, returns to
the dashboard, and shows the existing `PDF (AI-Generated)` badge. Cancelling the
review discards the draft without modifying the library.

## Text Limits and Errors

Extract only embedded PDF text. Scanned/image-only PDFs and OCR are outside this
sprint. Empty extracted text produces a clear unsupported-document message.

Normalize extraction whitespace without changing question content semantics.
Send at most 60,000 characters to the API. If extraction exceeds that limit,
truncate at the nearest preceding whitespace where possible and display a notice
that only the first part of the document will be used. Never silently truncate.

Handle unreadable or encrypted PDFs, missing files, empty folders, absent API
configuration, request timeout, transport failure, non-success HTTP responses,
and malformed AI output with actionable inline messages or snackbars. Do not
persist a set on any failure. API errors may expose the service's non-secret
status/message but must not expose the authorization header or API key.

Use a 60-second API timeout. Timing out cancels the active HTTP transport work
and waits for it to terminate before reporting failure, so a retry starts a new
request without overlapping the timed-out request; no partial response is saved.

## AI Service and Validation

Isolate transport and parsing behind a question-generation interface. The
service asks the chat-completions API for a JSON-only response containing the
requested number of questions and a mixture of MCQ and True/False items. Each
item includes type, category, prompt, options where applicable, correct answer,
and optional explanation.

The parser accepts the endpoint's normal message-content shape and strips one
surrounding Markdown code fence if present. It then validates every item:

- The result is a JSON array containing exactly the requested number of items
  and at least one question of each type.
- Both MCQ and True/False representations are supported.
- MCQs have a non-empty prompt, exactly four non-empty string options, and an
  answer that resolves to one of those options.
- True/False questions have a non-empty prompt and an answer that resolves to
  true or false; their stored options are exactly `['True', 'False']`.
- Correct indices are in range, categories default to `General` when blank, and
  explanations default to an empty string when omitted.
- After validation, every MCQ's full option list is shuffled with `Random()`.
  `correctIndex` is recalculated from the correct answer text, avoiding model
  positional bias and predictable rotation without changing question meaning.
  Tests inject a seeded random source for reproducibility.
- Duplicate option strings in an MCQ, unknown question types, non-string
  content, and structurally invalid answers reject the response.

Generated output is converted to question drafts without persistence IDs. Any
parse or validation failure rejects the entire response rather than importing a
partial set.

## Draft Review and Persistence

Extend the existing `SetEditorScreen` and reuse `QuestionEditScreen` for draft
review rather than creating a separate question-review UI.

- Existing manual-set editor behavior remains unchanged and saves edits
  immediately through `LibraryController`.
- Draft mode holds its set and questions in memory. Add, edit, and delete
  operations affect only that draft.
- The app bar provides a Save set action. It is unavailable when no questions
  remain, with an explanation that at least one question is required.
- Discarding a draft with unsaved review changes requires confirmation.
- `LibraryController` assigns stable question IDs and saves the reviewed set as
  `pdfAi` only when Save set is pressed.

Extend the repository's study-set insertion contract so a set and all attached
questions are inserted together. SQLite performs the write in one transaction;
the in-memory implementation mirrors the resulting state. Empty-question manual
set creation continues to work. No SQLite schema change is needed.

## Barebones UI Boundary

Use the existing Midnight Violet theme, Inter typography, Material controls,
safe-area handling, and straightforward single-column layouts. Reuse the current
dashboard, settings gear, form fields, buttons, question tiles, and editor form
patterns. Named success/warning accents follow the supplied Figma design; no
visual-design package is needed.

The final supplied Figma design was adapted on 18 November for AI Settings, PDF
Import and draft review while preserving service interfaces, state transitions,
validation and tests. Unrelated screens were not redesigned.

## Testing and Verification

Add focused tests for:

- Settings defaults, HTTPS-only validation, persistence through a fake store,
  API-key redaction behavior, delayed initial loads, serialized mutations, and
  controlled load/save/clear failure feedback.
- AI request payload and authorization through a fake HTTP transport, plus a
  delayed-transport regression proving timeout cancellation finishes before a
  non-overlapping retry.
- JSON parsing for MCQ, True/False, code-fenced content, invalid structures,
  wrong counts, bad answers, and mixed valid/invalid responses.
- Whitespace normalization and the 60,000-character truncation policy.
- Draft add/edit/delete isolation, discard confirmation, and empty-draft save
  prevention.
- Successful import saving one PDF/AI set, cancellation saving nothing, and
  errors saving nothing.
- SQLite and in-memory round-trips for a set with attached generated questions,
  including both question types.

Run Dart format, `flutter analyze`, and the complete `flutter test` suite.
Build and install an Android profile APK. On device, select a real text PDF,
verify extraction and a mocked end-to-end import, and confirm the saved set and
question types survive restart. Exercise an empty/scanned PDF where available.
A live DeepSeek request requires the user's API key; if no key is supplied,
report that external-service check as unverified rather than claiming it passed.

## Reporting

Record the approved architecture, dependencies, implementation behavior,
verification results, and AI assistance in `docs/progress-log.md`, including its
AI Tool Usage Log. Keep `docs/AI-HANDOFF.md` factual and current. The Figma AI
prompt below and any subsequent design adaptation are part of the project's
reportable generative-AI usage.

## Figma AI Prompt

> Design a functional Android mobile UI for MindScroll's new PDF-to-quiz import
> flow. MindScroll is a dark-mode microlearning app whose existing visual system
> is Midnight Violet, Material 3, Inter typography, rounded 12 px cards, violet
> primary actions, compact 16 px screen padding, and accessible secondary text.
> Preserve that system rather than introducing a new brand, gradients, or a
> light theme. Design at a 360 x 800 logical-pixel reference size with safe-area
> spacing and readable touch targets.
>
> Create three primary frames plus supporting states:
>
> 1. AI Settings, opened from the dashboard gear: back arrow, title, API key
>    password field with show/hide action, endpoint field, model field, short
>    local-storage privacy note, Save settings primary button, and Clear API key
>    secondary/destructive action. Include a saved confirmation state.
> 2. Import PDF, opened from the existing bottom navigation: back arrow and
>    title, a prominent single-PDF picker card, selected filename state, study
>    set title field, destination folder dropdown, question-count stepper with
>    default 10 and range 5-20, extraction status, a truncation notice area,
>    Generate questions primary button, and a small AI Settings shortcut.
>    Include loading states for Extracting PDF and Generating questions, plus
>    actionable empty-text, missing-API-key, network, and invalid-response error
>    states.
> 3. Review generated questions: reuse the app's existing study-set editor
>    language with numbered question cards, MCQ and T/F labels, prompt previews,
>    correct-answer previews, edit/delete actions, Add Question, and a Save set
>    app-bar action. Show that this is an unsaved AI-generated draft. Include an
>    empty-draft state and discard-confirmation dialog.
>
> The flow is select PDF, extract on-device, generate MCQ and True/False drafts,
> review/edit/delete, then save once. Do not imply that questions are saved
> before review. Use realistic mobile-learning copy and a sample COMP4521 PDF.
> Keep layouts simple to implement in Flutter using AppBar, Scaffold, Card,
> TextField, DropdownButtonFormField, FilledButton, OutlinedButton, ListView,
> Snackbar, and AlertDialog. Avoid custom illustration, complex charts, nested
> navigation, glass effects, and decorative components that would require
> significant rework. Return neatly named frames and reusable components with
> auto layout and clearly labeled states.

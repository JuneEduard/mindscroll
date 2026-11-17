# MindScroll — Progress Log

> Companion log for the project report. Covers all completed sprints,
> mapped to the proposal tasks. All development was verified with
> `flutter analyze` (0 issues) and the test suite (all passing) at each step.
>
> **Switching AI assistants?** Read [`AI-HANDOFF.md`](AI-HANDOFF.md) first —
> it holds the current state, open items, and the cross-tool handoff log.

## Sprint 3 PDF/AI merged to master (17 Nov)

- Fast-forwarded local `master` from `83d2b71` through `e5b6a19` after the final
  whole-branch review reported READY TO MERGE with no Critical/Important issues.
- Verified the merged deliverable itself: Dart format — 34 files, 0 changes;
  `flutter analyze` — no issues; `flutter test` — **83/83 passing**. The exact
  standard arm64 profile build passed without overrides and produced
  `build/app/outputs/flutter-apk/app-profile.apk`, **41.1 MB** (43,081,094 bytes).
- Removed the feature worktree and branch after verification. Windows initially
  reported a long-path deletion error; the project's normal `flutter clean`
  removed generated deep paths, after which cleanup succeeded. No source or user
  data was deleted by cleanup. No push was performed.
- Native Android/PDF/HTTPS-mock checks and live DeepSeek interoperability remain
  explicitly unverified because no device or user API credentials were available.

## Final review hardening — HTTPS, cancellation and settings lifecycle (17 Nov)

- **HTTPS-only contract:** `AiSettings` now accepts only absolute HTTPS URIs with
  a host. No Android/iOS cleartext traffic setting was enabled. Future device
  end-to-end mock verification will use an HTTPS endpoint.
- **Real timeout cancellation:** `DartIoHttpTransport` owns and tracks an
  `HttpClient` per request. On timeout, the generator aborts/closes active work
  and awaits its termination before surfacing an error, preventing retry overlap.
  Production remains fixed at a 60-second default; tests inject a shorter timeout.
- **AI Settings lifecycle:** fields and Save/Clear are disabled during initial
  loading and mutations, input revisions prevent stale loads from overwriting
  edits, save/clear are serialized, and load/save/clear failures show controlled
  feedback. Controller disposal, key obscuring and clear-only-key behavior remain.
- **Red/green evidence:** the HTTPS test failed because HTTP validated; the
  timeout test failed because the injectable timeout/default were absent; all six
  settings race/failure tests failed on the original screen. A gated delayed
  cancellation test also failed when `await` was temporarily removed, then passed
  with it restored. After the fixes, the combined focused command passed **40/40**.
- **Final host gate:**
  - `/c/Projects/flutter_sdk/flutter/bin/dart format --output=none --set-exit-if-changed lib test`
    — **PASS / exit 0**, `Formatted 34 files (0 changed) in 0.29 seconds.`
  - `/c/Projects/flutter_sdk/flutter/bin/flutter analyze` — **PASS / exit 0**,
    `No issues found! (ran in 6.6s)`.
  - `/c/Projects/flutter_sdk/flutter/bin/flutter test` — **PASS / exit 0**,
    `00:49 +83: All tests passed!` (**83/83 tests**).
- **Independent final rerun:** the controller repeated format, analyze and all
  **83/83 tests** successfully on `f3d8840`, then ran the exact standard arm64
  profile build without overrides. It passed and produced a **50.9 MB** APK
  (53,424,386 bytes). Earlier 40.3 MB entries remain the historical pre-rerun
  build evidence.
- Device and live external API verification remain unrun; host fakes do not prove
  native HTTPS mock interoperability or live DeepSeek compatibility.

## Android built-in Kotlin compatibility fixed (17 Nov)

- **Commit boundary:** `f21ad80` (`Docs: complete Sprint 3 PDF and AI import`)
  was the initial documentation-only commit. Follow-up `7261f08` (`Android:
  enable built-in Kotlin for PDF plugins`) made the Gradle-only production fix
  in `android/gradle.properties` and refreshed the related status documents.
- **Permanent build fix:** `android/gradle.properties` now sets
  `android.builtInKotlin=true`; `android.newDsl=false` remains unchanged. This
  restores Kotlin compilation for `file_picker` without a command-line override.
- **Standard Android build:** the exact command
  `/c/Projects/flutter_sdk/flutter/bin/flutter build apk --profile --target-platform android-arm64`
  — **PASS / exit 0**, with no `-P` override. Output: `√ Built
  build\app\outputs\flutter-apk\app-profile.apk (40.3MB)` (42,279,161 bytes).
- **Host gate after the configuration change:**
  - `/c/Projects/flutter_sdk/flutter/bin/flutter analyze` — **PASS / exit 0**,
    `No issues found! (ran in 4.8s)`.
  - `/c/Projects/flutter_sdk/flutter/bin/flutter test` — **PASS / exit 0**,
    `00:28 +75: All tests passed!` (**75/75 tests**).
- **Android 15 device verification: not run.** APK installation and all native
  PDF/AI device checks remain unverified.
- **Live external API verification: not run (no user credentials supplied)**.
  Host fakes do not establish live DeepSeek compatibility.

## Sprint 3 implementation complete — PDF/AI host verification (17 Nov)

- **Implementation:** the deferred PDF/AI scope is implemented through
  `ba84af5` on `feature/pdf-ai-import`. AI Settings persist an obscured API key,
  endpoint and model through `flutter_secure_storage`. PDF import selects one
  document, extracts embedded text on device, normalizes whitespace, limits the
  request to 60,000 characters with a visible truncation notice, and validates a
  mixed MCQ/True–False response. Generated questions remain isolated in draft
  review for add/edit/delete; only **Save set** performs one transactional SQLite
  insertion and returns the existing `PDF (AI-Generated)` badge. Cancellation and
  failures save nothing. Schema remains v4.
- **Final host gate:**
  - `/c/Projects/flutter_sdk/flutter/bin/dart format --output=none --set-exit-if-changed lib test`
    — **PASS**, 34 files, 0 changes.
  - `/c/Projects/flutter_sdk/flutter/bin/flutter analyze` — **PASS**, no issues.
  - `/c/Projects/flutter_sdk/flutter/bin/flutter test` — **PASS**, **75/75 tests**.
- **Android profile build:** the original Task 8 brief command failed because
  generated Java registration could not find `FilePickerPlugin`. Investigation
  found the Kotlin source in `file_picker 11.0.3`, but no Kotlin compile task
  under `android.builtInKotlin=false`. A one-off command-line override confirmed
  the root cause. The permanent follow-up now sets `android.builtInKotlin=true`
  in `android/gradle.properties` and retains `android.newDsl=false`; the exact
  standard build command passes with no `-P` override and produces
  `build/app/outputs/flutter-apk/app-profile.apk`, **40.3 MB** (42,279,161 bytes).
- **Android 15 device verification: not run.** The documented target is model
  `2201122G`, wireless ADB ID
  `adb-9eb0028f-52LqU1 (3)._adb-tls-connect._tcp`. `adb devices -l` and
  `adb mdns services` returned no devices/services; `adb connect` reported that
  the documented mDNS host could not be resolved. Therefore the APK was not
  installed and no real-PDF or deterministic HTTPS-mock-endpoint device run was
  possible. Secure-settings restart persistence, native picker/extraction,
  truncation display, mixed draft edit/delete, single transactional save, source
  badge, force-stop/relaunch persistence, and empty/scanned PDF behavior all
  remain unverified on device. No user data was changed and no verification
  artifacts were created on a device.
- **Live external API verification: not run (no user credentials supplied)**.
  The 75 host tests use fakes and do not establish live DeepSeek compatibility.
- **Cleanup:** only line-ending-only diffs in
  `linux/flutter/generated_plugin_registrant.h` and
  `windows/flutter/generated_plugin_registrant.h` produced by this verification
  were restored. Substantive generated plugin registrations from Task 7 remain.
- **Sprint 4:** not started.

### Figma prompt and barebones-first strategy

Kimi Code CLI prepared the following Figma AI prompt during the approved design
phase. The implementation deliberately used the existing Midnight Violet theme,
Inter, Material controls, safe areas and single-column layouts first, reusing the
set editor rather than adapting a new visual design. This barebones-first
boundary keeps behavior and tests stable for a later Figma-only visual pass and
avoids redesigning unrelated screens.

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

## Sprint 3 completion — PDF/AI design approved (17 Nov)

- The user resumed the deferred PDF extraction and AI question-generation scope
  and approved direct, on-device processing: `file_picker` + MIT-licensed
  `read_pdf_text`, a DeepSeek-compatible chat-completions request without a
  backend, and locally persisted settings via `flutter_secure_storage`.
- AI Settings will hold the API key, endpoint and model. Generated MCQ and T/F
  questions will remain an in-memory draft for add/edit/delete review in the
  existing set editor; only **Save set** will persist the PDF/AI set and its
  questions together. No SQLite schema change is required.
- The first import/settings UI will be barebones, using the existing Midnight
  Violet theme and Material components so a later Figma pass can refine visuals
  without reworking behavior. OCR, a backend proxy and unrelated screen
  redesigns are outside this scope.
- Approved design and the Figma AI generation prompt:
  [`2026-11-17-pdf-ai-import-design.md`](superpowers/specs/2026-11-17-pdf-ai-import-design.md).
- Pre-implementation baseline on merged `master`: `flutter analyze` — no
  issues; `flutter test` — **37/37 passing**. Implementation and its
  verification results will be logged separately after completion.

## Launch migration recovery (08 Nov)

- **Root cause:** a device database marked as schema v3 already contained the
  v4 `folder_id` and `content_json` note columns. The unconditional v3→v4
  migration threw `DatabaseException(duplicate column name: folder_id)` while
  `LibraryController.load()` ran before `runApp()`, leaving a white screen.
- **Fix:** the v4 upgrade now reads `PRAGMA table_info(notes)` and adds each
  column only when missing. No other screen or schema behavior changed.
- **Regression coverage:** a hand-built v3 database with both v4 columns and an
  existing note reproduced the exception before the fix and opens without data
  loss after it. Final Dart format check: 20 files, 0 changes; `flutter
  analyze`: no issues; `flutter test`: **37/37 passing**.
- **Android 15 device verification:** the 35.8 MB arm64 profile APK installed
  successfully and relaunched to the dashboard with no Flutter/AndroidRuntime
  exception. The database advanced to v4 and the existing note retained its
  title and body.

## Note-authoring redesign and verification (08 Nov)

- **Editor redesign:** `NoteEditorScreen` now follows the archived Figma
  layout in the Midnight Violet dark theme, with **No folder** as the default,
  optional folder selection, live word count, save-in-place confirmation and a
  Quill toolbar for inline and block formats. Other screens and the Figma
  archive were not changed.
- **Dependency:** `flutter_quill: ^11.5.1` resolved to **11.6.0**;
  Flutter/Quill localization delegates are registered in `lib/main.dart`.
- **Persistence:** notes carry nullable `folderId` and `contentJson` in
  addition to the plain-text body. Quill Delta JSON preserves formatting;
  SQLite **schema v4** adds `folder_id` (`ON DELETE SET NULL`) and
  `content_json`. Folder deletion preserves notes as No folder, and the v3→v4
  migration retains existing note fields.
- **Host checks:**
  - `/c/Projects/flutter_sdk/flutter/bin/dart format --output=none --set-exit-if-changed lib test`
    — **20 files, 0 changes**.
  - `/c/Projects/flutter_sdk/flutter/bin/flutter analyze` — **No issues found!**
  - `/c/Projects/flutter_sdk/flutter/bin/flutter test` — **36/36 passing**.
  - `/c/Projects/flutter_sdk/flutter/bin/flutter build apk --profile --target-platform android-arm64`
    — succeeded for the original verification (`app-profile.apk`, 30.1 MB) and
    again after the editor fixes (40.5 MB).
- **Android 15 device evidence (2201122G):** installed with
  `adb -s 'adb-9eb0028f-52LqU1 (2)._adb-tls-connect._tcp' install -r build/app/outputs/flutter-apk/app-profile.apk`.
  The pre-launch database was v3 with one existing note and two folders;
  relaunch produced v4 columns while the SHA-256 of all legacy note fields
  remained `a9abab33a9231451c8d088f6c93d176ac307d04f325b4f4b9e03d96255e50e30`.
  Created `Task4 Rich Note` in COMP4521 with three words, bold on “block” and
  a heading block. Two saves reused note ID `note-1794077465749354` (two total
  notes, no duplicate); reopening retained content, folder and formatting.
  Deleted only this verification note; final database contained the original
  note with the same legacy-field hash. Filtered Flutter/AndroidRuntime error
  logs were empty.
- **Focus/IME follow-up resolved:** both behaviors were real defects. In
  `flutter_quill` 11.6.0, `QuillEditor.basic` creates a new `FocusNode` and
  `ScrollController` when none are supplied. Each document update called
  `setState`, replacing the focused node on every character and returning input
  to the title. The toolbar’s `Scaffold.bottomNavigationBar` also had no
  view-inset padding, leaving it behind the IME. Regression tests failed before
  the fix on changed focus-node identity and toolbar bottom `776.0` versus the
  required maximum `500.0`, then passed after `NoteEditorScreen` owned and
  disposed stable node/controller instances and added bottom view-inset
  padding. On the fixed profile build, consecutive soft-keyboard taps and text
  injection retained body focus, the Bold button remained above the IME, and
  `abc continuous bold` saved and reopened with `bold` still formatted. Only
  this verification note was deleted; the original device note remains.

## Sprint 3 (11 Nov – 17 Nov) — Notes; PDF/AI deferred

> Initial scope (superseded by the rich-note redesign above): skip PDF
> extraction and AI question generation for now; implement note creation first.
> The initial implementation used standalone plain-text notes outside folders;
> optional folder linking and rich text were delivered in the later redesign.

### ✅ Note Creation (bottom-nav Notes tab)

- **Model** (`lib/models/note.dart`): standalone `Note` with title, body and
  real `createdAt`/`updatedAt` timestamps (unlike `StudySet.lastReviewed`).
- **Schema v3**: `notes` table; `onUpgrade` creates it for existing installs
  (chained with the v1→v2 migration). Repository interface + SQLite +
  in-memory implementations extended (`loadNotes` ordered by
  `updated_at DESC`, insert/update/delete).
- **UI** (`lib/views/notes_screen.dart`): the bottom-nav Notes index now
  swaps the dashboard body to a notes list (in-place tab, not a pushed
  route). Cards show title, 2-line body preview, relative edited label
  (today/yesterday/date); overflow menu with Edit and Delete (confirmation).
  Empty state matches the folder empty state. `NoteEditorScreen` has title +
  expanding multi-line body, Save in the app bar, untitled notes default to
  "Untitled note"; controllers follow the dispose-in-own-dispose pattern.
- Import PDF bottom-nav entry remains a placeholder snackbar.

### Verification (Sprint 3 so far)

- `flutter analyze` — **No issues found!**
- `flutter test` — **23/23 passing**: +notes tab create/edit/delete widget
  flow, notes SQLite round-trip (incl. `updated_at` bump semantics), and a
  hand-built v2 → v3 migration test.
- On-device profile-build smoke test (Android 15): notes tab + editor.

## Sprint 2 (04 Nov – 10 Nov) — Offline storage & editing

### ✅ Task 2.2 — SQLite Offline Storage (`lib/data/`)

- **Schema** (`sqlite_library_repository.dart`): `folders` → `study_sets`
  → `questions` with foreign keys and `ON DELETE CASCADE`; question options
  stored as JSON; `created_at` orders sets most-recent-first; `PRAGMA
  foreign_keys = ON` per connection via `onConfigure`. (v1 shipped first;
  v2 added the question `type` column — see the T/F follow-up below.)
- **Repository pattern**: `LibraryRepository` interface with two
  implementations — `SqliteLibraryRepository` (sqflite, production) and
  `InMemoryLibraryRepository` (hermetic widget tests). The Sprint 1 mock
  content moved to `seed_content.dart` and now seeds the DB on first launch.
- **Persistence verified on the host** via `sqflite_common_ffi` round-trip
  tests: CRUD survives closing/reopening the database (simulated restart);
  folder delete cascades to sets and questions.
- **Offline-first startup**: `main()` awaits `LibraryController.load()` before
  the first frame, so the UI never renders a loading state.

### ✅ Task 2.1 — Edit/Delete Sets, Folders and Questions

- **Architecture change**: the dashboard's widget-state lists were replaced
  by a shared `LibraryController` (`ChangeNotifier`, native state management
  preserved). Dashboard, folder detail and the set editor all listen to it —
  mutations write through to SQLite and update every screen at once.
- **Study sets**: overflow menu on `StudySetCard` — Rename (via `CreateSheet`
  in its new rename mode), Edit questions, Delete (confirmation dialog
  reports the question cascade).
- **Folders**: long-press a folder card (dashboard) or the ⋯ button (folder
  detail) → Rename / Delete. Folder delete **cascades** to its sets and
  questions after a confirmation dialog that reports how many sets go with
  it; deleting from the folder detail screen pops back to the dashboard.
- **Question editor** (`lib/views/set_editor.dart`): per-set question list
  (number, category, correct-answer letter) with edit/delete actions and an
  add/edit form (category, prompt, four options, correct-answer
  `SegmentedButton`, explanation; validates prompt + all options filled).
  Form screens own and dispose their own `TextEditingController`s (the
  Sprint 1 `_dependents.isEmpty` pattern).
- Models stayed immutable; `copyWith` added for edit flows. IDs are
  microseconds-epoch strings (`set-…`, `q-…`, `folder-…`).

### ✅ Follow-up: Session Summary End Screen (swipe up on the last question)

- The reel's `PageView` has one extra page after the last question —
  swiping up snaps to a session summary instead of requiring the ✕ button.
  The last question's explanation hint changes to "Swipe up to finish".
- `QuizController` now keeps per-session state alongside the per-question
  state: a `pageIndex → wasCorrect` results map (written in the guarded
  `selectAnswer`) and a start timestamp; `restartSession()` clears both.
- Metrics on the summary: score ring (correct/total), answered count
  (skips are listed, not silently counted as wrong), session time and
  average seconds per answered question.
- **Review missed questions**: incorrect/skipped questions are listed;
  tapping one jumps the feed back to that card for another attempt.
  **Restart set** replays from Q1; **Back to dashboard** pops the route.
- Reaching the summary fires `onCompleted` once per session →
  `LibraryController.markReviewed()` persists `last_reviewed` to SQLite and
  the dashboard tile updates live. (Still a display string; a real timestamp
  column is Sprint 4 / schema v2.)

### ✅ Follow-up: True/False Question Type

- `Question.type` (`QuestionType.mcq` / `QuestionType.trueFalse`); T/F
  questions carry exactly two options (`["True", "False"]`, correctIndex
  0/1), so the reel feed and session summary needed no changes.
- **Schema v2**: `questions.type TEXT NOT NULL DEFAULT 'mcq'`, with an
  `onUpgrade` migration (`ALTER TABLE … ADD COLUMN`) so existing v1 installs
  keep their data; migration covered by a host-side test that builds a v1
  database by hand and reopens it through the repository.
- Editor form: question-type `SegmentedButton`; T/F hides the four option
  fields (validation only requires the prompt) and swaps the correct-answer
  selector to True/False; switching from MCQ resets an out-of-range correct
  index. Question tiles show a `· T/F` suffix and "Answer: True/False".
- Fixed the latent RangeError when re-editing a 2-option question (option
  controllers now guard on the existing list's length); regression-tested.

### Verification (Sprint 2 final state)

- `flutter analyze` — **No issues found!**
- `flutter test` — **20/20 passing**: the 5 Sprint 1 tests (re-based onto the
  seeded in-memory repository) + rename set, delete set, folder cascade
  delete, add question, delete question, 2 SQLite persistence round-trips,
  3 session-summary widget flows (summary metrics, review-missed jump,
  restart), a `markReviewed` write-through test, T/F create + re-edit, T/F
  reel rendering, T/F SQLite round-trip, and the v1→v2 migration test.
- On-device profile-build smoke test (Android 15, wireless adb): first-launch
  DB seed + dashboard render + force-stop/relaunch persistence verified;
  v1→v2 migration verified by upgrading the installed app in place.

## Sprint 1 (28 Oct – 03 Nov)

## Proposal Task Mapping

### ✅ Task 1.1 — 60-FPS Vertical Snap-Scrolling Feed Engine (`lib/views/reel_quiz_feed.dart`)

- Full-screen `PageView.builder(scrollDirection: Axis.vertical)` reel with
  page snapping; lazily builds only the visible card (+1 buffer) to hold 60 FPS.
- Responsive quiz cards: progress header (bar + `n / total`), category chip,
  question prompt, four A–D option tiles.
- **Sub-50ms selection logic** (`QuizController.selectAnswer`):
  - Selection lock via guard clause (`if (_answered) return;`) — re-taps are
    dropped with zero rebuilds; taps also inert at the widget layer (`onTap: locked ? null : onTap`).
  - `HapticFeedback.mediumImpact()` fires **before** the state update (non-blocking).
  - Correct option → `#1B3E2B` background + `#4CAF50` border; incorrect pick →
    `#3E1B1B` background + red border; correct answer also revealed after a wrong pick.
  - Sliding explanation overlay (`AnimatedPositioned`, 320ms `easeOutCubic`),
    wrapped in `IgnorePointer` so vertical swipes pass through to the `PageView`.
  - **Auto-reset**: `onPageChanged → controller.onPageChanged(index) →
    resetQuestion()` — every freshly-snapped card starts unlocked.
- Top AppBar `Icons.close` pops back to the dashboard.
- Business logic kept in `lib/controllers/quiz_controller.dart`
  (native `ChangeNotifier`, MVVM); 15 mock questions across 5 sets.

### ✅ Task 1.2 — Home Dashboard (`lib/views/dashboard.dart`)

- Figma-prototype UI adapted into the project: header (22pt Inter title,
  `🔥 5 Day Streak` pill `#352319`/`#FF6D00`, settings gear), **My Study
  Folders** section, **Recent Study Sets** section, fixed 64px bottom action
  bar (Home / Notes / Import PDF) with custom Figma SVG icons.
- Purple Material 3 dark theme via the centralized `lib/theme/mindscroll_theme.dart`
  ("Midnight Violet" `ColorScheme` + Inter `TextTheme`); views read
  `Theme.of(context).colorScheme` roles — no hardcoded hex in views.
- Tapping **▶ Start** on any study set pushes `ReelQuizFeed` (empty sets show
  a guard snackbar instead of an empty screen).

### ✅ Follow-up Features (post-prototype UI updates)

- **Study folder creation** ("+ New Folder") and **manual study set creation**
  ("+ Create Study Set") via modal bottom sheet (`lib/views/create_sheet.dart`).
- **2-row horizontally scrollable folder grid** — horizontal `GridView`,
  120px rows / ~180px cards.
- **Folder detail screen** (`lib/views/folder_detail.dart`, from Figma v2):
  header card with 📁 tile, live Study-sets / Questions metrics, in-folder set
  list, empty-folder state, in-folder set creation; shares the dashboard's
  live list so counts refresh on return.
- Source badges on set tiles: `Form-Created` (gray) / `PDF (AI-Generated)` (purple).

## Engineering Log — Bugs Found & Fixed

1. **Folder card overflow ("BOTTOM OVERFLOWED")** — root cause: fixed pixel
   budgets (`mainAxisExtent` / `SizedBox` + `Spacer`) vs font-metric-dependent
   content. Fixed by switching to content-sized layouts (half-width column
   grid, then horizontal grid with verified row headroom). Also caught the
   same bug class inside the Figma Make exports themselves.
2. **`'_dependents.isEmpty': is not true` crash on dialog/sheet Cancel** —
   root cause: `TextEditingController` disposed from `showDialog(...).then()`
   while the exit animation kept the `TextField` alive. Fixed with the
   "dialog/sheet owns its controller" pattern (dispose in own `dispose()`);
   regression-tested.
3. **Horizontal `GridView childAspectRatio` inversion** — Flutter defines it
   as *cross-axis ÷ main-axis* (height ÷ width for horizontal grids), not
   width ÷ height; produced 66px-wide cards and 80px overflows. Diagnosed with
   a render-tree geometry probe.
4. **Figma export regressions repaired during adaptation**: dispose-after-await
   pattern, fixed-extent grids, and regex-parsed question counts (replaced
   with real model data).
5. **Reel feed grey screen + swipe jank (major)** — root cause:
   `AnimatedPositioned` (a `Positioned`/`ParentDataWidget`) was wrapped in
   `IgnorePointer`, violating the Positioned-must-be-direct-Stack-child rule.
   Debug builds showed a red error screen; profile/release builds silently
   rendered Flutter's grey error placeholder over the whole route, and the
   per-layout-pass exception caused severe jank while swiping. Fixed by
   making `AnimatedPositioned` the direct `Stack` child (IgnorePointer
   inside it). Diagnosed end-to-end via adb screenshots + widget-tree dump;
   verified on device with the performance overlay (raster avg 12.3 ms →
   8.7 ms, UI avg ~1 ms). Regression-tested (layout without exceptions,
   answer lock, swipe reset).
6. **Create sheet keyboard lag** — logcat showed ~40 IME animation frames, each
   triggering viewport-metrics updates; with the Scaffold default
   `resizeToAvoidBottomInset: true`, the whole dashboard (CustomScrollView +
   shrinkWrap grids) relaid out on every frame. Fixed with
   `resizeToAvoidBottomInset: false` on the dashboard and folder detail (the
   sheet lifts itself above the keyboard via its own viewInsets padding).

## Architecture & Constraints

- **State management: strictly native Flutter** — `StatefulWidget` +
  `ChangeNotifier` only. Removed unused third-party state-management
  packages that had been accidentally added to `pubspec.yaml`; only UI
  packages (`flutter_svg`, bundled Inter fonts) remain.
- MVVM: models in `lib/models/`, ViewModel in `lib/controllers/`, views in
  `lib/views/`.
- Shared widgets extracted: `CreateSheet`, `StudySetCard` (used by dashboard
  and folder detail).

## Verification (final state)

- `flutter analyze` — **No issues found!**
- `flutter test` — **5/5 widget tests passing**:
  dashboard renders per Figma design; cancelling create sheets does not throw
  (regression); tapping a folder opens its detail screen; creating a folder
  adds it to the grid; reel feed lays out without exceptions and answers
  correctly (regression for the `ParentDataWidget` bug).
- Live runtime verified via VM-service integration (widget inspector + memory).

## Tooling

- `tool/figma_sync.dart` — Figma REST API design-token sync (colors/text
  styles → `lib/design_tokens.dart`); avoids repeated manual zip downloads.
- `Figma/` exports gitignored (design snapshots, not app source).

## AI Tool Usage Log

> This section is maintained as an ongoing record. It is updated every time
> progress is logged, per the project's AI-usage documentation requirement.

### Sprint 3 (11 Nov – 17 Nov)

**Kimi Code CLI (AI coding assistant)**
- Completed the final-review hardening wave test-first: HTTPS-only validation,
  awaited active-request cancellation with retry coverage, and guarded AI
  Settings loading/save/clear with delayed-store and failure tests. Updated the
  approved spec, README, handoff and Task 8 notes; final host suite is **83/83**.
- Implemented the approved PDF/AI design task-by-task with test-first focused
  suites: validated secure/in-memory settings stores, PDF selection and text
  preparation, DeepSeek-compatible transport and strict mixed-question parsing,
  atomic repository insertion, barebones AI Settings, isolated draft editing,
  and the complete import route/navigation. Increased the host suite from
  **37 to 75 tests**; final format and analysis checks are clean.
- Prepared the full Figma AI prompt quoted in the Sprint 3 completion entry
  above, covering AI Settings, import/loading/error states and draft review.
  Followed the agreed **barebones-first** strategy: existing theme and Material
  components, no unrelated visual redesign, and a later Figma pass limited to
  presentation rather than behavior.
- Resolved the confirmed Android build compatibility issue by changing only
  `android.builtInKotlin` to `true`, retaining `android.newDsl=false`. Verified
  the exact standard profile build with no override, clean analysis and all 75
  tests; device and live external API checks remained unrun.
- Performed the initial Task 8 verification and documentation-only commit, with
  no production-code changes in that commit. Diagnosed the profile-build failure as AGP/Kotlin compatibility that
  omitted `file_picker` Kotlin compilation, verified a one-command built-in
  Kotlin override, and built the 40.3 MB profile APK. Recorded the unavailable
  wireless device and absent live credentials explicitly; did not claim native
  device or external-service verification.
- Resumed the deferred PDF/AI scope, compared on-device and backend approaches,
  and documented the user-approved architecture in the PDF/AI import design
  spec. Prepared a Figma AI prompt for AI Settings, PDF import states and draft
  review; agreed to implement a barebones themed UI first to reduce later
  design-adaptation effort. No implementation verification is claimed by this
  design-log entry.
- Initial implementation (superseded by the later rich-note redesign):
  standalone plain-text notes with a `Note` model, SQLite schema v3 + chained
  migration, repository and `LibraryController` CRUD, the Notes bottom-nav tab
  and the note editor form.
- Tests: 20 → 23 (notes tab flow, notes round-trip, v2→v3 migration).
- Diagnosed and fixed Quill focus-node replacement and IME toolbar obstruction;
  added regression tests (32 → 34) and verified continuous soft-keyboard input,
  toolbar formatting, save/reopen and cleanup on the Android profile build.
- Final review: committed required generated plugin registrations, added legacy
  null-Delta save coverage and v3→v4 schema assertions (34 → 35 tests), and
  clarified that the standalone plain-text implementation was superseded.
- Post-merge fix: added a deterministic same-day 10:42 regression test and
  changed only the note metadata `Row` to `Wrap` after reproducing its 11px
  two-digit-hour overflow; final suite is 35 → 36 tests.
- Initial scope note (superseded): PDF extraction and AI question generation
  remain deferred by user decision; notes were initially standalone plain text,
  while the later redesign added optional folders and Quill rich text.

### Sprint 2 (04 Nov – 10 Nov)

**Kimi Code CLI (AI coding assistant)**
- Designed and implemented the SQLite data layer: schema v1 with FK cascade
  deletes, `LibraryRepository` interface + `SqliteLibraryRepository`
  (sqflite) + hermetic `InMemoryLibraryRepository` for tests, first-launch
  seeding from the former mock content.
- Introduced the shared `LibraryController` (ChangeNotifier) and migrated the
  dashboard and folder detail off widget-state lists, preserving the
  project's native-state-management constraint.
- Built the Sprint 2 editing UI: study-set overflow menu, rename-mode
  `CreateSheet`, folder rename/delete with cascade confirmation, and the
  question editor (`set_editor.dart`) with a validated add/edit form.
- Extended the test suite from 5 to 12 tests: edit/delete widget flows and
  SQLite persistence round-trips via `sqflite_common_ffi`; diagnosed a test
  hit-test failure caused by the default 800x600 test viewport clipping the
  card menu behind the bottom navigation bar (fixed with a phone-sized
  viewport in the affected tests).
- Built the session-summary end screen: extra `PageView` page after the last
  question, per-session results/timing in `QuizController`, score ring +
  answered/time metrics, review-missed jump-back, restart, and
  `markReviewed` write-through to SQLite.
- Added the True/False question type: `QuestionType` in the model, schema v2
  with an onUpgrade migration, type selector + T/F-specific form in the
  question editor, and tests (T/F create/re-edit, reel rendering, SQLite
  round-trip, v1→v2 migration).
- Verification: `flutter analyze` (0 issues), `flutter test` (20/20),
  on-device profile-build smoke test.

### Sprint 1 (28 Oct – 03 Nov)

**Figma Make (Figma AI)**
- Generated the dashboard prototype UI from natural-language design
  specifications (header, folder grid, study set cards, bottom navigation).
- Re-exported updated designs (v2) adding the folder detail screen; exported
  SVG icon assets reused in the app.

**Kimi Code CLI (AI coding assistant)**
- Scaffolded Sprint 1 deliverables from specification: quiz reel feed
  (`PageView` engine, selection lock, haptics, explanation overlay),
  dashboard, folder detail screen, shared widgets.
- Diagnosed and fixed bugs: fixed-height overflow root cause, the
  `_dependents.isEmpty` controller-dispose crash, horizontal `GridView`
  `childAspectRatio` semantics.
- Adapted Figma Make code exports into the project's MVVM architecture and
  native state management (all business logic in `ChangeNotifier`
  controllers).
- Performance work: identified `google_fonts` runtime network fetches as the
  cause of UI lag during creation flows; migrated to locally bundled Inter.
- Built tooling: VM-service probe for live widget-tree/memory inspection,
  Figma REST design-token sync script.
- Verification: maintained `flutter analyze` (0 issues) and widget test suite
  across all changes.
- **Performance debugging (lag report)**: connected to the app's VM service,
  enabled the on-screen performance overlay remotely, captured adb
  screenshots while reproducing, isolated a `ParentDataWidget` violation as
  the cause of the reel grey screen + swipe jank, and verified the fix
  on-device (raster 12.3 → 8.7 ms/frame, UI ~1 ms/frame).

**Claude Code (AI coding assistant)**
- Picked up Kimi's in-progress centralized-theme refactor and fixed the
  build failure blocking the debug launch: the current Flutter SDK's
  `ThemeData.cardTheme` / `dialogTheme` accept `CardThemeData` /
  `DialogThemeData`, so the old `CardTheme` / `DialogTheme` constructors no
  longer type-check. Migrated both in
  `lib/theme/mindscroll_theme.dart`; `flutter analyze` (0 issues) and the
  widget suite (5/5 passing, including the reel regression test) pass again.
- Committed the theme progress as `b0dd9a1` (centralized Midnight Violet M3
  theme, theme-role colors in views, edge-to-edge insets) using the project's
  existing commit-message style.

**Kimi Code CLI (AI coding assistant)**
- Completed the `reel_quiz_feed.dart` theme-role conversion (option tiles,
  progress header, category chip, explanation card →
  `Theme.of(context).colorScheme`), removing the last hardcoded hex from the
  views. Kept the pedagogical answer-feedback green/red as documented named
  constants.
- Reconciled `README.md` and this log with the Midnight Violet theme
  (dropped stale `AppColors` palette references, corrected the test count to
  5/5); refreshed `docs/AI-HANDOFF.md` for the next assistant.
- Verified `flutter analyze` (0 issues) and `flutter test` (5/5 passing).

### Verification status of AI-generated code

All AI-generated code was compiled, statically analyzed, executed and
widget-tested before acceptance; no code was committed without passing
`flutter analyze` and `flutter test`.

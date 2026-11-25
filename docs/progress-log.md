# MindScroll — Progress Log

> Companion log for the project report. Covers all completed sprints,
> mapped to the proposal tasks. All development was verified with
> `flutter analyze` (0 issues) and the test suite (all passing) at each step.
>
> **Switching AI assistants?** Read [`AI-HANDOFF.md`](AI-HANDOFF.md) first —
> it holds the current state, open items, and the cross-tool handoff log.

## Sprint 4 — Daily streak tracker (25 Nov)

- **Scope:** implemented the approved
  `docs/superpowers/plans/2026-11-25-streak-tracker.md` with
  **subagent-driven development**: five TDD tasks (calendar-day model, Shared
  Preferences store, controller, completion wiring, dashboard pill and details
  sheet), each by a fresh implementer and an independent reviewer, then this
  final verification/documentation task. The only new dependency is
  `shared_preferences: ^2.5.6` (resolved 2.5.6).
- **Completion trigger:** the existing `ReelQuizFeed.onCompleted` callback fires
  once when the session summary is reached. Both entry points — quiz start on
  the dashboard and in folder detail — now also call
  `widget.streak.recordSessionCompleted()`; `markReviewed` still persists
  `last_reviewed` as before.
- **Calendar-day rules:** `Streak` compares local dates at midnight
  (`DateTime(y, m, d)`), so time-of-day and DST transitions cannot move a
  boundary. The first completion starts a 1-day streak; a completion on the
  next calendar day increments current and longest; a same-day repeat returns
  the identical instance, so the controller neither notifies nor writes; a
  missed day resets the current display to 0 (`currentOn`) while the stored
  longest is preserved (`longestOn` returns the larger of stored and active). A
  future `lastCompletedDate` (device clock rollback) stays active rather than
  losing the streak, and a completion on or before that future date is a no-op,
  so a corrected clock cannot double-count. The controller takes an injectable
  `DateTime Function()? now` for deterministic tests; production uses
  `DateTime.now`.
- **Persistence:** `SharedPreferencesStreakStore` writes `streak_current`
  (int), `streak_longest` (int) and `streak_last_completed` (a `YYYY-MM-DD`
  string). Loading is tolerant: missing, wrong-type or negative integers read
  as 0; a missing/wrong-type date reads as null; `DateTime.tryParse` plus a
  format round-trip rejects values Dart would normalize instead (e.g.
  `2026-02-30`); a null date removes the key on save. `InMemoryStreakStore`
  backs tests and the startup fallback: `_buildStreakStore()` catches a
  Shared Preferences plugin failure, logs it, and runs the session with an
  in-memory streak so startup is never blocked.
- **UI:** the dashboard pill (`Key('streak-pill')`) shows
  `🔥 Start your streak` at 0 and `🔥 N Day Streak` otherwise, has a minimum
  48×48 target, and opens `StreakDetailsSheet`: `Your streak`, the count or
  `No active streak yet`, today status (`Studied today` / `Not studied yet
  today` plus `Finish a quiz set to count today.`), `Longest streak` (singular
  `1 day`), the calendar-day explainer and `Got it`. The pill and sheet both
  listen to the `StreakController`.
- **Red/green evidence (task reports):** model **9/9**, store **7/7**,
  controller **6/6**, completion wiring focused suites **81** (wiring, widget
  and import suites), dashboard pill/sheet focused **35/35**. Each task wrote
  its tests first; the reports record the intended failures before the
  implementation passed.
- **Final review hardening:** the whole-branch review returned **READY TO
  MERGE** with no Critical/Important findings. Its cheap hardening items were
  then applied and re-reviewed cleanly: both wiring tests now also assert
  `markReviewed` persisted the review label; the zero-state sheet, `Got it`
  dismissal, `1 day` singular, exact explainer and raw `YYYY-MM-DD` storage
  format are pinned; the pill and longest-streak row gained large-text guards
  (single-line ellipsis and an expanded label); the README model tree and
  handoff commit anchors were clarified.
- **Header correction (26 Nov, user-reported):** the pill's `Container`
  combined `alignment` with bounded min/max constraints, so it expanded to
  **180×76** — half the header width and the full row height — while its label
  was only about 111×12. That left the title 88dp and wrapped `MindScroll` to
  two lines. The coloured pill now shrink-wraps to about **131×28** inside a
  transparent **131×48** hit area (48dp target preserved), and the title is
  single-line with ellipsis. A regression loading the bundled Inter fonts
  failed at 180 wide before the fix and passes at 131×48 with a 26dp
  single-line title afterwards.
- **Final gate (26 Nov):** `dart format lib test` — 47 files, 0 changes; the
  `--set-exit-if-changed` check exited 0 with 0 changes; `flutter analyze` —
  **No issues found!**; `flutter test` — **187/187 passing** (155 previous + 32
  streak tests: model 9, store 7, controller 6, widgets 10). The gate initially
  surfaced one `prefer_initializing_formals` info in
  `streak_controller.dart`; a behavior-preserving `required this._store`
  initializing formal (public `store:` call sites unchanged) was committed
  separately.
- **Android evidence:** the standard
  `flutter build apk --profile --target-platform android-arm64` succeeded with
  no `-P` override and produced a **53.1 MB** APK (55,715,104 bytes), rebuilt
  after the final hardening and again after the header correction; `adb
  install -r` reported **Success** at 01:16 and the app data was preserved
  (`firstInstallTime` unchanged at 2026-11-08). The device was unlocked during
  this check (`mAwake=true`, `isKeyguardShowing=false`), and the dashboard
  header (single-line title, compact pill) and the details sheet were visually
  confirmed. The single daily increment, relaunch persistence and `Studied
  today` checks were not exercised to avoid altering the user's streak data and
  remain **unverified** on device. The installed app launched with no
  Flutter/AndroidRuntime errors in the filtered log. No live AI request was
  made.
- **Data safety:** SQLite remains **schema v4**; no migration was added and no
  saved rows were migrated or rewritten. Streak state is separate in Shared
  Preferences. Nothing was pushed.
- **Dependency/registrants:** `shared_preferences: ^2.5.6` resolved to 2.5.6
  (`shared_preferences_android` 2.5.5, `shared_preferences_foundation` 2.6.2,
  `shared_preferences_linux` 2.4.1, `shared_preferences_platform_interface`
  2.4.2, `shared_preferences_web` 2.4.3, `shared_preferences_windows` 2.4.1).
  The iOS `GeneratedPluginRegistrant.m` and macOS
  `GeneratedPluginRegistrant.swift` updates were committed with the store; the
  Linux/Windows generated registrants remained line-ending-only and were left
  out of all commits.

## Math rendering and LaTeX generation (18 Nov)

- **Scope:** implemented the approved
  `docs/superpowers/specs/2026-11-18-math-rendering-design.md` and its plan with
  **subagent-driven development**: four implementation tasks, each by a fresh
  implementer followed by an independent reviewer, then this final verification
  task. No schema or data migration was added; saved rows are untouched.
- **Device evidence:** a database inspection of the on-device `mindscroll.db`
  found **7 questions** with the word `integral` (e.g.
  `c12 = [integral from t1 to t2 of f1(t)f2(t) dt] / ...`), **7 questions**
  with Unicode math (`∫` and Greek letters, e.g.
  `a0 = ∫_{t0}^{t0+T0} f(t)dt`), and **0 questions** with LaTeX (`\int`,
  `\frac`, `\sqrt`, `$...$`). The app was rendering stored text faithfully;
  both a renderer and an AI formatting instruction were missing.
- **Dependency:** added `flutter_math_fork: ^0.7.4` (pure Dart, no WebView or
  native setup), which resolves on Flutter 3.47.8 and brings `tuple 2.0.2`,
  `nested 1.0.0` and `provider 6.1.5+1` transitively. `provider` is used
  internally by `flutter_math_fork` for its math mode; the app's own state
  remains native `ChangeNotifier`. No other dependency was added.
- **Rendering:** `lib/services/math_text_parser.dart` (pure parser plus legacy
  normalizer) and `lib/views/math_text.dart` (`MathText`). Plain-only input
  returns a normal `Text`, so existing plain-text UI and `find.text` assertions
  are unchanged; inline `$...$` renders through a `WidgetSpan`; display
  `$$...$$` renders as a centred block; malformed LaTeX falls back to the raw
  segment without throwing. `MathText` is used in the quiz reel (prompt, every
  option label and the explanation), the session-summary missed-question
  prompt, and the set-editor question prompt plus the correct/answer line.
  Answer letters, category/type labels and editor `TextField`s stay plain by
  design.
- **Display-time normalizer:** runs inside `parseMathText` only when the text
  has no `$`; it is pure, deterministic, idempotent and never writes to the
  database. Rules in order: leave delimited text unchanged; map the observed
  `∫ over one period` phrase to `\int_{\text{one period}}`; wrap a whole
  formula-like string when it has no sentence end and no ordinary prose words
  outside the allowed math terms; convert word-form integrals
  (`integral from A to B of BODY`, `integral of BODY from A to B`,
  `integral of BODY`); then convert Unicode/Greek symbols, function names,
  letter-digit subscripts and differentials inside the math span. Examples:
  `a0 = ∫_{t0}^{t0+T0} f(t)dt` → `$a_0 = \int_{t_0}^{t_0+T_0} f(t)\,dt$`;
  `The integral of f1(t) equals the integral of f2(t)` →
  `The $\int f_1(t)$ equals the $\int f_2(t)$`; `T0 when n=m` and `Which
  widget cannot change its configuration once it is built?` pass through
  unchanged.
- **AI prompt:** `_buildSystemPrompt` in `lib/services/question_generator.dart`
  now requires LaTeX for the prompt, every option and the explanation — inline
  `$...$`, display `$$...$$`, commands such as `\int`, `\frac`, `\sqrt`,
  `\sum`, `\infty`, `\omega`, `\pi`, `\tau`, `\alpha`, and limits
  `\int_{a}^{b}` — and forbids word-form operations, raw `^{...}`/`_{...}`
  outside math, and environments/packages. New generations store LaTeX in the
  existing fields; no schema or parser-validation change.
- **Red/green evidence:** focused suites first failed for the intended reasons
  (missing parser symbols; missing `MathText`; zero `Math` widgets in the four
  read views; the absent LaTeX clause in the system prompt), then passed.
  Final focused results: parser/normalizer **22/22**, `MathText` widget
  **6/6**, read-view rendering **4/4**, generator **17/17**.
- **Final whole-branch review fixes:** protected existing LaTeX commands from
  the converter, made prose `∫ over one period` an inline span, added
  prose-word and balanced-body guards to the word-integral rules, corrected
  escaped-dollar handling inside math and display-math fallback delimiters, and
  corrected the recorded test counts. Re-verified after the fixes.
- **Final gate:** `dart format lib test` — 39 files, 0 changes; the
  `--set-exit-if-changed` check exited 0 with 0 changes; `git diff --check`
  reported only LF→CRLF notices; `flutter analyze` — **No issues found!**;
  `flutter test` — **155/155 passing**. No live AI request was made.
- **Android evidence:** the standard
  `flutter build apk --profile --target-platform android-arm64` succeeded with
  no `-P` override and produced a **52.5 MB** APK (55,081,987 bytes; up from
  51.8 MB, reflecting the math renderer); `adb install -r` reported
  **Success**. The app process launched with no Flutter/Android runtime errors
  in the startup log, but the device was secure-locked
  (`mDreamingLockscreen=true`, keyguard showing), so no on-device screen was
  inspected. On-device visual confirmation of math typesetting remains
  **unverified**.
- **Data safety:** SQLite remains **schema v4**; no row was migrated,
  rewritten or regenerated. The normalizer is a display-time layer only, so a
  later improvement can fix presentation without data loss. No commit or push
  was performed.

## Hit-region accessibility follow-up (18 Nov)

- The final whole-branch review found the per-PDF remove control at 22×22,
  below the 48dp Material tap-target minimum. The visual close icon stays 14px,
  but the transparent hit/layout box is now 48×48.
- A red/green widget test now asserts the remove `IconButton` is at least
  48×48; it failed at 22.0 before the change. Four existing import tests gained
  test-only scrolling because the taller rows push lower widgets outside the
  800×600 default surface; production layout was not adjusted for the tests.
- Final results: PDF import widget **52/52**, full suite **122/122**, format
  34 files/0 changes, analysis **No issues found!**. The standard arm64 profile
  build produced a **51.8 MB** APK (54,292,738 bytes); `adb install -r` reported
  **Success** at 02:55 with `firstInstallTime` unchanged at 2026-11-08 (data
  preserved). The device remained secure-locked, so no on-device screen was
  inspected; no live AI request was made. No commit or push.

## Sprint 3 follow-up — generation deduplication, per-PDF cap, and PDF removal (18 Nov)

- **Scope:** implemented the approved
  `docs/superpowers/specs/2026-11-18-generation-dedup-and-pdf-removal-design.md`
  and its plan with subagent-driven development: each of the four implementation
  tasks ran through a fresh implementer and a separate reviewer, followed by
  this final verification task. No database schema, dependency, repository,
  service-construction or navigation changes were made.
- **Existing-question contract:** `QuestionGenerator.generate` and
  `DeepSeekQuestionGenerator.generate` now accept an optional
  `List<Question> existingQuestions = const []`; omitting it preserves prior
  behavior exactly. Existing-set mode passes the target's current questions;
  new-set mode sends none.
- **Prompt bounds:** a non-empty list adds a delimited "do not repeat or closely
  paraphrase" instruction and at most the **100 most recently appended**
  questions, each prompt truncated to **200 characters**, formatted
  `- [MCQ | Category] Prompt` or `- [True/False | Category] Prompt`. Options,
  correct answers and explanations are never sent. An empty list adds no section.
- **Duplicate filtering:** parsing still requires exactly `count` valid drafts
  containing both MCQ and True/False **before** filtering. Drafts whose
  **normalized prompt** (`trim` → lowercase → collapse internal whitespace to
  one space → exact compare) matches any question in the **full** existing set,
  or an earlier draft in the same batch, are removed. No fuzzy or similarity
  matching is used, so near-but-distinct prompts are kept. The generator may
  therefore return fewer than `count` drafts.
- **Result handling:** zero remaining drafts shows the exact inline error
  `The AI only returned questions that already exist in this set. Try again
  with new PDF content.` in existing-set mode, or `The AI only returned
  duplicate questions. Try again with new PDF content.` in new-set mode, and
  opens no review or persistence. A non-empty result opens review with only the
  unique questions and a banner reading `1 duplicate question removed.` or
  `<N> duplicate questions removed.` for more than one.
- **Per-PDF cap:** the count remains **5 to 20 × N**, where **N** is the number
  of selected PDFs (1–10), with a 20 baseline when none are selected and
  Generate disabled. The subtitle reads `5–<max> total · 20 per PDF` with files
  and `5–20 questions` without; the stepper disables at its bounds; typed values
  show `Choose between 5 and <max> questions`. It remains **one AI request for
  the chosen total** — a ceiling, not a per-file quota — and the combined text
  keeps its `File:` boundaries. Adding PDFs raises the ceiling without changing
  the chosen count. Removing files clamps the count and shows `The selection
  lowered the maximum to <max> questions; the count was reduced to <max>.`;
  the notice clears when the count or selection changes. Large totals may exceed
  a provider's response-token limit; the existing 60-second timeout and request
  shape are unchanged, and the controlled generation error surfaces instead.
- **PDF removal:** every filename row has a compact `Remove <filename>` control,
  disabled while picking, extracting, generating or saving. Extracted results
  are cached by path. Removing a file discards its path/cache entry, clears the
  generated draft, pending review and truncation state, then recomputes the
  combined text locally when every remaining file is cached; otherwise it
  re-extracts the remaining selection sequentially with the same progress and
  all-or-nothing failure behavior. Removing the last file resets to
  `No PDFs selected` / `Select 1–10 PDFs to extract their text.`, clears
  preparation and keeps the title and destination folder. An auto-derived title
  follows the new first file; a user-edited title is never overwritten.
- **Red/green evidence:** focused suites first failed for the intended reasons —
  the missing `existingQuestions` parameter (compilation failure), the missing
  `5–20 total · 20 per PDF` subtitle, the absent `Remove <filename>` control,
  and the generator receiving an empty existing-question list — then passed
  after each task. Final focused results: generator **16/16** and PDF import
  widget **51/51**, combined **67/67**.
- **Final gate:** `dart format lib test` — 34 files, 0 changes; the
  `--set-exit-if-changed` check exited 0 with 0 changes; `git diff --check`
  reported only LF→CRLF notices; `flutter analyze` — **No issues found!**;
  `flutter test` — **121/121 passing** (up from 102). No live AI request was
  made.
- **Android evidence:** the standard
  `flutter build apk --profile --target-platform android-arm64` succeeded with
  no `-P` override and produced a **51.8 MB** APK (54,292,738 bytes).
  `adb install -r` reported **Success** on the connected 2201122G; the package's
  `firstInstallTime` stayed 2026-11-08, confirming data was preserved. The
  installed app process launched with no Flutter/Android runtime errors in the
  startup log, but the device was secure-locked (`secure=true`) and no
  credential was available in this session, so the two planned on-device
  empty-state inspections could not be performed; those states remain covered
  by the widget tests.
- **Unverified:** native PDF picker/extraction, per-file removal on the device,
  and live generation through either mode were not exercised. No file was
  selected and no API request was spent. No commit or push was performed.

## Sprint 3 follow-up — multi-PDF and existing-set generation (18 Nov)

- **Scope:** executed the approved
  `docs/superpowers/plans/2026-11-18-multi-pdf-existing-set.md` inline with
  `executing-plans`, task by task and test-first. The design
  (`2026-11-18-multi-pdf-existing-set-design.md`) kept one AI request for
  **5–20 questions total** across all documents, rather than a request and quota
  per file.
- **Multi-PDF selection:** the picker contract now returns a list and enables
  multi-select. One to ten files are accepted; more than ten shows an inline
  error and keeps the previous valid selection. Cancellation returns an empty
  list and preserves the selection, prepared text, title and pending save
  retry. Identical paths are deduplicated while equal filenames at different
  paths remain distinct.
- **Sequential all-or-nothing extraction:** files are extracted in selection
  order with an `Extracting n of N: file` progress line. Any failed, scanned or
  unreadable file names itself, blocks generation and makes no AI request.
  Combined content is filename-labelled in order and normalized under one
  shared **60,000-character total limit**; per-file truncation still surfaces
  the notice.
- **Explicit import modes:** the editor's saved-set **+ Add Question** now opens
  a bottom sheet with **Create question** (manual form) and **Generate from
  PDF**. `PdfImportScreen.existingSet` hides the title/folder fields and shows
  `Adding to [set]`; the Import PDF tab keeps its default new-set mode,
  editable metadata and `importStudySet` call. Existing-set mode calls only
  `addQuestions` and never creates or retitles a set.
- **Transactional append:** `LibraryRepository.insertQuestions` and
  `LibraryController.addQuestions` append in order. SQLite computes the next
  position once and inserts the batch in one transaction, so a duplicate ID or
  missing target rolls back every row. The controller updates memory and
  notifies only after repository success; empty input is a no-op.
- **Review and retry:** the generated review contains only new questions with
  IDs checked against existing and batch IDs. Its action reads **Save set** for
  new sets and **Add questions** for appends. A save failure retains the
  reviewed draft, shows **Retry save**, and repeats only persistence — no
  second extraction or AI request. A new non-empty selection clears the retry;
  draft **+ Add Question** stays manual-only.
- **Red/green evidence:** focused tests first failed on the missing combined-text
  API, missing batch APIs, absent `existingSet` constructor/`Select PDFs`, and
  the absent choice sheet, then passed after each task. Final focused results:
  PDF text preparation **6/6**, controller batch **4/4**, import widget flow
  **35/35**, and the four affected suites together **81/81**.
- **Final host gate:** `dart format lib test` — **34 files, 0 changes**;
  `git diff --check` clean; `flutter analyze` — **No issues found**;
  `flutter test` — **102/102 passing** (up from 84). No live AI request was
  made. SQLite remains **schema v4** with no migration.
- **Android evidence:** the standard
  `flutter build apk --profile --target-platform android-arm64` passed without
  overrides and produced a **51.8 MB** APK. `adb install -r` reported
  **Success** on the connected 2201122G with user data preserved. Device checks
  confirmed the options → **+ Add Question** choice sheet, existing-set mode
  from both the dashboard and folder detail (`Adding to L8`, metadata fields
  hidden), and the Import PDF tab's new-set title/folder fields. Log scan found
  no Flutter or Android runtime errors.
- **Unverified:** native multi-file picker behaviour and multi-file extraction
  on the device were not exercised (the checks stopped before selecting files),
  and no live generation ran through either mode. Those paths remain covered by
  fake/host tests only. No commit or push was performed.
- **Test-surface note:** the 10-file flow and the three dashboard/folder-detail
  integration tests use the project's phone-sized test viewport, because the
  default 800×600 surface puts extraction progress and the first card's options
  button behind the fold/bottom navigation. Production layout was not changed
  for the tests.

## Sprint 3 correction — genuinely random MCQ options (18 Nov)

- The user correctly identified that the first follow-up's A/B/C/D rotation was
  deterministic and predictable, not genuinely random.
- Replaced the rotation with `List.shuffle(Random())` for every newly generated
  MCQ. The correct answer is tracked by its text after shuffling, and
  `correctIndex` is recalculated from its new position. The parser accepts an
  optional seeded `Random` solely to keep tests deterministic; production uses
  the default random source.
- The revised regression failed on the old `[0, 1, 2, 3]` sequence and passed
  with seeded random shuffling. An older normalization assertion was corrected
  to verify the correct answer text instead of assuming index 0.
- Final gate: format **34 files, 0 changes**; analysis **0 issues**; tests
  **84/84**. The standard **51.7 MB** arm64 profile build passed and installed
  successfully with `adb install -r`. No additional live API request was made.
  Existing saved sets remain unchanged. No commit or push was performed.

## Sprint 3 follow-up — MCQ positions and final Figma UI (18 Nov)

- **Device-confirmed root cause:** the user's newly generated Chapter 2 set
  contained six MCQs; all six stored `correct_index = 0`, and the correct answer
  text was option A in every case. Tracing the parser, draft conversion and
  SQLite writes showed that each layer preserved the model-provided index. The
  prompt/parser did not balance answer positions, so the model's repeated index
  0 reached the quiz unchanged.
- **Initial test-first fix (superseded by the random-shuffle correction above):**
  a four-MCQ regression with every model answer at index 0 failed with
  `[0, 0, 0, 0]`, then passed after parsed MCQs were normalized to cycle target
  positions A/B/C/D. That deterministic approach preserved the answer text but
  was predictably ordered, as the user correctly reported.
- **Final Figma adaptation:** applied the supplied
  `Sprint_3_AI_Settings_N_Stuff` design to AI Settings, PDF Import and draft
  review. Added provider/privacy guidance, compact field labels, text Show/Hide,
  the selected-file card, compact count stepper, extraction/truncation status,
  unsaved-draft guidance, answer-text previews and draft Edit/Delete actions.
  Preserved service interfaces, validation, native state and the reviewed-set
  transaction; unrelated screens were not redesigned.
- **Verification:** focused generator tests passed **10/10** and AI
  settings/import/draft widget tests **28/28**. Final format check covered 34
  files with 0 changes; `flutter analyze` found no issues; the complete suite
  passed **84/84**. The standard arm64 profile build passed without overrides
  and produced a **51.7 MB** APK.
- **Android evidence:** installed the profile APK with `adb install -r` on the
  connected 2201122G without clearing data. Inspected dashboard, Import PDF and
  AI Settings screenshots: the revised screens rendered without visible
  overflow, and existing sets/settings remained present. The user had already
  confirmed real PDF extraction and live configured-API generation. No new live
  generation was run in this follow-up to avoid unnecessary API usage, so
  post-fix live answer ordering remains covered by the regression rather than a
  second external request. Draft-review behavior remains covered by its widget
  flows.
- Temporary database/screenshot artifacts were removed. Pre-existing generated
  plugin-registrant modifications remain outside this change. No commit or push
  was performed.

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

### Sprint 4 (18 Nov – 27 Nov)

**Claude Code (AI coding assistant)**
- Implemented the daily streak tracker from the approved plan with
  **subagent-driven development**, not inline: a brainstorming/spec pass, then
  five test-first implementation tasks (calendar-day model, tolerant Shared
  Preferences store, controller with an injectable clock, session-completion
  wiring from both dashboard and folder detail, and the dashboard pill plus
  details sheet), each by a fresh implementer followed by an independent
  reviewer, then this final verification/documentation task. Red/green focused
  evidence: model **9/9**, store **7/7**, controller **6/6**, wiring **81**,
  pill/sheet **35/35**. The final gate passed **187/187** tests (155 → 187),
  with format 47 files/0 changes and clean analysis; the standard arm64 profile
  build and in-place install evidence are recorded in the Sprint 4 section
  above. A whole-branch review returned READY TO MERGE with no
  Critical/Important findings; its hardening items were applied and re-reviewed
  cleanly (markReviewed assertions, zero-state sheet/dismissal, exact copy and
  date-format pins, large-text guards, docs precision). The user then reported
  that the enlarged pill had pushed the app title onto a second line; the
  pill's `Container` was expanding to 180×76 under bounded constraints, so it
  now shrink-wraps inside a transparent 48dp hit area, with an Inter-metric
  regression and on-device confirmation of the header and sheet. No live AI
  request was made; on-device checks are recorded only to the extent they were
  actually possible. SQLite stays schema v4, no saved rows were rewritten, and
  nothing was pushed.

### Sprint 3 (11 Nov – 17 Nov)

**Claude Code (AI coding assistant)**
- Implemented the math-rendering and LaTeX-generation feature with
  **subagent-driven development**, not inline: four TDD tasks (pure
  parser/normalizer, `MathText` with `flutter_math_fork 0.7.4`, read-view
  integration, AI LaTeX system prompt), each by a fresh implementer followed by
  an independent reviewer, then a final verification task. Red/green focused
  evidence covered the missing parser/`MathText`, zero `Math` widgets in the
  read views, and the absent LaTeX clause; final focused suites were **22/22**,
  **6/6**, **4/4** and **17/17**. The final gate passed **155/155** after the
  final-review fixes, with clean
  format (39 files, 0 changes) and analysis, a **52.5 MB** (55,081,987 bytes)
  standard arm64 profile build and in-place `adb install -r` **Success**.
  Verification used fakes and host tests only, with no live AI request; native
  math rendering on the device and any live generation remain unverified
  because the device was secure-locked. No rows were migrated (SQLite stays
  schema v4). No commit or push.
- Executed the generation-deduplication, per-PDF-cap and PDF-removal plan with
  **subagent-driven development**, not inline: four TDD tasks, each by a fresh
  implementer followed by an independent reviewer, then a final verification
  task. Red/green evidence was captured at each task boundary (missing
  parameter/control/subtitle failures first, then focused **16/16** generator
  and **51/51** import-widget green), and the final gate passed **121/121**
  with clean format and analysis, a **51.8 MB** standard arm64 profile build and
  in-place `adb install -r` with data preserved. Verification used fakes and
  host tests only, with no live AI request; native picker/extraction, on-device
  removal and live generation remain unverified. The device was secure-locked
  during this check, so the planned on-device empty-state screens were not
  observable. A final accessibility fix added a 48×48 transparent tap target
  with a red/green size test, bringing the suite to **122/122** (import widget
  **52/52**); the **51.8 MB** APK was rebuilt and reinstalled in place. No
  commit or push.
- Executed Kimi Code CLI's approved multi-PDF/existing-set plan inline with
  `executing-plans`, preserving the user's credit/API-saving constraint. Worked
  test-first through five task boundaries: combined filename-labelled PDF text
  with a shared 60,000-character limit; repository/controller batch append with
  SQLite transaction rollback; explicit new-set/existing-set import modes with
  1–10 file selection, ordered all-or-nothing extraction and save retry; and the
  editor add-choice sheet with dependency wiring through dashboard and folder
  detail.
- Verification used fakes and host tests only, with no live AI request: focused
  suites **6/6**, **4/4**, **35/35** and **81/81**, then the full gate
  **102/102**, clean analysis and format, a **51.8 MB** standard arm64 profile
  build and in-place `adb install -r`. On-device checks covered the choice
  sheet, both existing-set entry points and the unchanged new-set Import PDF
  fields; native multi-file picking/extraction and live generation were left
  explicitly unverified. No commit or push.

**Kimi Code CLI (AI coding assistant)**
- Accepted the user's correction that deterministic A/B/C/D rotation was not
  true randomness. Replaced it with per-MCQ `Random()` shuffling, recalculating
  the correct index from answer text and using seeded randomness in tests. The
  regression failed on the old cycle before passing; final format/analysis were
  clean, **84/84 tests** passed, and the rebuilt profile APK installed in place.
- Investigated the user's Android-generated set directly in SQLite and confirmed
  that all six MCQs stored answer index 0 with the correct text first. Added a
  red/green regression and deterministic A/B/C/D option normalization that keeps
  the correct answer associated with its text. Adapted the supplied Figma export
  for AI Settings, PDF Import and draft review without changing their workflow.
  To reduce credit/API use, worked inline, reused the existing theme/services,
  ran focused suites before one full gate, and skipped another live generation.
  Final result: **84/84 tests**, clean analysis, standard 51.7 MB profile build,
  and on-device Import PDF/AI Settings smoke checks with existing data retained.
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

# MindScroll — AI Handoff

> Shared state file for switching between AI coding assistants
> (**Kimi Code CLI ↔ Claude Code**), e.g. when one runs out of credits.

## Rules

- **Read first.** At session start, read the Snapshot and the newest Handoff
  log entries before touching code.
- **Update before you stop.** Refresh the Snapshot in place and prepend one
  new entry to the Handoff log. Never rewrite or delete another assistant's
  entries.
- **Record facts, not intentions:** timestamps, commit hashes, exact commands
  run, test results, known-broken areas. Long-form engineering narrative
  belongs in [`progress-log.md`](progress-log.md), not here.
- **Keep it short.** This file is a relay baton, not a report.

## Skills used in this session

Invoke these with the `Skill` tool when their trigger applies; do not invoke all of
them automatically at handoff.

- `using-superpowers` — session startup and skill discovery.
- `brainstorming` — requirements/design before new behavior; produced the approved
  PDF/AI and multi-PDF/existing-set specs.
- `writing-plans` — detailed test-driven implementation plans; produced the current
  multi-PDF plan.
- `test-driven-development` — red/green implementation of features and fixes.
- `systematic-debugging` — root-cause investigation before fixes, including Android
  build compatibility and MCQ answer ordering.
- `subagent-driven-development` — task execution and review for the earlier PDF/AI
  implementation, the generation-dedup/per-PDF-cap/PDF-removal follow-up and the
  math-rendering/LaTeX implementation.
- `using-git-worktrees` — isolation for the earlier feature branch; the approved
  current plan explicitly stays in this workspace and needs no new worktree.
- `requesting-code-review` — implementation review before completion/merge.
- `verification-before-completion` — fresh format, analysis, test, build, and device
  evidence before success claims.
- `finishing-a-development-branch` — verified local merge and branch/worktree cleanup.

**Next skill for this work:** the multi-PDF/existing-set,
generation-dedup/per-PDF-cap/PDF-removal and math-rendering/LaTeX plans have
been executed. If the user requests review or integration, use
`requesting-code-review` then `finishing-a-development-branch`; do not commit
or push without an explicit ask.

## Sprint start protocol

Use a **new chat per sprint** and stay in that chat for the sprint's related
work. A sprint boundary is a context boundary — the handoff file makes the new
chat cheap.

1. **Before switching:** commit pending work (code *and* docs). A clean working
   tree is the real handoff; uncommitted files don't travel.
2. **Open the chat with:** *“Read `docs/AI-HANDOFF.md` and
   `docs/progress-log.md`, then start Sprint N.”*
3. **Confirm scope** from the proposal task mapping in `progress-log.md` and
   the roadmap in `README.md`. Do not trust older status prose — the Snapshot
   below is authoritative.
4. **Baseline before coding:** run `flutter analyze` (expect 0 issues) and
   `flutter test` (currently 155/155 passing), so any later failure is clearly
   attributable to the sprint's changes.
5. **Agree on a short task list**, then update the Snapshot's *Sprint status*
   and *Current focus* sections before the first code change.
6. **During the sprint:** prepend a handoff entry whenever progress is logged
   or the assistant is switched — not only at sprint end.
7. **End of sprint:** re-run both checks, commit, update `progress-log.md`
   (including the AI-usage log), and move completed items out of *Next steps*
   in the Snapshot.

If resuming a sprint mid-way in the same chat, re-read this file first when
the other assistant has edited it.

## Snapshot

- **Last updated:** 2026-11-18 04:03 HKT (UTC+8) by Claude Code
- **Branch / HEAD:** `master` at `8498f13`, 33 commits ahead of origin; not
  pushed. The math-rendering/LaTeX implementation and its docs are uncommitted,
  alongside the generation-dedup/per-PDF-cap/PDF-removal implementation, the
  multi-PDF/existing-set work and the MCQ/Figma work.
- **Working tree:** the math feature adds `lib/services/math_text_parser.dart`,
  `lib/views/math_text.dart`, `test/math_text_parser_test.dart`,
  `test/math_text_widget_test.dart` and `test/math_rendering_test.dart`, and
  modifies `pubspec.yaml`/`pubspec.lock`, `lib/services/question_generator.dart`,
  `lib/views/reel_quiz_feed.dart`, `lib/views/session_summary.dart`,
  `lib/views/set_editor.dart`, `test/question_generator_test.dart`, both status
  docs and the math plan/spec files. Earlier uncommitted feature code remains
  in `lib/views/pdf_import_screen.dart`, `lib/services/pdf_picker.dart`,
  `lib/services/pdf_text_service.dart`, `lib/data/library_repository.dart`,
  `lib/data/sqlite_library_repository.dart`,
  `lib/controllers/library_controller.dart`, `lib/views/dashboard.dart`,
  `lib/views/folder_detail.dart`, `lib/views/ai_settings_screen.dart` and
  tests. Six generated plugin-registrant files were already modified before
  this work; leave them outside the change unless their ownership is
  confirmed.
- **Dependency:** `flutter_math_fork: ^0.7.4` (direct, pure Dart) with
  transitive `tuple 2.0.2`, `nested 1.0.0` and `provider 6.1.5+1`. `provider`
  is internal to `flutter_math_fork`'s math mode; app state stays native
  `ChangeNotifier`. No other dependency was added.
- **Verification (2026-11-18 03:45):** Dart format — 39 files, 0 changes;
  `--set-exit-if-changed` clean; `git diff --check` only LF→CRLF notices;
  `flutter analyze` — no issues; `flutter test` — **155/155 passing**. Focused:
  parser/normalizer **22/22**, `MathText` widget **6/6**, read-view rendering
  **4/4**, generator **17/17**. Standard arm64 profile build passed without
  overrides (**52.5 MB**, 55,081,987 bytes); `adb install -r` reported
  **Success**. No live AI request was made.
- **Android/live evidence:** the installed app process launched with no
  Flutter/Android runtime errors in the startup log. The device was
  secure-locked (`mDreamingLockscreen=true`, keyguard showing), so no
  on-device screen was inspected and math typesetting remains visually
  **unverified** on the device. No live AI request was made.
- **Data safety:** SQLite remains **schema v4**; no rows were migrated,
  rewritten or regenerated, and no commit or push occurred.
- **Sprint status:** Sprint 1–3 complete, including the math-rendering
  follow-up. Sprint 4 (streaks, 18–27 Nov) **not started**.

## Current focus / open items

- Math rendering and LaTeX generation are implemented from the approved
  2026-11-18 spec: `MathText` renders `$...$`/`$$...$$` with
  `flutter_math_fork 0.7.4` in the quiz reel (prompt, options, explanation),
  session summary and set editor; plain-only input still returns a normal
  `Text`; malformed LaTeX falls back to raw; the display-time normalizer leaves
  prose and saved data untouched. The AI system prompt now requires LaTeX for
  the prompt, every option and the explanation, so new generations store
  LaTeX. Existing pre-LaTeX rows were **not** rewritten; normalization happens
  only at display time. On-device visual typesetting is unverified because the
  device was secure-locked. No commit or push occurred.
- Generation deduplication, the per-PDF cap and PDF removal are implemented from
  the approved 2026-11-18 spec: optional `existingQuestions` context (100 most
  recent, 200 characters, no answers), exact normalized filtering against the
  full set and within the batch, a zero-draft controlled error and a review
  banner, a 5–`20 × N` count ceiling with clamp notice, and per-file removal
  with cached local recomputation, re-extraction fallback, title rules and
  last-file reset. Duplicate filtering never mutates the existing set; only the
  reviewed unique drafts are appended. SQLite remains **schema v4**; new-set
  mode still calls `importStudySet`; existing-set mode calls only
  `addQuestions` and never creates or retitles a set. No commit or push
  occurred.
- The final-review accessibility finding is fixed: each PDF remove control now
  exposes a 48×48 transparent tap target around the 14px close icon, with a
  red/green size regression test. Filename rows are taller as a result;
  production layout is otherwise unchanged.
- Multi-PDF/existing-set generation remains implemented as before: 1–10
  multi-select with cancellation/over-limit preservation, sequential
  all-or-nothing extraction, one shared 60,000-character limit, one shared
  question request, the editor add-choice sheet, explicit new-set vs
  existing-set modes, atomic ordered append, and retry without regeneration.
- MCQ generation shuffles every option list with `Random()` and recalculates
  `correctIndex` from the correct answer text. The earlier A/B/C/D rotation was
  replaced after user feedback because it was predictable. Tests inject seeded
  randomness. This affects new drafts only; existing saved sets were not rewritten.
- PDF/AI retains HTTPS validation, secure settings, 60k-character extraction,
  strict mixed-question parsing, in-memory review and one transactional save.
  SQLite remains **schema v4**.
- Native multi-file selection/extraction, on-device per-file removal, and a
  live generation through either mode were not exercised; they are covered by
  fake/host tests only. The connected device was secure-locked during this
  verification, so no on-device screens could be inspected. Draft
  add/edit/delete/save, append rollback and retry flows are host-tested.
- `StudySet.lastReviewed` is still a display string; a future timestamp
  migration must use schema v5. Attempt history remains deferred to Sprint 4.

## Next steps

1. Decide whether to commit the math-rendering implementation, the
   multi-PDF/existing-set work and the generation-dedup/per-PDF-cap/PDF-removal
   code and docs; keep the six pre-existing generated plugin-registrant diffs
   out of a scoped commit. No commit or push was authorized in this task.
2. Optionally inspect math typesetting on an unlocked device and exercise the
   native multi-file picker/extraction, per-file removal and one generation
   through either mode when the user next needs it; do not spend an API request
   solely for verification.
3. Start Sprint 4 only when explicitly scheduled.

## Environment notes

- Flutter SDK: `C:\Projects\flutter_sdk\flutter` (Windows, Git Bash shell)
- Target device: Android 15, wireless adb
  (`adb-9eb0028f-52LqU1 (3)._adb-tls-connect._tcp`).
- Standard checks: `flutter analyze`, `flutter test`; use `flutter run --profile`
  for performance work (debug/JIT is not representative).
- Built-in Kotlin is permanently enabled in `android/gradle.properties`; use the
  standard `flutter build apk --profile --target-platform android-arm64` command
  with no `-P` override. A successful APK build is not device verification.

## Handoff log (newest first)

### 2026-11-18 03:45 HKT — Claude Code (math rendering and LaTeX generation)

- Executed the approved math-rendering plan with **subagent-driven development**:
  four TDD tasks (pure parser/normalizer, `MathText` + `flutter_math_fork 0.7.4`,
  read-view integration, AI LaTeX system prompt), each by a fresh implementer
  and an independent reviewer, then this final verification task. Plain content
  still returns a normal `Text`; every read-view render site uses `MathText`;
  the display-time normalizer leaves prose and saved data untouched; the AI
  prompt requires LaTeX for prompt, options and explanation.
- Red/green focused evidence: intended failures on the missing parser/`MathText`,
  zero `Math` widgets in the read views and the absent LaTeX clause; final
  focused **22/22** parser, **6/6** widget, **4/4** read-view and **17/17**
  generator. Final format 39 files/0 changes, analysis clean, full suite
  **155/155** after the final-review fixes. Standard arm64 profile build
  **52.5 MB** (55,081,987 bytes); `adb install -r` **Success**.
- Final whole-branch review fixes: existing LaTeX commands are protected from
  the converter, prose `∫ over one period` becomes an inline span, prose-word
  and balanced-body guards were added to the word-integral rules, escaped
  dollar and display-fallback handling were corrected, and the recorded counts
  were fixed. Re-verified **155/155**, clean analysis/format, **52.5 MB**
  rebuild and `adb install -r` Success.
- The device was secure-locked (`mDreamingLockscreen=true`, keyguard showing),
  so on-device math typesetting is visually **unverified**; the app process
  launched with no Flutter/Android runtime errors. No live AI request was made.
  SQLite stays **schema v4**, no rows migrated or rewritten (normalization is
  display-time only), and no commit or push occurred.

### 2026-11-18 02:55 HKT — Claude Code (remove-control tap target)

- Applied the final-review accessibility fix: each selected-PDF remove control
  now has a 48×48 transparent tap target around the 14px close icon, with a
  red/green size regression (failed at 22.0 before the change). Filename rows
  are taller; production layout is otherwise unchanged.
- Full gate after the fix: format 34 files/0 changes, analysis clean,
  **122/122 tests** (generator **16/16**, import widget **52/52**). Standard
  arm64 profile build **51.8 MB** (54,292,738 bytes); `adb install -r` Success
  at 02:55 with `firstInstallTime` unchanged at 2026-11-08 (data preserved).
  Device remained secure-locked, so no on-device screen inspection; no live AI
  request. Uncommitted/unpushed.

### 2026-11-18 02:34 HKT — Claude Code (generation dedup / per-PDF cap / PDF removal)

- Executed the approved plan with **subagent-driven development**: four TDD
  tasks, each by a fresh implementer and an independent reviewer, then this
  final verification task. Added optional existing-question context (100 most
  recent / 200 characters, never answers), exact normalized duplicate
  filtering against the full set and the batch, a zero-draft controlled error
  and review banner, a 5–`20 × N` cap with clamp notice, and per-file removal
  with cached local recomputation and re-extraction fallback.
- Red/green focused evidence: intended failures on the missing parameter,
  remove control and subtitle; final focused **16/16** generator and **51/51**
  import widget (combined **67/67**). Final format 34 files/0
  changes, analysis clean, full suite **121/121** (up from 102). Standard arm64
  profile build **51.8 MB** (54,292,738 bytes); `adb install -r` Success with
  data preserved (`firstInstallTime` unchanged at 2026-11-08).
- The device was secure-locked (`secure=true`) with no credential available, so
  the planned Import PDF and existing-set empty-state inspections were not
  observable; the app process launched with no Flutter/Android runtime errors.
  Native picker/extraction, on-device removal and live generation remain
  unverified; no API request was spent. SQLite stays schema v4; new-set mode
  still uses `importStudySet`; existing-set mode uses only `addQuestions`.
  Uncommitted/unpushed; the six registrant diffs remain out of scope.

### 2026-11-18 01:47 HKT — Claude Code (multi-PDF/existing-set implementation)

- Executed Kimi's approved plan inline with `executing-plans`, test-first:
  multi-select picker + combined filename-labelled text (shared 60k limit),
  transactional `insertQuestions`/`addQuestions`, explicit `PdfImportMode`
  with sequential all-or-nothing extraction and save retry, the editor
  add-choice sheet, and dependency wiring through dashboard/folder detail.
  SQLite stays schema v4.
- Red/green focused evidence: **6/6**, **4/4**, **35/35**, **81/81**; final
  format 34 files/0 changes, analysis clean, full suite **102/102**. Standard
  arm64 profile build **51.8 MB**; `adb install -r` Success with data intact.
- Device-checked both existing-set entry points and the unchanged Import PDF
  new-set fields. Native multi-file selection/extraction and live generation
  remain unverified; no API request was spent. The 10-file and three integration
  tests use the phone test viewport for below-fold widgets. Uncommitted/
  unpushed; registrant diffs remain out of scope.

### 2026-11-18 01:22 HKT — Kimi Code CLI (multi-PDF plan and skill handoff)

- Approved design is `docs/superpowers/specs/2026-11-18-multi-pdf-existing-set-design.md`;
  complete plan is `docs/superpowers/plans/2026-11-18-multi-pdf-existing-set.md`.
- Plan self-review covered every spec requirement, placeholder scan, type/signature
  consistency, and red-before-green ordering. `git diff --check` passed for the plan.
  No new feature code, tests, build, live AI call, commit, or push was performed.
- Recorded all ten skills used this session above. Next agent should use
  `executing-plans` for recommended inline execution and retain the user's credit-
  saving constraint. The earlier 84/84 verification applies to prior work, not this
  unimplemented plan.

### 2026-11-18 00:46 HKT — Kimi Code CLI (random MCQ correction)

- User rejected the predictable A/B/C/D cycle as not truly random; replaced it
  with full per-MCQ `List.shuffle(Random())` and text-based correct-index lookup.
- Parser takes an optional seeded `Random` for deterministic tests. Regression
  failed on the old cycle, then passed; updated the older fixed-index assertion
  to verify correct answer text. Focused generator tests **10/10**.
- Final format clean (34 files), analysis clean, **84/84 tests**, standard 51.7
  MB profile build, and `adb install -r` succeeded. No live request or data edit.
- Uncommitted/unpushed; the same six pre-existing generated registrant changes
  remain outside the intended scope.

### 2026-11-18 00:30 HKT — Kimi Code CLI (MCQ fix + final Figma UI)

- Read the user-generated set through `run-as`; all six MCQs stored index 0 and
  the correct text first. Parser/draft/SQLite preserved that model index.
- Added a red/green four-MCQ regression and deterministic A/B/C/D option swaps
  with preserved answer text. Existing sets were not modified.
- Adapted the supplied Figma design for AI Settings, PDF Import and draft review;
  no service/state/workflow redesign and no extra live API call.
- Format clean (34 files), analysis clean, **84/84 tests**, standard 51.7 MB
  arm64 profile build. Installed in place and inspected dashboard/Import/AI
  Settings on device; existing data remained. Temporary artifacts removed.
- Changes are uncommitted/unpushed. Six generated registrant modifications
  predate this task; do not accidentally include them in a scoped commit.

### 2026-11-17 11:19 HKT — Kimi Code CLI (merged to master)

- Fast-forwarded local `master` through `e5b6a19`; `git pull --ff-only` reported
  already up to date. No push.
- On merged `master`: Dart format 34 files/0 changes, `flutter analyze` clean,
  `flutter test` **83/83**, and the exact standard arm64 profile build passed
  without overrides, producing a **41.1 MB** APK (43,081,094 bytes).
- Removed the feature worktree/branch after verification. A Windows long-path
  cleanup error was resolved with normal `flutter clean` before directory removal.
- Device and live external API checks remain unrun; see Next steps.

### 2026-11-17 11:12 HKT — Kimi Code CLI (independent final verification)

- Final whole-branch review reported **READY TO MERGE** after the HTTPS,
  cancellation and settings-lifecycle fixes; no Critical/Important findings.
- Independently reran format (34 files, 0 changes), `flutter analyze` (0 issues),
  `flutter test` (**83/83**) and the exact standard arm64 profile build with no
  override. The fresh APK is **50.9 MB** (53,424,386 bytes).
- Restored only line-ending-only generated header artifacts. Device and live
  external API checks remain unrun. No push.

### 2026-11-17 10:51 HKT — Kimi Code CLI (final-review hardening)

- Enforced HTTPS-only endpoints without enabling cleartext platform traffic;
  future device mock verification must use HTTPS.
- Added per-request `HttpClient` tracking and awaited timeout cancellation;
  the production timeout remains 60 seconds and the delayed regression test
  proves a retry does not overlap the cancelled request.
- Guarded AI Settings initial loading and save/clear races, preserved obscuring,
  disposal and clear-only-key behavior, and added controlled failure feedback.
- Red/green focused evidence was captured; final focused tests passed **40/40**,
  Dart format checked 34 files with 0 changes, `flutter analyze` found no issues,
  and the full suite passed **83/83**. Device and live API checks remain unrun.

### 2026-11-17 01:50 HKT — Kimi Code CLI (Android build compatibility fix)

- Changed only `android.builtInKotlin` to `true` in
  `android/gradle.properties`; `android.newDsl=false` remains unchanged.
- Exact standard command `/c/Projects/flutter_sdk/flutter/bin/flutter build apk
  --profile --target-platform android-arm64` passed without a `-P` override and
  built the 40.3 MB arm64 APK. `flutter analyze` found no issues (4.8s);
  `flutter test` passed **75/75**.
- Restored only this run's line-ending-only Linux/Windows generated registrant
  header changes. Device checks and live external API verification remain unrun.

### 2026-11-17 01:45 HKT — Kimi Code CLI (Sprint 3 PDF/AI reporting)

- Final host gate: format 34 files/0 changes; `flutter analyze` clean;
  `flutter test` **75/75 passing**.
- Brief profile-build command failed at missing `FilePickerPlugin`; confirmed
  `file_picker 11.0.3` had Kotlin source but no Kotlin compile task under the
  checked-in compatibility flag. Build with one-off
  `-P android.builtInKotlin=true` succeeded (40.3 MB APK).
- Android 15 target `2201122G` /
  `adb-9eb0028f-52LqU1 (3)._adb-tls-connect._tcp` was not discoverable or
  resolvable. Install and all device checks remain unrun. Live external API
  verification not run (no user credentials supplied).
- Updated README/progress/handoff with implementation, Figma prompt,
  barebones-first strategy and verification limits. Restored only this run's two
  line-ending-only generated header diffs. Sprint 4 remains not started.

### 2026-11-08 11:01 HKT — Kimi Code CLI (launch migration recovery)

- Diagnosed the white screen as a v3-marked device database that already had
  both v4 note columns; unconditional `folder_id` addition aborted startup.
- Made both v4 column additions conditional on `PRAGMA table_info(notes)` and
  added a real partially migrated database regression test (red before, green
  after). Final format/analyze checks clean; **37/37 tests** pass.
- Built and installed the arm64 profile APK on Android 15. Dashboard rendered,
  the existing note survived, the database reached v4, and filtered error logs
  were empty. No push.

### 2026-11-08 10:44 HKT — Kimi Code CLI (note authoring merged)

- Merged `feature/note-authoring` into local `master` as a fast-forward through
  `c6ceb92`; reran `flutter analyze` (clean) and `flutter test` (**36/36**) on
  the merged checkout.
- Removed the feature branch and temporary worktree after verification. Working
  tree clean. No push.

### 2026-11-08 10:39 HKT — Kimi Code CLI (metadata overflow)

- Added a deterministic same-day 10:42 existing-note widget test; it failed on
  the original metadata `Row` with an 11px RenderFlex overflow.
- Replaced only that `Row` with `Wrap`, preserving the existing timestamp,
  bullet, word-count widgets and normal horizontal appearance.
- Final format check: 20 files, 0 changes; `flutter analyze`: no issues;
  `flutter test`: **36/36**. No push.

### 2026-11-08 03:25 HKT — Kimi Code CLI (final review)

- Committed the five substantive generated plugin registration outputs required
  by `flutter_quill`; left the two no-textual-diff headers unstaged.
- Added legacy null-`contentJson` editor-save coverage and v3→v4 schema-column
  assertions. Both passed against existing behavior; no production behavior
  change was needed. Corrected stale standalone/plain-text wording.
- Final format check: 20 files, 0 changes; `flutter analyze`: no issues;
  `flutter test`: **35/35**. No push.

### 2026-11-08 03:13 HKT — Kimi Code CLI (editor focus/IME fixes)

- Confirmed both reported behaviors on device with injected text and real
  soft-keyboard taps. Root causes were per-update Quill focus-node replacement
  and missing bottom view-inset padding for the toolbar.
- Added two regression tests, watched them fail before the fix, then scoped the
  production change to `NoteEditorScreen`: state-owned/disposed Quill focus and
  scroll instances plus IME-aware toolbar padding.
- Ran the final format check, `flutter analyze` and `flutter test`: clean;
  **34/34 tests**. Built/installed the fixed arm64 profile APK (40.5 MB).
- Device-verified continuous soft-keyboard input, Bold above the open IME,
  focus retention, save/reopen with bold Delta formatting, and no filtered
  Flutter/AndroidRuntime errors. Deleted only `FocusFixed`; the original note
  remains. No push.

### 2026-11-08 02:54 HKT — Kimi Code CLI (rich notes verification)

- Ran `/c/Projects/flutter_sdk/flutter/bin/dart format --output=none --set-exit-if-changed lib test`,
  `/c/Projects/flutter_sdk/flutter/bin/flutter analyze` and
  `/c/Projects/flutter_sdk/flutter/bin/flutter test`: clean; **32/32 tests**.
- Built with `/c/Projects/flutter_sdk/flutter/bin/flutter build apk --profile --target-platform android-arm64`;
  installed `app-profile.apk` in place on the wireless Android 15 device.
- Verified a real v3 database upgraded to v4 with unchanged legacy note data;
  exercised No folder default, folder choice, title/body, bold + heading,
  save status, two saves with one stable ID, and reopen persistence. Deleted
  only `Task4 Rich Note`; final DB contains the original note only.
- Open concern: Quill body input lost focus under ADB text injection and the
  IME covered the toolbar. Documented for follow-up; no product code changed.

### 2026-11-08 01:15 HKT — Kimi Code CLI (standalone notes)

- Added standalone notes: `Note` model, SQLite **schema v3** (`notes` table
  with v2→v3 migration), repository + `LibraryController` CRUD.
- Notes bottom-nav tab lists notes with title, preview and relative edit time;
  full-screen editor creates, autosaves on back, and deletes notes with
  confirmation. Notes are plain text, outside folders per user scope.
- Tests: 20 → **23 passing** (notes tab create/edit/delete flow, SQLite
  round-trip, hand-built v2→v3 migration). `flutter analyze` clean.
- On-device profile build verified: tab/editor render, note creation, and
  in-place v2→v3 migration without data loss. A test note titled
  "Device%20test%20note" remains on the device — safe to delete.
- PDF extraction and AI question generation remain deferred by user decision.
- Committed code + docs.

### 2026-11-08 00:55 HKT — Kimi Code CLI (True/False question type)

- Added `QuestionType` (mcq/trueFalse) to the model; T/F = 2 fixed options,
  correctIndex 0/1, so reel feed + summary work unchanged.
- SQLite **schema v2**: `questions.type` column + `onUpgrade` migration
  (v1 rows default to 'mcq'); migration test builds a v1 DB by hand and
  reopens it through the repository.
- Question editor: type selector, T/F hides option fields (prompt-only
  validation), True/False correct-answer segments; tiles show "· T/F" and
  "Answer: True/False". Fixed latent RangeError re-editing 2-option
  questions (option-controller length guard), regression-tested.
- Tests: 16 → **20 passing**. On-device in-place upgrade confirmed data
  survives the v1→v2 migration.
- Committed code + docs.
- **Next:** push if wanted; Sprint 3 (PDF + AI ingestion, 11–17 Nov) — AI
  generation should emit both MCQ and T/F.

### 2026-11-08 00:45 HKT — Kimi Code CLI (session summary feature)

- Added the reel end screen per user request: one extra `PageView` page after
  the last question → session summary (score ring, answered count, session
  time, avg s/question), review-missed list with jump-back, restart set,
  back to dashboard. Last question's hint becomes "Swipe up to finish".
- `QuizController`: session results map (pageIndex → wasCorrect) + start
  timestamp + `restartSession()`. Reaching the summary fires `onCompleted`
  once → `LibraryController.markReviewed()` persists `last_reviewed`
  (SQLite `updateStudySet` now includes the column).
- Tests: 12 → **16 passing** (summary metrics flow, review-missed jump,
  restart, `markReviewed` write-through).
- On-device verified: swipe-to-summary + review label update on dashboard;
  upgrade install preserved the existing DB.
- Committed code + docs.
- **Next:** push if wanted; Sprint 3 (PDF + AI ingestion, 11–17 Nov).

### 2026-11-08 00:25 HKT — Kimi Code CLI (Sprint 2 complete)

- Delivered tasks 2.1/2.2: SQLite offline storage (`lib/data/` — repository
  interface, sqflite impl with FK cascade schema v1, first-launch seed from
  former mock content) and full edit/delete UI (set overflow menu, rename-mode
  CreateSheet, folder rename/delete with cascade confirm, question editor
  `lib/views/set_editor.dart`).
- Architecture: new shared `LibraryController` (ChangeNotifier); dashboard and
  folder detail migrated off widget-state lists; `QuizController` mock statics
  removed (tests now use `lib/data/seed_content.dart`).
- Tests: 5 → **12 passing** (rename set, delete set, folder cascade, add/delete
  question, 2 SQLite round-trips via `sqflite_common_ffi`). One diagnosis of
  note: the default 800x600 test viewport clipped the first card's menu button
  behind the bottom nav — fixed with a phone-sized viewport helper in the
  affected tests.
- On-device verification (Android 15, profile APK): fresh-install seed render +
  force-stop/relaunch persistence, confirmed via adb screenshots.
- Committed code as one Sprint 2 commit; docs in a follow-up commit.
- **Next:** push if wanted; Sprint 3 (PDF + AI ingestion, 11–17 Nov).

### 2026-11-07 23:29 HKT — Kimi Code CLI (Sprint 2 kickoff)

- Read Snapshot + log, confirmed scope from `progress-log.md` / `README.md`
  roadmap (04–10 Nov: tasks 2.1, 2.2 — offline storage & SQLite operational).
- Baseline before coding: `flutter analyze` 0 issues, `flutter test` 5/5.
- Agreed task list with user: full editing scope (sets, folders, questions),
  folder delete cascades, SQLite via `sqflite` (added 2.4.5 + dev
  `sqflite_common_ffi` for host-side persistence tests).
- Updated Snapshot to "Sprint 2 in progress".

### 2026-11-02 00:01 HKT — Kimi Code CLI (theme conversion completed)

- Finished the `reel_quiz_feed.dart` theme-role conversion that was left
  mid-edit: option tiles (`#1E1E24`/`#2E2E38` → `surfaceContainer`/
  `outlineVariant`), progress-header track (`#2A2A33` →
  `surfaceContainerHighest`), category-chip bg, and the explanation card
  (`#23232B`/`#34343E` → `surfaceContainerHigh`/`outlineVariant`); grey text
  shades → `onSurface`/`onSurfaceVariant`. Removed the last hardcoded
  `#121212` scaffold background (now inherits `surfaceContainerLowest`).
- Kept the pedagogical answer-feedback colors as named constants
  (`_correctBg`/`_correctBorder`/`_wrongBg`/`_wrongBorder`) — intentional
  exception, documented in code.
- Ran `dart format lib` (whitespace normalization across all of `lib/`).
- Reconciled stale docs: `README.md` + `progress-log.md` now describe the
  Midnight Violet theme (dropped `AppColors`/`#121212`/`#6200EE`), test count
  corrected to 5/5.
- Verified: `flutter analyze` clean, `flutter test` 5/5 passing.
- **Left uncommitted:** all of the above (code + docs).
- **Next:** commit + push, on-device theme smoke test, then Sprint 2.

### 2026-11-01 22:55 HKT — Claude Code (handoff log refresh)

- Updated the Snapshot to the live working tree: `M README.md`,
  `M docs/progress-log.md`, `?? docs/AI-HANDOFF.md` — docs only, no code
  changes since `b0dd9a1`.
- Added discovery pointers to this file in `docs/progress-log.md` (intro
  block) and `README.md` (project structure).
- Verification is unchanged (last run 22:40–22:47 HKT): `flutter analyze`
  clean, `flutter test` 5/5 passing; on-device smoke test still pending.
- **Next:** commit these docs, reconcile the stale theme sections in
  `README.md` / `progress-log.md`, then start Sprint 2.

### 2026-11-01 22:48–22:54 HKT — Claude Code

- Fixed the debug-build failure from the in-progress theme refactor: current
  Flutter SDK takes `CardThemeData` / `DialogThemeData` for
  `ThemeData.cardTheme` / `dialogTheme`; migrated both in
  `lib/theme/mindscroll_theme.dart`.
- Verified: `flutter analyze` clean, `flutter test` 5/5 passing.
- Committed the theme refactor as `b0dd9a1` at 22:44 HKT (centralized theme,
  edge-to-edge insets) in the project's existing commit style.
- Added the Claude Code section to the AI Tool Usage Log; created this file.
- Added the *Sprint start protocol* section (new-chat-per-sprint workflow,
  baseline checks, snapshot/handoff update discipline).
- **Left uncommitted:** `docs/progress-log.md`, `docs/AI-HANDOFF.md`.
- **Next:** commit docs, reconcile stale README/log sections, device smoke test.

### 2026-11-01 21:59 HKT — Kimi Code CLI (last known state)

- Last commit: `b44fad6` at 21:59 HKT — reel `ParentDataWidget` crash,
  keyboard relayout lag, bundled Inter fonts.
- Left an in-progress centralized-theme refactor in the working tree
  (`lib/theme/`, views migrating from `AppColors` to `Theme.of(context)`);
  it did not compile against the installed Flutter SDK. Picked up and
  committed by Claude Code as `b0dd9a1`.
- No other outstanding work known at handoff time.

# MindScroll — Doomscrolling with a purpose

**COMP4521 Mobile Application Development · Group 10**

MindScroll is a mobile microlearning application that replaces mindless
"doomscrolling" with short-form vertical quiz reels. It keeps the familiar
swipe-up format of Instagram Reels / YouTube Shorts, but fills the feed with
bite-sized educational questions instead — turning wasted scroll time into
study time.

## Background

Mobile interaction has shifted toward high-frequency, short-duration content,
leading to the widespread phenomenon of **doomscrolling** — excessive,
mindless scrolling that harms health, studies and social interaction. At the
same time, **microlearning** (1–5 minute lessons) has proven effective at
maximising engagement. MindScroll combines both trends: it acknowledges the
short attention span of users and channels it into useful educational content
in the same short-form vertical format people are already addicted to.

Existing platforms each solve part of the problem — **Brilliant.org** offers
interactive problem-solving but locks content behind subscriptions and
disallows user materials; **Quizlet** supports user-generated study sets but
offers little contextual explanation; **Duolingo** gamifies learning with
daily streaks but encourages superficial engagement. MindScroll combines their
strengths (own study materials, gamification, psychological retention
mechanisms), stays free, and adds AI-assisted question generation.

## Objectives

**Primary**

1. Responsive Flutter UI with a study-set dashboard and a full-screen vertical
   feed, achieving **60 FPS** with smooth question transitions.
2. Offline-first study-set management — manual creation, editing, deletion and
   organisation of sets (MCQ, T/F, etc.).

**Secondary**

1. Automated document ingestion: PDF text extraction + AI question generation.
2. Response validation engine: locked selection, haptic feedback, and green/red
   visual states with an explanation overlay.
3. Daily streak habit tracker that incentivises studying every day.

## Features

| Functional requirement | Status |
|---|---|
| Home dashboard with folders, study sets, question counts | ✅ Implemented (Sprint 1) |
| Reel-style vertical quiz feed (`PageView`) | ✅ Implemented (Sprint 1) |
| Interactive answer validation: lock, haptics, green/red states, explanation | ✅ Implemented (Sprint 1, < 100 ms feedback path) |
| Manual study set & folder creation UI | ✅ Implemented (Sprint 1) |
| Folder detail screen with live metrics | ✅ Implemented (Sprint 1) |
| Edit / delete sets and questions | ✅ Implemented (Sprint 2) |
| Offline SQLite storage (survives app restart) | ✅ Implemented (Sprint 2) |
| Session summary end screen (score, time, review missed) | ✅ Implemented (Sprint 2) |
| MCQ + True/False question authoring | ✅ Implemented (Sprint 2) |
| Optional-folder rich-text notes: create/edit/delete, save in place | ✅ Implemented (Sprint 3) |
| PDF text extraction | ✅ Implemented (Sprint 3; user-confirmed on Android) |
| AI question generation (DeepSeek-compatible API) | ✅ Implemented (Sprint 3; user-confirmed live, randomized MCQ options) |
| Daily streak tracking logic | ✅ Implemented (Sprint 4) |

## Screens

1. **Dashboard** — live daily-streak pill (`🔥 Start your streak` or
   `🔥 N Day Streak`) with a 48dp tap target that opens a details sheet showing
   the current streak, today's status, the longest streak and how days are
   counted; study folder grid, recent study sets with source badges, bottom
   navigation (Home / Notes / Import PDF).
2. **Vertical Reel Quiz Feed** — full-screen swipe feed; category tag, question
   counter, locked-tap answer validation, haptic feedback, sliding explanation
   card. Swiping up on the last question opens a **session summary** (score
   ring, answered count, time, review-missed list, restart).
3. **Study Set Creation** — manual authoring of MCQ and True/False questions,
   answer keys and explanations (`set_editor.dart`).
4. **Notes** — rich-text notes with optional folder assignment (**No folder**
   is the default), bold/italic/heading/list/code formatting, word count and
   save status. Save updates the same note without leaving the editor; notes
   can be reopened, edited and deleted.
5. **AI Settings** — locally persisted API key, HTTPS-only DeepSeek-compatible
   endpoint and model, with validation, show/hide key and Clear API key actions.
6. **Import PDF** — selects a text-based PDF, extracts embedded text on device,
   visibly discloses truncation, and requests a mixed MCQ/True–False draft.
7. **AI Draft Review** — add/edit/delete generated questions in memory, discard
   without persistence, or use **Save set** once to insert the set and all
   reviewed questions in one SQLite transaction.

## Tech Stack & Architecture

- **Flutter SDK + Dart**, targeting Android (expandable to iOS/desktop/web).
- **Material Design 3** dark theme — the centralized "Midnight Violet"
  `ColorScheme` in `lib/theme/mindscroll_theme.dart` (Inter typeface, bundled
  locally under `fonts/` — SIL OFL). Views read `Theme.of(context).colorScheme`
  roles; no hardcoded hex in the UI.
- **MVVM pattern** with a strict layered architecture:
  - *Presentation* (`lib/views/`) — declarative widgets; dashboard, reel feed,
    folder detail, shared `CreateSheet` / `StudySetCard`.
  - *Business logic* (`lib/controllers/`) — native Flutter state management
    (`ChangeNotifier` + `AnimatedBuilder`); quiz engine handles selection lock,
    correctness, haptics trigger point and explanation visibility.
  - *Models* (`lib/models/`) — questions, sets, folders, notes, AI settings and
    generated question drafts.
  - *Local data* (`lib/data/`) — SQLite (sqflite) repository behind an
    interface; schema v4 (folders/sets/questions with FK cascade + MCQ/T/F
    question types + optional-folder rich-text notes; chained v1→v4
    migrations), first-launch seed. Note Delta JSON and plain-text snapshots
    are stored together. PDF/AI set and question insertion is transactional.
    AI settings use `flutter_secure_storage`; the daily-streak counters and
    last-completed date live in `SharedPreferences` (`shared_preferences`
    2.5.6) behind `StreakStore`, with an in-memory fallback when the plugin is
    unavailable. SQLite remains schema v4.
  - *External services* — OS file picker, on-device embedded PDF text extraction
    (`read_pdf_text`), and direct DeepSeek-compatible chat-completions API using
    Dart HTTP/JSON. No backend or OCR.
- **Rich text:** `flutter_quill` 11.6.0 with Flutter/Quill localization
  delegates; documents persist as Quill Delta JSON.
- **No third-party state-management packages** — native `StatefulWidget` /
  `ChangeNotifier` only.

## Project Structure

```
lib/
├── main.dart                  # App entry, wires in the theme + library
├── theme/mindscroll_theme.dart # Midnight Violet M3 ColorScheme + theme
├── models/                    # Library, notes, AI settings and drafts
│   ├── questions.dart
│   ├── note.dart
│   ├── ai_settings.dart
│   ├── question_draft.dart
│   └── streak.dart            # Calendar-day streak state and rules
├── controllers/
│   ├── quiz_controller.dart   # Per-set quiz engine (selection lock, haptics)
│   ├── library_controller.dart # Shared library and transactional import
│   └── streak_controller.dart # Streak load/save and completion recording
├── data/
│   ├── library_repository.dart    # Repository interface + in-memory impl
│   ├── sqlite_library_repository.dart # SQLite impl (sqflite), FK cascade
│   ├── ai_settings_store.dart     # Secure and in-memory AI settings stores
│   ├── streak_store.dart          # Shared Preferences + in-memory streak stores
│   └── seed_content.dart          # First-launch sample content
├── services/
│   ├── pdf_picker.dart        # Single-PDF OS picker
│   ├── pdf_text_service.dart  # Embedded text extraction + 60k-char policy
│   └── question_generator.dart # DeepSeek-compatible transport + validation
└── views/
    ├── dashboard.dart         # Home screen and import navigation
    ├── ai_settings_screen.dart # Local AI configuration
    ├── pdf_import_screen.dart # Select/extract/generate flow
    ├── reel_quiz_feed.dart    # Vertical snap-scrolling quiz reel
    ├── folder_detail.dart     # Folder contents + metrics
    ├── set_editor.dart        # Immediate editor + isolated AI draft mode
    ├── session_summary.dart   # End-of-set summary page (metrics, restart)
    ├── streak_details_sheet.dart # Current/today/longest streak bottom sheet
    ├── notes_screen.dart      # Notes tab + note editor
    ├── create_sheet.dart      # Shared create/rename bottom sheet
    └── study_set_card.dart    # Shared study set tile (with source badge)
tool/
└── figma_sync.dart            # Figma REST API → design tokens sync
fonts/                         # Bundled Inter (OFL)
docs/progress-log.md           # Sprint engineering log
docs/AI-HANDOFF.md             # Shared state for switching AI assistants
```

## Getting Started

```bash
flutter pub get
flutter run            # on a connected emulator/device
```

For performance work, use a **profile build** — debug mode runs on the JIT
compiler and is not representative:

```bash
flutter run --profile
```

## Testing

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Final Sprint 4 gate (26 Nov): formatting changed **0 files**, analysis found
**0 issues**, and **187/187 tests passed** (155 previous plus 32 new streak
tests: model 9, store 7, controller 6, widgets 10). Coverage includes existing
dashboard/folder/set/question/reel/notes flows, SQLite round-trips and v1→v4
migrations, HTTPS-only AI settings validation and delayed/failing stores, PDF
normalization/truncation, strict mixed-question generation, randomized MCQ
options with preserved answer text, real timeout cancellation with
non-overlapping retry, isolated draft editing, failure/cancellation boundaries,
one transactional PDF/AI import, calendar-day streak rules (same-day
idempotence, gap reset with longest preservation, clock-rollback handling,
injectable clock), tolerant Shared Preferences loading, completion recording
from both quiz entry points, and the dashboard pill/details sheet including its
48dp target.

Built-in Kotlin is enabled permanently with `android.builtInKotlin=true` in
`android/gradle.properties`; `android.newDsl=false` remains unchanged. The exact
standard command `flutter build apk --profile --target-platform android-arm64`
passes without a `-P` override and builds the **53.1 MB** arm64 profile APK
(55,715,104 bytes), rebuilt after the final streak hardening and the header
pill correction. `adb install -r` reported **Success** on the connected
Android 15 device and `firstInstallTime` stayed 2026-11-08, so existing app
data was preserved. With the device unlocked, the dashboard was inspected: the
title stays on one line and the compact streak pill opens the details sheet
correctly. The one-increment-per-day rule and relaunch persistence were not
exercised, to avoid changing the user's streak data, and on-device math
typesetting remains unverified. The user earlier confirmed real PDF extraction
and live configured-API question generation; no live AI request was made for
Sprint 4.

The supplied Figma design is now reflected in AI Settings, PDF Import and draft
review. Existing saved sets are not rewritten by the new MCQ option shuffling.

## Roadmap (proposal schedule)

| Period | Tasks | Milestone | Status |
|---|---|---|---|
| 28 Oct – 03 Nov | 1.1, 1.2 | Flutter UI & reel feed working and usable | ✅ Done |
| 04 Nov – 10 Nov | 2.1, 2.2 | Offline storage & SQLite operational | ✅ Done |
| 11 Nov – 17 Nov | 3.1, 4.1 | PDF & AI ingestion integrated | ✅ Done; 84 tests + user-confirmed Android/live generation |
| 18 Nov – 27 Nov | 4.2 | Streak tracker completed | ✅ Done; 187 tests |

## Generative AI Usage Acknowledgement

Generative AI tools were used in the development of this project:

- **Brainstorming & concept structuring** — refining the microlearning idea and
  comparing technologies (Google Gemini, NotebookLM); **Figma Make** used to
  speed up design/prototyping of screen layouts.
- **Development assistance** — an AI coding assistant (Kimi Code CLI) was used
  for code generation, bug diagnosis, Figma-export adaptation, tooling, and the
  Sprint 3 PDF/AI settings, extraction, generation, draft-review and transactional
  import implementation. The Figma prompt, final design adaptation, MCQ
  answer-position diagnosis/fix and verification are recorded in
  `docs/progress-log.md`.
- **In-app pipeline** — a user-configured DeepSeek-compatible AI API generates
  mixed quiz drafts from extracted PDF text at runtime. The user confirmed live
  generation on Android; automated tests cover validation and random shuffling.

## License & Credits

- Inter typeface © The Inter Project Authors, licensed under the
  [SIL Open Font License 1.1](fonts/OFL.txt).
- Course project for COMP4521, HKUST. Group 10.

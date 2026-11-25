# Daily Streak Tracker — Design

> Sprint 4 task 4.2. Approved 2026-11-25.

## Context

The dashboard header shows a hardcoded `🔥 5 Day Streak` pill
(`lib/views/dashboard.dart`). The proposal's secondary objective 3 requires a
daily streak habit tracker that incentivises studying every day. The README
already states that Shared Preferences is planned for streak data, and the
existing quiz flow already fires one `onCompleted` callback per session from
both the dashboard and folder detail.

## Goal

Replace the hardcoded pill with a real daily streak:

- One local calendar day counts when the user **finishes a quiz session**
  (reaches the session-summary page, the existing `onCompleted` signal).
- The streak persists across app restarts and increments only once per day.
- The dashboard pill reflects the real state and opens a details sheet with
  the current streak, longest streak and today's status.

## Non-goals

- Day-by-day history, calendar heatmaps or a 7-day row.
- Reminders or notifications.
- Backfilling history for existing installs; streaks start at 0.
- Converting `StudySet.lastReviewed` from display text to a real timestamp
  (a future schema v5 change, independent of this feature).
- Reward animations, sounds or new gamification beyond the existing pill.

## Decisions

| Question | Decision |
|---|---|
| What counts as studied | Finish a quiz session (reach the summary page) |
| Persistence | `shared_preferences` (as documented in the README) |
| UI scope | Dynamic pill plus a bottom details sheet |
| Architecture | Dedicated `StreakController` + `StreakStore` + pure `Streak` model |
| Time basis | Local calendar day, injectable clock for tests |
| Existing data | No migration; users start at 0 until their first completed session |

## Architecture

```
Dashboard / FolderDetail  --onCompleted-->  StreakController.recordSessionCompleted()
                                                    |
                                                    v
                                              Streak model rules
                                                    |
                                                    v
                                SharedPreferencesStreakStore  <-- StreakStore interface
                                InMemoryStreakStore (tests)
```

`StreakController` is a native `ChangeNotifier`, consistent with the project's
state-management constraint. It is constructed in `main()`, loaded before
`runApp()` (like `LibraryController`), and passed down through `MindScroll` →
`Dashboard` → `FolderDetailScreen`.

### Files

| File | Responsibility |
|---|---|
| `lib/models/streak.dart` | Immutable streak state and pure calendar-day rules |
| `lib/data/streak_store.dart` | `StreakStore`, `SharedPreferencesStreakStore`, `InMemoryStreakStore` |
| `lib/controllers/streak_controller.dart` | Loading, notification, recording and error policy |
| `lib/views/streak_details_sheet.dart` | Bottom sheet: current, today, longest, explainer |
| `lib/views/dashboard.dart` | Listens to the controller; dynamic pill; records completion |
| `lib/views/folder_detail.dart` | Records completion from its quiz sessions |
| `lib/main.dart` | Builds the store/controller and awaits the initial load |

## Streak model

`lib/models/streak.dart` is pure Dart (no Flutter imports):

```dart
class Streak {
  const Streak({
    this.current = 0,
    this.longest = 0,
    this.lastCompletedDate,
  });

  final int current;
  final int longest;
  final DateTime? lastCompletedDate; // local date; time component ignored
}
```

Rules:

- Date comparisons use only year/month/day; never `Duration`, so DST and
  time-of-day cannot shift a boundary.
- `completedOn(day)` is true when `lastCompletedDate` has the same calendar
  date as `day`.
- `currentOn(today)`:
  - `current` when `lastCompletedDate` is today, yesterday or later
    (a future date can only arise from a clock rollback and is treated as
    still active),
  - `0` when there is no last date or it is older than yesterday.
- `longestOn(today)` is `max(longest, currentOn(today))`; a broken streak never
  reduces the recorded longest.
- `recordCompletion(today)`:
  - last date today or later → return this instance unchanged (idempotent;
    clock rollback cannot double-count),
  - last date yesterday → `current + 1`,
  - no last date or older than yesterday → `1`,
  - `lastCompletedDate` becomes the date part of `today`,
  - `longest` becomes `max(longest, newCurrent)`.
- `Streak.empty` is `const Streak()`.

Example transitions (assuming no clock rollback):

| Stored | Complete on | Result |
|---|---|---|
| empty | 2026-11-25 | current 1, longest 1, last 2026-11-25 |
| current 1, last 11-25 | 2026-11-25 | unchanged |
| current 1, last 11-25 | 2026-11-26 | current 2, longest 2, last 11-26 |
| current 5, last 11-25 | 2026-11-27 | current 1, longest 5, last 11-27 |
| current 3, longest 7, last 11-25 | 2026-11-27 | current 1, longest 7, last 11-27 |

## Persistence

`lib/data/streak_store.dart`:

```dart
abstract class StreakStore {
  Future<Streak> load();
  Future<void> save(Streak streak);
}
```

`SharedPreferencesStreakStore` keys:

| Key | Type | Meaning |
|---|---|---|
| `streak_current` | int | Consecutive completed days as stored |
| `streak_longest` | int | Best recorded streak |
| `streak_last_completed` | String `YYYY-MM-DD` | Local date of the last completed session |

Load behavior:

- Missing keys use the defaults `0`, `0`, `null`.
- Invalid integer values become `0`; negative values are clamped to `0`.
- An unparsable or invalid date becomes `null` (no active streak) while the
  stored longest is preserved.
- Corrupt data never throws; the app opens with a safe state.

Save writes all three keys and awaits completion. Streak data is not sensitive,
so Shared Preferences (not secure storage) is correct.

`InMemoryStreakStore` holds one `Streak` value for tests; its constructor may
accept an initial value.

## Controller

`StreakController extends ChangeNotifier`:

```dart
StreakController({
  required StreakStore store,
  DateTime Function()? now,
});
```

- `now` defaults to `DateTime.now`; tests inject a fixed clock.
- `Future<void> load()` reads the store and notifies; a load failure leaves the
  controller at `Streak.empty` and is debug-logged, never thrown.
- Getters:
  - `int get currentStreak` → `_streak.currentOn(now())`
  - `int get longestStreak` → `_streak.longestOn(now())`
  - `bool get studiedToday` → `_streak.completedOn(now())`
  - `bool get hasActiveStreak` → `currentStreak > 0`
- `Future<void> recordSessionCompleted()`:
  1. computes `_streak.recordCompletion(now())`,
  2. if unchanged, returns without notifying or saving,
  3. updates `_streak`, calls `notifyListeners()` synchronously (the pill
     updates immediately),
  4. awaits `store.save(_streak)`; a save failure is caught and debug-logged.
     The in-memory value stays for the rest of the session, and quiz
     completion is never interrupted.

Same-day repeats are no-ops at step 2, so two sessions on one day increment
once. The controller is disposed by the widget that owns it per the project's
disposal conventions (owned by `main` for the app lifetime).

## Wiring

`main()`:

1. `WidgetsFlutterBinding.ensureInitialized()` (already present).
2. Resolve Shared Preferences; on failure fall back to `InMemoryStreakStore`
   so startup is never blocked.
3. Create `StreakController`, `await streak.load()`.
4. Pass it to `MindScroll` and then `Dashboard`.

`Dashboard` and `FolderDetailScreen` gain a required `StreakController streak`
field. Both pass the same callback shape to `ReelQuizFeed`:

```dart
onCompleted: () {
  unawaited(_library.markReviewed(studySet.id));
  unawaited(widget.streak.recordSessionCompleted());
}
```

The quiz feed itself is unchanged: `onCompleted` already fires once per session
when the summary page is reached.

## UI

### Dashboard pill

- Wrapped in `ListenableBuilder(listenable: widget.streak)` so completion
  updates it without rebuilding the whole dashboard.
- Text:
  - `currentStreak > 0` (studied today or carried from yesterday) →
    `🔥 <n> Day Streak`
  - `currentStreak == 0` → `🔥 Start your streak`
- Retains the streak palette from `MindScrollColors`
  (`streakContainer` / `onStreakContainer`).
- Minimum 48×48 tap target (the existing control is shorter); the header's
  88px height accommodates a 48px control.
- Tapping opens `StreakDetailsSheet`; the old hardcoded snackbar is removed.

### Details sheet (`lib/views/streak_details_sheet.dart`)

A `StatelessWidget` with `static Future<void> show(BuildContext, StreakController)`.
Content:

- Title: `Your streak`.
- Current: large number plus `day streak`; at zero show `No active streak yet`
  instead of a number-and-label pair.
- Today row:
  - studied today → check icon and `Studied today`;
  - otherwise → `Not studied yet today` and
    `Finish a quiz set to count today.`
- Longest: label `Longest streak`, value `<n> day` for 1 and `<n> days`
  otherwise.
- Explainer: `A day counts when you finish a quiz session. Consecutive days
  grow your streak; a missed day resets it.`
- A `Got it` button dismisses the sheet.
- Theme-role colors and the existing Inter text styles; no new colors.

The sheet takes the controller and wraps its content in `ListenableBuilder`,
so it stays correct if state changes while open.

## Time and edge cases

- **Local calendar day**: completion uses the device's local date at the time
  the session finishes.
- **Midnight**: a session finishing at 00:01 counts for the new day; one at
  23:59 counts for the old day.
- **Broken streak display**: once the last completion is older than yesterday,
  the pill shows `Start your streak` and `currentStreak` is 0 without any write.
  Completing then stores 1 and preserves the longest.
- **Same-day repeats**: no increment, no notification, no write.
- **Clock rollback / future last date**: treated as active; completions on or
  before that date are no-ops, avoiding double counts.
- **Month/year boundaries** work through date-only comparison; covered by
  tests.
- **Existing installs**: keys are absent, so the streak starts at 0. The
  previous demo value of 5 disappears; no data is migrated or rewritten.
- **Folder-detail sessions**: recorded identically; the dashboard behind it
  updates through the shared controller.

## Error handling

| Failure | Behavior |
|---|---|
| Shared Preferences plugin unavailable at startup | In-memory store fallback; app launches; streak not persisted this run |
| Corrupt/missing stored values | Safe defaults; no throw |
| Save failure after completion | In-memory value retained; completion succeeds; debug log only |
| Load failure | Empty streak; no throw |

Streaks are motivational, not critical data; no user-facing error surfaces.

## Testing

Test-first at each boundary.

**Model (`test/streak_test.dart`)**

- empty → first completion;
- same-day idempotence;
- consecutive-day increment;
- one-day gap resets to 1 while preserving longest;
- longest grows only when exceeded;
- `currentOn` returns 0 when stale;
- time-of-day is ignored (08:00 vs 22:00 same date);
- month/year boundary (2026-12-31 → 2027-01-01);
- future last date is treated as active and cannot double-count.

**Store (`test/streak_test.dart`)**

- Shared Preferences round-trip via `SharedPreferences.setMockInitialValues`;
- missing keys → empty;
- malformed date → no active streak with longest preserved;
- negative/invalid integers → 0;
- in-memory store round-trip.

**Controller (`test/streak_test.dart`)**

- `load()` populates getters and notifies;
- fixed clock drives `studiedToday` and `currentStreak`;
- `recordSessionCompleted()` saves and notifies once;
- same-day call does not notify or save again;
- gap resets to 1;
- save failure keeps the in-memory value and does not throw;
- load failure yields an empty streak without throwing.

**Widget (`test/streak_widget_test.dart` and updates to `test/widget_test.dart`)**

- dashboard shows `🔥 Start your streak` for an empty streak;
- dashboard shows `🔥 <n> Day Streak` for an active/stored streak;
- tapping the pill opens the details sheet with current, today status, longest
  and explainer;
- sheet reflects `Studied today` after a completion;
- completing a session from the dashboard updates the pill (drive the existing
  summary flow, pop back, assert the new value);
- completing from folder detail calls the shared controller;
- the pill's tap target is at least 48×48;
- existing expectations that hardcode `🔥 5 Day Streak` are updated.

All existing dashboard constructions in `test/widget_test.dart` and
`test/pdf_import_widget_test.dart` receive a test `StreakController` backed by
`InMemoryStreakStore` with a fixed clock. `test/test_doubles.dart` gains any
shared fake/helper.

## Dependency

Add `shared_preferences` at the latest compatible 2.x version resolved by
`flutter pub add`. Generated plugin registrants for the new plugin (iOS,
Linux, macOS, Windows) are part of the feature commit. Android requires no
source change.

## Verification

1. `dart format --output=none --set-exit-if-changed lib test` — exit 0,
   0 changes.
2. `flutter analyze` — no issues.
3. `flutter test` — all tests pass, including the new streak suites
   (red-before-green evidence recorded for each boundary).
4. Standard `flutter build apk --profile --target-platform android-arm64`
   without `-P` overrides.
5. If the device is unlocked: install in place, confirm the real pill, open the
   details sheet, complete a short session and confirm the increment, then
   force-stop/relaunch to confirm persistence. If locked/unavailable, record
   that device inspection was not possible and do not claim it.
6. Update `docs/progress-log.md`, `docs/AI-HANDOFF.md`, `README.md` (feature
   row, roadmap, architecture, test count) and commit the code, tests, docs and
   generated registrants. Do not rewrite existing saved sets or user data.

## Open questions

None. The completion trigger, persistence mechanism, UI scope and architecture
were explicitly chosen during the design discussion.

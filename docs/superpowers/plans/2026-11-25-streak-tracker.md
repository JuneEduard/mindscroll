# Daily Streak Tracker Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the hardcoded dashboard streak pill with a real daily streak that increments when a quiz session is finished, persists across restarts, and opens a details sheet.

**Architecture:** A pure `Streak` model owns calendar-day rules; a `StreakStore` interface persists `{current, longest, lastCompletedDate}` through Shared Preferences (with an in-memory fake); a `StreakController` (`ChangeNotifier`, injectable clock) loads, notifies and records completions. `main()` wires it through `MindScroll` → `Dashboard` → `FolderDetailScreen`; both quiz entry points record completion alongside `markReviewed`. The dashboard pill listens to the controller and opens `StreakDetailsSheet`.

**Tech Stack:** Flutter 3.47.8 / Dart 3.13, native `ChangeNotifier`, `shared_preferences`, `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-11-25-streak-tracker-design.md`

## Global Constraints

- Flutter SDK commands use the absolute path `/c/Projects/flutter_sdk/flutter/bin/...` (Git Bash on Windows).
- Add **only** `shared_preferences`; no other dependency.
- Follow the project's native state management: `StatefulWidget` + `ChangeNotifier` only.
- No SQLite schema change and no migration; SQLite stays schema v4.
- No existing saved set, question or user data may be rewritten.
- Exact copy: pill `🔥 <n> Day Streak` / `🔥 Start your streak`; sheet title `Your streak`; zero state `No active streak yet`; studied row `Studied today`; unstudied row `Not studied yet today` and `Finish a quiz set to count today.`; longest label `Longest streak`; explainer `A day counts when you finish a quiz session. Consecutive days grow your streak; a missed day resets it.`; dismiss button `Got it`.
- Shared Preferences keys: `streak_current` (int), `streak_longest` (int), `streak_last_completed` (`YYYY-MM-DD` String).
- Pill tap target must be at least 48×48 logical pixels.
- Date comparisons use calendar year/month/day only (never `Duration`) and an injectable clock.
- No live AI request may be made during verification.
- Every commit message ends with:
  `Co-Authored-By: Claude Code <noreply@anthropic.com>`
- Do not commit the six pre-existing line-ending-only generated registrant diffs unless the file's diff contains a `shared_preferences` registration added by this work.

---

### Task 1: Streak model

**Files:**
- Create: `lib/models/streak.dart`
- Test: `test/streak_model_test.dart`

**Interfaces:**
- Produces: `class Streak` with `const Streak({int current = 0, int longest = 0, DateTime? lastCompletedDate})`, `static const Streak empty`, `bool completedOn(DateTime day)`, `int currentOn(DateTime today)`, `int longestOn(DateTime today)`, `Streak recordCompletion(DateTime today)`.

- [ ] **Step 1: Write the failing model tests**

Create `test/streak_model_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/models/streak.dart';

void main() {
  group('Streak', () {
    test('first completion starts a one-day streak', () {
      final streak = Streak.empty.recordCompletion(
        DateTime(2026, 11, 25, 23, 59),
      );

      expect(streak.current, 1);
      expect(streak.longest, 1);
      expect(streak.lastCompletedDate, DateTime(2026, 11, 25));
      expect(streak.completedOn(DateTime(2026, 11, 25)), isTrue);
    });

    test('same-day completion is idempotent', () {
      final streak = Streak.empty.recordCompletion(DateTime(2026, 11, 25, 8));
      final after = streak.recordCompletion(DateTime(2026, 11, 25, 22));

      expect(identical(after, streak), isTrue);
      expect(after.current, 1);
      expect(after.longest, 1);
    });

    test('consecutive days increment current and longest', () {
      var streak = Streak.empty.recordCompletion(DateTime(2026, 11, 25));
      streak = streak.recordCompletion(DateTime(2026, 11, 26));
      streak = streak.recordCompletion(DateTime(2026, 11, 27));

      expect(streak.current, 3);
      expect(streak.longest, 3);
      expect(streak.lastCompletedDate, DateTime(2026, 11, 27));
    });

    test('a missed day resets current but preserves longest', () {
      var streak = Streak.empty.recordCompletion(DateTime(2026, 11, 25));
      for (var day = 26; day <= 30; day++) {
        streak = streak.recordCompletion(DateTime(2026, 11, day));
      }
      expect(streak.current, 6);
      expect(streak.longest, 6);

      final restart = streak.recordCompletion(DateTime(2026, 12, 2));

      expect(restart.current, 1);
      expect(restart.longest, 6);
      expect(restart.lastCompletedDate, DateTime(2026, 12, 2));
    });

    test('currentOn returns zero once a whole day is missed', () {
      final streak = Streak.empty.recordCompletion(DateTime(2026, 11, 25));

      expect(streak.currentOn(DateTime(2026, 11, 25, 23, 59)), 1);
      expect(streak.currentOn(DateTime(2026, 11, 26, 0, 1)), 1);
      expect(streak.currentOn(DateTime(2026, 11, 27, 0, 1)), 0);
    });

    test('time of day is ignored', () {
      final streak = Streak(
        current: 4,
        longest: 4,
        lastCompletedDate: DateTime(2026, 11, 25, 21, 30),
      );

      expect(streak.completedOn(DateTime(2026, 11, 25, 0, 1)), isTrue);
      expect(streak.currentOn(DateTime(2026, 11, 26, 23, 59)), 4);
    });

    test('month and year boundaries are consecutive days', () {
      var streak = Streak.empty.recordCompletion(
        DateTime(2026, 12, 31, 23, 59),
      );
      streak = streak.recordCompletion(DateTime(2027, 1, 1, 0, 1));

      expect(streak.current, 2);
      expect(streak.longest, 2);
      expect(streak.lastCompletedDate, DateTime(2027, 1, 1));
    });

    test('a future last date stays active and cannot double count', () {
      final future = Streak(
        current: 3,
        longest: 3,
        lastCompletedDate: DateTime(2026, 11, 27),
      );

      expect(future.currentOn(DateTime(2026, 11, 25)), 3);

      final after = future.recordCompletion(DateTime(2026, 11, 25));

      expect(identical(after, future), isTrue);
      expect(after.current, 3);
      expect(after.longest, 3);
    });

    test('longestOn never reports less than the active run', () {
      final streak = Streak(
        current: 8,
        longest: 5,
        lastCompletedDate: DateTime(2026, 11, 24),
      );

      expect(streak.longestOn(DateTime(2026, 11, 25)), 8);
    });
  });
}
```

- [ ] **Step 2: Run the tests and confirm the missing-file failure**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter test test/streak_model_test.dart
```

Expected: FAIL — `Error: Couldn't resolve the package 'mindscroll/models/streak.dart'` / `Target of URI doesn't exist`.

- [ ] **Step 3: Implement the model**

Create `lib/models/streak.dart`:

```dart
/// Immutable daily-streak state for the study habit tracker.
///
/// Dates are compared by local calendar day only, so the time of day and
/// daylight-saving transitions never shift a boundary. [lastCompletedDate]
/// is stored at local midnight and its time component is ignored.
class Streak {
  const Streak({
    this.current = 0,
    this.longest = 0,
    this.lastCompletedDate,
  });

  static const empty = Streak();

  final int current;
  final int longest;
  final DateTime? lastCompletedDate;

  /// True when [lastCompletedDate] falls on the same calendar date as [day].
  bool completedOn(DateTime day) {
    final last = lastCompletedDate;
    return last != null && _dateOnly(last) == _dateOnly(day);
  }

  /// Current streak as seen on [today]: 0 once a whole day has been missed.
  ///
  /// A last date in the future (possible after a device clock rollback) is
  /// treated as still active instead of losing the streak.
  int currentOn(DateTime today) {
    final last = lastCompletedDate;
    if (last == null) return 0;
    final lastDate = _dateOnly(last);
    return lastDate.isBefore(_previousDate(today)) ? 0 : current;
  }

  /// Best recorded streak, including any currently active run.
  int longestOn(DateTime today) {
    final active = currentOn(today);
    return active > longest ? active : longest;
  }

  /// Returns the state after completing a session on [today].
  ///
  /// A second completion on the same day is a no-op. A completion on or
  /// before a future-stamped last date (clock rollback) is also a no-op, so
  /// it cannot double-count when the clock is corrected.
  Streak recordCompletion(DateTime today) {
    final last = lastCompletedDate;
    final date = _dateOnly(today);
    if (last != null && !date.isAfter(_dateOnly(last))) return this;

    final nextCurrent =
        last != null && _dateOnly(last) == _previousDate(date) ? current + 1 : 1;
    return Streak(
      current: nextCurrent,
      longest: nextCurrent > longest ? nextCurrent : longest,
      lastCompletedDate: date,
    );
  }

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  /// Calendar arithmetic rather than `subtract(Duration(days: 1))`, which
  /// can cross a DST boundary and land on 23:00 or 01:00 instead of midnight.
  static DateTime _previousDate(DateTime date) =>
      DateTime(date.year, date.month, date.day - 1);
}
```

- [ ] **Step 4: Run the model tests to verify they pass**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter test test/streak_model_test.dart
```

Expected: PASS — all 9 tests pass.

- [ ] **Step 5: Format and commit**

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format lib/models/streak.dart test/streak_model_test.dart
git add lib/models/streak.dart test/streak_model_test.dart
git commit -m "$(cat <<'EOF'
Streak: add calendar-day streak model

Pure immutable streak state with idempotent same-day completion, calendar-day
comparisons that ignore time-of-day and DST, longest-streak preservation and a
broken-streak display of zero.

Co-Authored-By: Claude Code <noreply@anthropic.com>
EOF
)"
```

---

### Task 2: Shared Preferences streak store

**Files:**
- Modify: `pubspec.yaml`, `pubspec.lock` (dependency)
- Create: `lib/data/streak_store.dart`
- Test: `test/streak_store_test.dart`

**Interfaces:**
- Consumes: `Streak` from Task 1.
- Produces: `abstract class StreakStore { Future<Streak> load(); Future<void> save(Streak streak); }`, `class SharedPreferencesStreakStore implements StreakStore` with constructor `SharedPreferencesStreakStore(SharedPreferences preferences)`, and `class InMemoryStreakStore implements StreakStore` with constructor `InMemoryStreakStore([Streak initial = Streak.empty])`.

- [ ] **Step 1: Add the dependency**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter pub add shared_preferences
```

Expected: resolves the latest compatible 2.x release and updates `pubspec.yaml`, `pubspec.lock` and generated plugin registration files. Record the resolved version.

- [ ] **Step 2: Write the failing store tests**

Create `test/streak_store_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/data/streak_store.dart';
import 'package:mindscroll/models/streak.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SharedPreferencesStreakStore> storeWith(
    Map<String, Object> values,
  ) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferencesStreakStore(await SharedPreferences.getInstance());
  }

  group('SharedPreferencesStreakStore', () {
    test('round-trips a streak', () async {
      final store = await storeWith({});
      await store.save(
        Streak(
          current: 4,
          longest: 9,
          lastCompletedDate: DateTime(2026, 11, 25),
        ),
      );

      final loaded = await store.load();

      expect(loaded.current, 4);
      expect(loaded.longest, 9);
      expect(loaded.lastCompletedDate, DateTime(2026, 11, 25));
    });

    test('missing values produce an empty streak', () async {
      final loaded = await (await storeWith({})).load();

      expect(loaded.current, 0);
      expect(loaded.longest, 0);
      expect(loaded.lastCompletedDate, isNull);
    });

    test('corrupt values fall back without throwing', () async {
      final store = await storeWith({
        'streak_current': 'corrupt',
        'streak_longest': -5,
        'streak_last_completed': 'not-a-date',
      });

      final loaded = await store.load();

      expect(loaded.current, 0);
      expect(loaded.longest, 0);
      expect(loaded.lastCompletedDate, isNull);
    });

    test('an invalid calendar date is rejected', () async {
      final store = await storeWith({
        'streak_current': 2,
        'streak_longest': 6,
        'streak_last_completed': '2026-02-30',
      });

      final loaded = await store.load();

      expect(loaded.current, 2);
      expect(loaded.longest, 6);
      expect(loaded.lastCompletedDate, isNull);
    });

    test('saving a null last date removes the stored date', () async {
      final store = await storeWith({
        'streak_last_completed': '2026-11-25',
      });

      await store.save(const Streak(current: 0, longest: 2));

      final loaded = await store.load();
      expect(loaded.current, 0);
      expect(loaded.longest, 2);
      expect(loaded.lastCompletedDate, isNull);
    });
  });

  group('InMemoryStreakStore', () {
    test('starts from the supplied value and round-trips saves', () async {
      final store = InMemoryStreakStore(const Streak(current: 2, longest: 3));
      expect((await store.load()).current, 2);

      await store.save(
        Streak(
          current: 4,
          longest: 4,
          lastCompletedDate: DateTime(2026, 11, 25),
        ),
      );

      final loaded = await store.load();
      expect(loaded.current, 4);
      expect(loaded.lastCompletedDate, DateTime(2026, 11, 25));
    });
  });
}
```

- [ ] **Step 3: Run the tests and confirm the missing-store failure**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter test test/streak_store_test.dart
```

Expected: FAIL — `Target of URI doesn't exist: 'package:mindscroll/data/streak_store.dart'`.

- [ ] **Step 4: Implement the stores**

Create `lib/data/streak_store.dart`:

```dart
import 'package:shared_preferences/shared_preferences.dart';

import '../models/streak.dart';

/// Persistence boundary for the daily streak. Shared Preferences is the
/// production implementation; tests use [InMemoryStreakStore].
abstract class StreakStore {
  Future<Streak> load();
  Future<void> save(Streak streak);
}

class SharedPreferencesStreakStore implements StreakStore {
  SharedPreferencesStreakStore(this._preferences);

  static const _currentKey = 'streak_current';
  static const _longestKey = 'streak_longest';
  static const _lastCompletedKey = 'streak_last_completed';

  final SharedPreferences _preferences;

  @override
  Future<Streak> load() async => Streak(
    current: _readInt(_currentKey),
    longest: _readInt(_longestKey),
    lastCompletedDate: _parseDate(_readString(_lastCompletedKey)),
  );

  @override
  Future<void> save(Streak streak) async {
    await _preferences.setInt(_currentKey, streak.current);
    await _preferences.setInt(_longestKey, streak.longest);
    final last = streak.lastCompletedDate;
    if (last == null) {
      await _preferences.remove(_lastCompletedKey);
    } else {
      await _preferences.setString(_lastCompletedKey, _formatDate(last));
    }
  }

  int _readInt(String key) {
    final value = _preferences.get(key);
    return value is int && value >= 0 ? value : 0;
  }

  String? _readString(String key) {
    final value = _preferences.get(key);
    return value is String ? value : null;
  }

  static String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static DateTime? _parseDate(String? value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return null;
    // Reject values Dart normalizes instead of parsing literally, such as
    // 2026-02-30 -> 2026-03-02.
    if (_formatDate(parsed) != value) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }
}

class InMemoryStreakStore implements StreakStore {
  InMemoryStreakStore([this._streak = Streak.empty]);

  Streak _streak;

  @override
  Future<Streak> load() async => _streak;

  @override
  Future<void> save(Streak streak) async {
    _streak = streak;
  }
}
```

- [ ] **Step 5: Run the store tests to verify they pass**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter test test/streak_store_test.dart
```

Expected: PASS — all 6 tests pass.

- [ ] **Step 6: Format, inspect registrants and commit**

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format lib/data/streak_store.dart test/streak_store_test.dart
git status --short
git diff -- ios/Runner/GeneratedPluginRegistrant.m macos/Flutter/GeneratedPluginRegistrant.swift windows/flutter/generated_plugin_registrant.cc linux/flutter/generated_plugin_registrant.cc linux/flutter/generated_plugins.cmake windows/flutter/generated_plugins.cmake
```

Stage `pubspec.yaml`, `pubspec.lock`, the new store and its test. Also stage any registrant file whose diff names `shared_preferences`; leave a registrant out if its only diff is line endings. Then commit:

```bash
git add pubspec.yaml pubspec.lock lib/data/streak_store.dart test/streak_store_test.dart
# Add specific generated registrant paths only if their diff contains shared_preferences:
# git add ios/Runner/GeneratedPluginRegistrant.m
# git add macos/Flutter/GeneratedPluginRegistrant.swift
# git add windows/flutter/generated_plugin_registrant.cc
# git add linux/flutter/generated_plugin_registrant.cc
# git add linux/flutter/generated_plugins.cmake
# git add windows/flutter/generated_plugins.cmake
git commit -m "$(cat <<'EOF'
Streak: persist streaks with Shared Preferences

Add a StreakStore boundary with a tolerant Shared Preferences implementation
and an in-memory test double. Missing, malformed or type-mismatched values fall
back to safe defaults without throwing.

Co-Authored-By: Claude Code <noreply@anthropic.com>
EOF
)"
```

---

### Task 3: Streak controller

**Files:**
- Create: `lib/controllers/streak_controller.dart`
- Test: `test/streak_controller_test.dart`

**Interfaces:**
- Consumes: `Streak` (Task 1), `StreakStore` / `InMemoryStreakStore` (Task 2).
- Produces: `class StreakController extends ChangeNotifier` with constructor `StreakController({required StreakStore store, DateTime Function()? now})`, `Future<void> load()`, `Future<void> recordSessionCompleted()`, getters `int get currentStreak`, `int get longestStreak`, `bool get studiedToday`, `bool get hasActiveStreak`.

- [ ] **Step 1: Write the failing controller tests**

Create `test/streak_controller_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/streak_controller.dart';
import 'package:mindscroll/data/streak_store.dart';
import 'package:mindscroll/models/streak.dart';

class CountingStreakStore implements StreakStore {
  CountingStreakStore([this.initial = Streak.empty]);

  Streak initial;
  int loadCalls = 0;
  int saveCalls = 0;
  Streak? saved;

  @override
  Future<Streak> load() async {
    loadCalls++;
    return initial;
  }

  @override
  Future<void> save(Streak streak) async {
    saveCalls++;
    saved = streak;
    initial = streak;
  }
}

class FailingStreakStore implements StreakStore {
  @override
  Future<Streak> load() async => throw StateError('load failed');

  @override
  Future<void> save(Streak streak) async => throw StateError('save failed');
}

void main() {
  group('StreakController', () {
    test('load populates getters and notifies', () async {
      final now = DateTime(2026, 11, 25, 9);
      final store = CountingStreakStore(
        Streak(
          current: 2,
          longest: 4,
          lastCompletedDate: DateTime(2026, 11, 24),
        ),
      );
      final controller = StreakController(store: store, now: () => now);
      var notifications = 0;
      controller.addListener(() => notifications++);

      await controller.load();

      expect(controller.currentStreak, 2);
      expect(controller.longestStreak, 4);
      expect(controller.studiedToday, isFalse);
      expect(controller.hasActiveStreak, isTrue);
      expect(notifications, 1);
      expect(store.loadCalls, 1);
    });

    test('recording a completion updates and persists once', () async {
      final now = DateTime(2026, 11, 25, 9);
      final store = CountingStreakStore();
      final controller = StreakController(store: store, now: () => now);
      await controller.load();
      var notifications = 0;
      controller.addListener(() => notifications++);

      await controller.recordSessionCompleted();

      expect(controller.currentStreak, 1);
      expect(controller.longestStreak, 1);
      expect(controller.studiedToday, isTrue);
      expect(store.saveCalls, 1);
      expect(store.saved?.current, 1);
      expect(notifications, 1);
    });

    test('a second session on the same day does not count again', () async {
      final now = DateTime(2026, 11, 25, 9);
      final store = CountingStreakStore();
      final controller = StreakController(store: store, now: () => now);
      await controller.load();
      await controller.recordSessionCompleted();
      var notifications = 0;
      controller.addListener(() => notifications++);

      await controller.recordSessionCompleted();

      expect(controller.currentStreak, 1);
      expect(store.saveCalls, 1);
      expect(notifications, 0);
    });

    test('a completion after a missed day restarts at one', () async {
      final now = DateTime(2026, 11, 25, 9);
      final store = CountingStreakStore(
        Streak(
          current: 5,
          longest: 5,
          lastCompletedDate: DateTime(2026, 11, 20),
        ),
      );
      final controller = StreakController(store: store, now: () => now);
      await controller.load();
      expect(controller.currentStreak, 0);

      await controller.recordSessionCompleted();

      expect(controller.currentStreak, 1);
      expect(controller.longestStreak, 5);
    });

    test('save failure keeps the in-memory streak and does not throw', () async {
      final now = DateTime(2026, 11, 25, 9);
      final controller = StreakController(
        store: FailingStreakStore(),
        now: () => now,
      );

      await controller.recordSessionCompleted();

      expect(controller.currentStreak, 1);
      expect(controller.studiedToday, isTrue);
    });

    test('load failure falls back to an empty streak and notifies', () async {
      final controller = StreakController(
        store: FailingStreakStore(),
        now: () => DateTime(2026, 11, 25),
      );
      var notifications = 0;
      controller.addListener(() => notifications++);

      await controller.load();

      expect(controller.currentStreak, 0);
      expect(controller.studiedToday, isFalse);
      expect(notifications, 1);
    });
  });
}
```

- [ ] **Step 2: Run the tests and confirm the missing-controller failure**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter test test/streak_controller_test.dart
```

Expected: FAIL — `Target of URI doesn't exist: 'package:mindscroll/controllers/streak_controller.dart'`.

- [ ] **Step 3: Implement the controller**

Create `lib/controllers/streak_controller.dart`:

```dart
import 'package:flutter/foundation.dart';

import '../data/streak_store.dart';
import '../models/streak.dart';

/// Native ChangeNotifier ViewModel for the daily streak.
///
/// [now] is injectable so calendar-day behavior is deterministic in tests.
/// Streak data is motivational, not critical: load/save failures are logged
/// and never interrupt the quiz flow.
class StreakController extends ChangeNotifier {
  StreakController({required StreakStore store, DateTime Function()? now})
    : _store = store,
      _now = now ?? DateTime.now;

  final StreakStore _store;
  final DateTime Function() _now;
  Streak _streak = Streak.empty;

  int get currentStreak => _streak.currentOn(_now());
  int get longestStreak => _streak.longestOn(_now());
  bool get studiedToday => _streak.completedOn(_now());
  bool get hasActiveStreak => currentStreak > 0;

  Future<void> load() async {
    try {
      _streak = await _store.load();
    } catch (error) {
      debugPrint('Streak load failed: $error');
      _streak = Streak.empty;
    }
    notifyListeners();
  }

  /// Records one finished quiz session. Same-day repeats are no-ops and do
  /// not notify or write.
  Future<void> recordSessionCompleted() async {
    final next = _streak.recordCompletion(_now());
    if (identical(next, _streak)) return;

    _streak = next;
    notifyListeners();
    try {
      await _store.save(_streak);
    } catch (error) {
      debugPrint('Streak save failed: $error');
    }
  }
}
```

- [ ] **Step 4: Run the controller tests to verify they pass**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter test test/streak_controller_test.dart
```

Expected: PASS — all 6 tests pass.

- [ ] **Step 5: Format and commit**

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format lib/controllers/streak_controller.dart test/streak_controller_test.dart
git add lib/controllers/streak_controller.dart test/streak_controller_test.dart
git commit -m "$(cat <<'EOF'
Streak: add streak controller with injectable clock

Load, notify and record completed sessions with same-day idempotence. Load and
save failures degrade gracefully so quiz completion is never interrupted.

Co-Authored-By: Claude Code <noreply@anthropic.com>
EOF
)"
```

---

### Task 4: Wire the controller and record completed sessions

**Files:**
- Modify: `lib/main.dart`
- Modify: `lib/views/dashboard.dart`
- Modify: `lib/views/folder_detail.dart`
- Modify: `test/test_doubles.dart`
- Modify: `test/widget_test.dart`
- Modify: `test/pdf_import_widget_test.dart`
- Create: `test/streak_widget_test.dart`

**Interfaces:**
- Consumes: `StreakController` (Task 3), `SharedPreferencesStreakStore` / `InMemoryStreakStore` (Task 2).
- Produces: `MindScroll({..., required StreakController streak})`, `Dashboard({..., required StreakController streak})`, `FolderDetailScreen({..., required StreakController streak})`, `StreakController emptyStreakController()` test helper. The dashboard pill is still hardcoded in this task; Task 5 replaces it.

- [ ] **Step 1: Write the failing wiring tests**

Create `test/streak_widget_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/controllers/streak_controller.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/data/streak_store.dart';
import 'package:mindscroll/main.dart';
import 'package:mindscroll/models/streak.dart';

import 'test_doubles.dart';

void usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0; // logical 360x800
  addTearDown(tester.view.reset);
}

Future<StreakController> loadStreak(
  Streak initial,
  DateTime Function() now,
) async {
  final controller = StreakController(
    store: InMemoryStreakStore(initial),
    now: now,
  );
  await controller.load();
  return controller;
}

Future<void> pumpStreakApp(
  WidgetTester tester,
  StreakController streak,
) async {
  final library = LibraryController(repository: InMemoryLibraryRepository());
  await library.load();
  await tester.pumpWidget(
    MindScroll(
      library: library,
      settingsStore: InMemoryAiSettingsStore(),
      pdfPicker: const FakePdfPicker(),
      pdfTextService: const FakePdfTextService(),
      questionGenerator: const FakeQuestionGenerator(),
      streak: streak,
    ),
  );
  await tester.pumpAndSettle();
}

/// Starts the first visible set and swipes to the session summary.
Future<void> completeFirstVisibleSet(WidgetTester tester) async {
  await tester.tap(find.text('▶ Start').first);
  await tester.pumpAndSettle();
  for (var page = 0; page < 6; page++) {
    await tester.fling(find.byType(PageView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();
    if (find.text('Set complete!').evaluate().isNotEmpty) return;
  }
  fail('Session summary was not reached');
}

void main() {
  testWidgets('finishing a dashboard session records the streak', (
    tester,
  ) async {
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak.empty,
      () => DateTime(2026, 11, 25, 9),
    );
    await pumpStreakApp(tester, streak);

    await completeFirstVisibleSet(tester);

    expect(streak.studiedToday, isTrue);
    expect(streak.currentStreak, 1);
    expect(streak.longestStreak, 1);
  });

  testWidgets('finishing a folder-detail session records the streak', (
    tester,
  ) async {
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak.empty,
      () => DateTime(2026, 11, 25, 9),
    );
    await pumpStreakApp(tester, streak);

    await tester.tap(find.text('📁 COMP4521'));
    await tester.pumpAndSettle();
    await completeFirstVisibleSet(tester);

    expect(streak.studiedToday, isTrue);
    expect(streak.currentStreak, 1);
  });
}
```

- [ ] **Step 2: Run the wiring tests and confirm the compile failure**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter test test/streak_widget_test.dart
```

Expected: FAIL — `No named parameter with the name 'streak'` for `MindScroll`.

- [ ] **Step 3: Add the test helper**

In `test/test_doubles.dart`, add these imports at the top:

```dart
import 'package:mindscroll/controllers/streak_controller.dart';
import 'package:mindscroll/data/streak_store.dart';
```

Append at the end of the file:

```dart
/// Unloaded empty streak controller for widget tests that do not exercise
/// streak state. Getters already return the empty-streak values.
StreakController emptyStreakController() =>
    StreakController(store: InMemoryStreakStore());
```

- [ ] **Step 4: Wire production code**

In `lib/main.dart`, add imports:

```dart
import 'package:shared_preferences/shared_preferences.dart';

import 'controllers/streak_controller.dart';
import 'data/streak_store.dart';
```

Replace `main()` with:

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final library = LibraryController(repository: SqliteLibraryRepository());
  await library.load(); // offline-first: DB is ready before the first frame
  final streak = StreakController(store: await _buildStreakStore());
  await streak.load();
  final settingsStore = SecureAiSettingsStore();
  final pdfPicker = FilePdfPicker();
  final pdfTextService = ReadPdfTextService();
  final questionGenerator = DeepSeekQuestionGenerator(
    transport: DartIoHttpTransport(),
  );
  runApp(
    MindScroll(
      library: library,
      streak: streak,
      settingsStore: settingsStore,
      pdfPicker: pdfPicker,
      pdfTextService: pdfTextService,
      questionGenerator: questionGenerator,
    ),
  );
}

/// Streak persistence must never block startup: if the plugin is unavailable
/// the app runs with an in-memory streak for this session.
Future<StreakStore> _buildStreakStore() async {
  try {
    return SharedPreferencesStreakStore(await SharedPreferences.getInstance());
  } catch (error) {
    debugPrint('Shared Preferences unavailable, streaks will not persist: $error');
    return InMemoryStreakStore();
  }
}
```

Add `streak` to `MindScroll`:

```dart
  const MindScroll({
    super.key,
    required this.library,
    required this.streak,
    required this.settingsStore,
    required this.pdfPicker,
    required this.pdfTextService,
    required this.questionGenerator,
  });

  final LibraryController library;
  final StreakController streak;
```

Pass it to the dashboard:

```dart
      home: Dashboard(
        library: library,
        streak: streak,
        settingsStore: settingsStore,
        pdfPicker: pdfPicker,
        pdfTextService: pdfTextService,
        questionGenerator: questionGenerator,
      ),
```

In `lib/views/dashboard.dart`, add imports:

```dart
import 'dart:async';

import '../controllers/streak_controller.dart';
```

(Keep the existing `package:flutter/material.dart` import first; `dart:async` goes above it.)

Add the constructor field:

```dart
  const Dashboard({
    super.key,
    required this.library,
    required this.streak,
    required this.settingsStore,
    required this.pdfPicker,
    required this.pdfTextService,
    required this.questionGenerator,
  });

  final LibraryController library;
  final StreakController streak;
```

Replace the dashboard `_startQuiz` completion callback with:

```dart
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReelQuizFeed(
          studySet: studySet,
          onCompleted: () {
            unawaited(_library.markReviewed(studySet.id));
            unawaited(widget.streak.recordSessionCompleted());
          },
        ),
      ),
    );
```

In `_openFolder`, pass the controller:

```dart
        builder: (_) => FolderDetailScreen(
          folderId: folder.id,
          library: _library,
          streak: widget.streak,
          settingsStore: widget.settingsStore,
          pdfPicker: widget.pdfPicker,
          pdfTextService: widget.pdfTextService,
          questionGenerator: widget.questionGenerator,
        ),
```

In `lib/views/folder_detail.dart`, add imports:

```dart
import 'dart:async';

import '../controllers/streak_controller.dart';
```

Add the constructor field:

```dart
  const FolderDetailScreen({
    super.key,
    required this.folderId,
    required this.library,
    required this.streak,
    required this.settingsStore,
    required this.pdfPicker,
    required this.pdfTextService,
    required this.questionGenerator,
  });

  final String folderId;
  final LibraryController library;
  final StreakController streak;
```

Replace its `_startQuiz` completion callback with:

```dart
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReelQuizFeed(
          studySet: studySet,
          onCompleted: () {
            unawaited(_library.markReviewed(studySet.id));
            unawaited(widget.streak.recordSessionCompleted());
          },
        ),
      ),
    );
```

- [ ] **Step 5: Update existing app constructions in tests**

In `test/widget_test.dart`, add these imports:

```dart
import 'package:mindscroll/controllers/streak_controller.dart';
```

Replace `hermeticApp` and `seededApp` with:

```dart
MindScroll hermeticApp(
  LibraryController library, {
  StreakController? streak,
}) => MindScroll(
  library: library,
  streak: streak ?? emptyStreakController(),
  settingsStore: InMemoryAiSettingsStore(),
  pdfPicker: const FakePdfPicker(),
  pdfTextService: const FakePdfTextService(),
  questionGenerator: const FakeQuestionGenerator(),
);

/// Hermetic app instance: LibraryController on the in-memory repository,
/// seeded exactly like the production SQLite database.
Future<MindScroll> seededApp({StreakController? streak}) async {
  final library = LibraryController(repository: InMemoryLibraryRepository());
  await library.load();
  return hermeticApp(library, streak: streak);
}
```

In `test/pdf_import_widget_test.dart`, add:

```dart
import 'test_doubles.dart' show emptyStreakController;
```

Add `streak: emptyStreakController(),` immediately after each of the five `library:` arguments inside `Dashboard(` constructors in that file (search for `home: Dashboard(` — there are five). For example:

```dart
          home: Dashboard(
            library: library,
            streak: emptyStreakController(),
            settingsStore: store,
            pdfPicker: picker,
            pdfTextService: textService,
            questionGenerator: generator,
          ),
```

- [ ] **Step 6: Run the focused and existing widget suites**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter test test/streak_widget_test.dart test/widget_test.dart test/pdf_import_widget_test.dart
```

Expected: PASS. The two new wiring tests pass, and the existing suites still pass with the hardcoded pill and injected empty controller.

- [ ] **Step 7: Format and commit**

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format lib/main.dart lib/views/dashboard.dart lib/views/folder_detail.dart test
git add lib/main.dart lib/views/dashboard.dart lib/views/folder_detail.dart test/test_doubles.dart test/widget_test.dart test/pdf_import_widget_test.dart test/streak_widget_test.dart
git commit -m "$(cat <<'EOF'
Streak: record completed sessions from the app

Load the streak before the first frame, pass the controller through the
dashboard and folder detail, and record a completion alongside markReviewed
from both quiz entry points. Shared Preferences failures fall back to an
in-memory store so startup is never blocked.

Co-Authored-By: Claude Code <noreply@anthropic.com>
EOF
)"
```

---

### Task 5: Dynamic dashboard pill and details sheet

**Files:**
- Create: `lib/views/streak_details_sheet.dart`
- Modify: `lib/views/dashboard.dart`
- Modify: `test/widget_test.dart`
- Modify: `test/streak_widget_test.dart`

**Interfaces:**
- Consumes: `StreakController` (Task 3), the wired dashboard (Task 4).
- Produces: `class StreakDetailsSheet extends StatelessWidget` with `const StreakDetailsSheet({super.key, required this.streak})` and `static Future<void> show(BuildContext context, StreakController streak)`; the dashboard pill exposes `const Key('streak-pill')`.

- [ ] **Step 1: Add the failing UI tests**

In `test/streak_widget_test.dart`, add this import:

```dart
import 'package:mindscroll/views/streak_details_sheet.dart';
```

Append these tests inside `main()` after the folder-detail test:

```dart
  testWidgets('an empty streak shows the start prompt', (tester) async {
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak.empty,
      () => DateTime(2026, 11, 25, 9),
    );
    await pumpStreakApp(tester, streak);

    expect(find.text('🔥 Start your streak'), findsOneWidget);
  });

  testWidgets('an active streak shows its count', (tester) async {
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak(
        current: 2,
        longest: 4,
        lastCompletedDate: DateTime(2026, 11, 24),
      ),
      () => DateTime(2026, 11, 25, 9),
    );
    await pumpStreakApp(tester, streak);

    expect(find.text('🔥 2 Day Streak'), findsOneWidget);
  });

  testWidgets('the pill opens a details sheet with streak facts', (
    tester,
  ) async {
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak(
        current: 2,
        longest: 4,
        lastCompletedDate: DateTime(2026, 11, 24),
      ),
      () => DateTime(2026, 11, 25, 9),
    );
    await pumpStreakApp(tester, streak);

    await tester.tap(find.byKey(const Key('streak-pill')));
    await tester.pumpAndSettle();

    final sheet = find.byType(StreakDetailsSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('Your streak')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('2')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('day streak')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('Not studied yet today'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('Finish a quiz set to count today.'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('4 days')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: sheet,
        matching: find.textContaining('A day counts when you finish'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the sheet marks today as studied', (tester) async {
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak(
        current: 1,
        longest: 1,
        lastCompletedDate: DateTime(2026, 11, 25),
      ),
      () => DateTime(2026, 11, 25, 9),
    );
    await pumpStreakApp(tester, streak);

    await tester.tap(find.byKey(const Key('streak-pill')));
    await tester.pumpAndSettle();

    expect(find.text('Studied today'), findsOneWidget);
    expect(find.text('Not studied yet today'), findsNothing);
  });

  testWidgets('the pill exposes a 48dp tap target', (tester) async {
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak.empty,
      () => DateTime(2026, 11, 25, 9),
    );
    await pumpStreakApp(tester, streak);

    final size = tester.getSize(find.byKey(const Key('streak-pill')));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
  });

  testWidgets('finishing a session updates the pill', (tester) async {
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak.empty,
      () => DateTime(2026, 11, 25, 9),
    );
    await pumpStreakApp(tester, streak);
    expect(find.text('🔥 Start your streak'), findsOneWidget);

    await completeFirstVisibleSet(tester);
    await tester.tap(find.text('Back to dashboard'));
    await tester.pumpAndSettle();

    expect(find.text('🔥 1 Day Streak'), findsOneWidget);
  });
```

- [ ] **Step 2: Run the tests and confirm the failure**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter test test/streak_widget_test.dart
```

Expected: FAIL — `Target of URI doesn't exist: 'package:mindscroll/views/streak_details_sheet.dart'`.

- [ ] **Step 3: Implement the details sheet**

Create `lib/views/streak_details_sheet.dart`:

```dart
import 'package:flutter/material.dart';

import '../controllers/streak_controller.dart';
import '../theme/mindscroll_theme.dart';

/// Bottom sheet opened from the dashboard streak pill.
class StreakDetailsSheet extends StatelessWidget {
  const StreakDetailsSheet({super.key, required this.streak});

  final StreakController streak;

  static Future<void> show(BuildContext context, StreakController streak) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => StreakDetailsSheet(streak: streak),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final streakColors = mindScrollColors(context);
    return SafeArea(
      child: ListenableBuilder(
        listenable: streak,
        builder: (context, _) {
          final current = streak.currentStreak;
          final longest = streak.longestStreak;
          final studiedToday = streak.studiedToday;
          final longestLabel = longest == 1 ? '1 day' : '$longest days';
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Your streak',
                  style: inter(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 20),
                if (current > 0) ...[
                  Text(
                    '$current',
                    style: inter(
                      fontSize: 44,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      color: streakColors.onStreakContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'day streak',
                    style: inter(
                      fontSize: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ] else
                  Text(
                    'No active streak yet',
                    style: inter(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Icon(
                      studiedToday
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: studiedToday
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      studiedToday
                          ? 'Studied today'
                          : 'Not studied yet today',
                      style: inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                if (!studiedToday) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Finish a quiz set to count today.',
                    style: inter(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Longest streak',
                      style: inter(
                        fontSize: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      longestLabel,
                      style: inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'A day counts when you finish a quiz session. Consecutive '
                  'days grow your streak; a missed day resets it.',
                  style: inter(
                    fontSize: 12,
                    height: 1.4,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Got it'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
```

- [ ] **Step 4: Replace the hardcoded pill**

In `lib/views/dashboard.dart`, add this import:

```dart
import 'streak_details_sheet.dart';
```

Replace the entire `Material(...)` streak pill in `_buildHeader` with:

```dart
            ListenableBuilder(
              listenable: widget.streak,
              builder: (context, _) {
                final count = widget.streak.currentStreak;
                final label = count > 0
                    ? '🔥 $count Day Streak'
                    : '🔥 Start your streak';
                return Material(
                  // Streak stays warm and distinct from the violet theme —
                  // colors live in the MindScrollColors ThemeExtension.
                  color: mindScrollColors(context).streakContainer,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    key: const Key('streak-pill'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () =>
                        StreakDetailsSheet.show(context, widget.streak),
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      child: Text(
                        label,
                        style: inter(
                          color: mindScrollColors(context).onStreakContainer,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
```

In `test/widget_test.dart`, update the existing dashboard expectation:

```dart
    expect(find.text('🔥 Start your streak'), findsOneWidget);
```

(Replacing `expect(find.text('🔥 5 Day Streak'), findsOneWidget);`.)

- [ ] **Step 5: Run the focused and existing widget suites**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter test test/streak_widget_test.dart test/widget_test.dart
```

Expected: PASS — all new pill/sheet tests and the updated dashboard test pass.

- [ ] **Step 6: Format and commit**

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format lib/views/streak_details_sheet.dart lib/views/dashboard.dart test/streak_widget_test.dart test/widget_test.dart
git add lib/views/streak_details_sheet.dart lib/views/dashboard.dart test/streak_widget_test.dart test/widget_test.dart
git commit -m "$(cat <<'EOF'
Streak: show the live dashboard streak and details sheet

Replace the hardcoded pill with a controller-backed count or start prompt and
a 48dp tap target. Tapping opens a details sheet with the current and longest
streaks, today's status and the rule explainer.

Co-Authored-By: Claude Code <noreply@anthropic.com>
EOF
)"
```

---

### Task 6: Verification, documentation and delivery

**Files:**
- Modify: `docs/progress-log.md`
- Modify: `docs/AI-HANDOFF.md`
- Modify: `README.md`

**Interfaces:**
- Consumes: everything from Tasks 1–5.
- Produces: committed, verified Sprint 4 deliverable and refreshed status docs.

- [ ] **Step 1: Run the full format and static-analysis gate**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format lib test
/c/Projects/flutter_sdk/flutter/bin/dart format --output=none --set-exit-if-changed lib test
/c/Projects/flutter_sdk/flutter/bin/flutter analyze
```

Expected: the check command exits 0 with 0 changed files; analysis prints `No issues found!`.

- [ ] **Step 2: Run the complete test suite**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter test
```

Expected: `All tests passed!`. Record the exact total (155 existing + the new streak tests).

- [ ] **Step 3: Build the standard Android profile APK**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter build apk --profile --target-platform android-arm64
```

Expected: succeeds without any `-P` override. Record the APK size and byte count.

- [ ] **Step 4: Install and inspect on the device when available**

Run:

```bash
adb devices -l
adb install -r build/app/outputs/flutter-apk/app-profile.apk
```

If a device is listed and unlocked:

1. Launch the app and confirm the real pill shows either `🔥 Start your streak` or the stored count.
2. Tap the pill and confirm the details sheet (current, today status, longest, explainer, `Got it`).
3. Finish a short set through the summary and confirm the pill increments once.
4. Finish a second set the same day and confirm it does not increment again.
5. Force-stop and relaunch; confirm the count persists.
6. Re-open the sheet and confirm `Studied today`.

If the device is unavailable or secure-locked, record that install/inspection
was not possible and do not claim it. No live AI request is needed or allowed.

- [ ] **Step 5: Update the project documentation**

Prepend a **Sprint 4 — Daily streak tracker (25 Nov)** section to
`docs/progress-log.md` documenting:

- The completion trigger (reaching the session summary, both entry points).
- The calendar-day rules, same-day idempotence, gap reset, longest preservation, broken display of 0, clock-rollback handling and injectable clock.
- Shared Preferences keys and tolerant loading; the in-memory startup fallback.
- The pill states/copy, 48dp target and details sheet.
- Red/green evidence per task and the final exact format/analyze/test counts.
- APK size/install result and any unverified device behavior.
- Data safety: SQLite remains schema v4, no migration, no saved rows rewritten.
- The exact resolved `shared_preferences` version and any generated registrant files committed.

Add a **Sprint 4 (18 Nov – 27 Nov)** subsection under *AI Tool Usage Log* with
a **Claude Code (AI coding assistant)** bullet describing the brainstorming,
spec, test-first implementation and verification, explicitly stating that no
live AI request was made.

In `README.md`:

- Change the feature-table row `Daily streak tracking logic` to `✅ Implemented (Sprint 4)`.
- Update the roadmap row for 18 Nov – 27 Nov / task 4.2 to `✅ Done` with the final test count.
- Replace the *Local data* sentence that says Shared Preferences "remains planned for streaks *(Sprint 4)*" with the implemented reality (streak counters in Shared Preferences; SQLite still schema v4).
- Add the streak files to the project-structure tree (`lib/models/streak.dart`, `lib/data/streak_store.dart`, `lib/controllers/streak_controller.dart`, `lib/views/streak_details_sheet.dart`).
- Mention the real streak pill and details sheet in the Dashboard screen description.
- Update the testing summary to the new gate counts and add streak coverage.
- Update the Android build paragraph to the new APK size.

In `docs/AI-HANDOFF.md`, refresh the Snapshot in place (timestamp, HEAD, working tree, dependency, verification counts, build/install evidence, data safety, sprint status: Sprint 4 complete) and prepend a handoff-log entry with the same facts and unverified areas. Update *Current focus / open items* and *Next steps* (remaining work is only optional device/live checks and any future sprint). State that nothing was pushed.

- [ ] **Step 6: Review the final status and commit the docs**

Run:

```bash
git status --short
git diff --check
git diff --stat
```

Remove only temporary artifacts created by this task (screenshots, logs, probe
files). Then commit:

```bash
git add README.md docs/progress-log.md docs/AI-HANDOFF.md
git commit -m "$(cat <<'EOF'
Docs: complete Sprint 4 daily streak tracker

Record the implemented calendar-day streak rules, Shared Preferences storage,
dashboard pill and details sheet, with the final verification, build and device
evidence.

Co-Authored-By: Claude Code <noreply@anthropic.com>
EOF
)"
```

Do not push. Report the final commits and evidence to the user.

---

## Self-Review Checklist (completed while writing this plan)

- **Spec coverage:** completion trigger (Tasks 4), model rules (Task 1), Shared Preferences + tolerant loading + in-memory fallback (Tasks 2 and 4), controller API/error policy (Task 3), pill, 48dp target, sheet copy, today status, longest, explainer (Task 5), wiring both entry points (Task 4), existing-test updates (Tasks 4 and 5), docs/build/device verification (Task 6). No spec requirement is unassigned.
- **Placeholder scan:** no TBD/TODO steps. Every code change shows the code; the only deferred values are observed test counts/APK sizes, which Task 6 requires recording from actual runs.
- **Type consistency:** `Streak`, `StreakStore`, `SharedPreferencesStreakStore(SharedPreferences)`, `InMemoryStreakStore([Streak])`, `StreakController({required StreakStore store, DateTime Function()? now})`, `currentStreak`, `longestStreak`, `studiedToday`, `hasActiveStreak`, `recordSessionCompleted()`, `StreakDetailsSheet.show(BuildContext, StreakController)` and `Key('streak-pill')` are named identically in every task and test.
- **Dependency scope:** only `shared_preferences` is added.

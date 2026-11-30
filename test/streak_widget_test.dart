import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/controllers/streak_controller.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/data/streak_store.dart';
import 'package:mindscroll/main.dart';
import 'package:mindscroll/models/streak.dart';
import 'package:mindscroll/services/feedback_sounds.dart';
import 'package:mindscroll/views/streak_details_sheet.dart';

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

Future<LibraryController> pumpStreakApp(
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
      internetConnection: FakeInternetConnectionChecker(),
      feedbackSounds: const SilentFeedbackSounds(),
      streak: streak,
    ),
  );
  await tester.pumpAndSettle();
  return library;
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
    final library = await pumpStreakApp(tester, streak);

    await completeFirstVisibleSet(tester);

    expect(streak.studiedToday, isTrue);
    expect(streak.currentStreak, 1);
    expect(streak.longestStreak, 1);
    expect(
      library.setById('l3-dart-basics')!.lastReviewed,
      'Last reviewed just now',
    );
  });

  testWidgets('finishing a folder-detail session records the streak', (
    tester,
  ) async {
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak.empty,
      () => DateTime(2026, 11, 25, 9),
    );
    final library = await pumpStreakApp(tester, streak);

    await tester.tap(find.text('📁 COMP4521 Mobile Dev'));
    await tester.pumpAndSettle();
    await completeFirstVisibleSet(tester);

    expect(streak.studiedToday, isTrue);
    expect(streak.currentStreak, 1);
    expect(
      library.setById('l3-dart-basics')!.lastReviewed,
      'Last reviewed just now',
    );
  });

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
      Streak(current: 2, longest: 4, lastCompletedDate: DateTime(2026, 11, 24)),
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
      Streak(current: 2, longest: 4, lastCompletedDate: DateTime(2026, 11, 24)),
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
      find.descendant(of: sheet, matching: find.text('Not studied yet today')),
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
        matching: find.text(
          'A day counts when you finish a quiz session. Consecutive '
          'days grow your streak; a missed day resets it.',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the sheet marks today as studied', (tester) async {
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak(current: 1, longest: 1, lastCompletedDate: DateTime(2026, 11, 25)),
      () => DateTime(2026, 11, 25, 9),
    );
    await pumpStreakApp(tester, streak);

    await tester.tap(find.byKey(const Key('streak-pill')));
    await tester.pumpAndSettle();

    expect(find.text('Studied today'), findsOneWidget);
    expect(find.text('Not studied yet today'), findsNothing);
    expect(find.text('1 day'), findsOneWidget);
  });

  testWidgets('an empty streak opens the zero-state sheet and dismisses', (
    tester,
  ) async {
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak.empty,
      () => DateTime(2026, 11, 25, 9),
    );
    await pumpStreakApp(tester, streak);

    await tester.tap(find.byKey(const Key('streak-pill')));
    await tester.pumpAndSettle();

    final sheet = find.byType(StreakDetailsSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('No active streak yet')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Got it')),
      findsOneWidget,
    );

    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();

    expect(find.byType(StreakDetailsSheet), findsNothing);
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

  testWidgets('the pill shrink-wraps and keeps the title on one line', (
    tester,
  ) async {
    await loadInterFonts();
    usePhoneViewport(tester);
    final streak = await loadStreak(
      Streak.empty,
      () => DateTime(2026, 11, 25, 9),
    );
    await pumpStreakApp(tester, streak);

    final pill = tester.getSize(find.byKey(const Key('streak-pill')));
    final title = tester.getSize(find.text('MindScroll'));

    expect(
      pill.width,
      lessThan(160),
      reason: 'the pill must not expand to half the header width',
    );
    expect(
      pill.height,
      48,
      reason: 'only the hit target is 48dp; it must not stretch to the row',
    );
    expect(
      title.height,
      lessThan(40),
      reason: 'the title must stay on a single line',
    );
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
    // The summary scrolls; make sure the button is on-screen before tapping.
    await tester.ensureVisible(find.text('Back to dashboard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to dashboard'));
    await tester.pumpAndSettle();

    expect(find.text('🔥 1 Day Streak'), findsOneWidget);
  });
}

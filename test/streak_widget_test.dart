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

Future<void> pumpStreakApp(WidgetTester tester, StreakController streak) async {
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

    await tester.tap(find.text('📁 COMP4521 Mobile Dev'));
    await tester.pumpAndSettle();
    await completeFirstVisibleSet(tester);

    expect(streak.studiedToday, isTrue);
    expect(streak.currentStreak, 1);
  });
}

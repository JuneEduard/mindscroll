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

    test(
      'save failure keeps the in-memory streak and does not throw',
      () async {
        final now = DateTime(2026, 11, 25, 9);
        final controller = StreakController(
          store: FailingStreakStore(),
          now: () => now,
        );

        await controller.recordSessionCompleted();

        expect(controller.currentStreak, 1);
        expect(controller.studiedToday, isTrue);
      },
    );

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

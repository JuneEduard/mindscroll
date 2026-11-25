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

      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString('streak_last_completed'), '2026-11-25');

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

    test('pads single-digit months and days to YYYY-MM-DD', () async {
      final store = await storeWith({});
      await store.save(
        Streak(current: 1, longest: 1, lastCompletedDate: DateTime(2026, 1, 5)),
      );

      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString('streak_last_completed'), '2026-01-05');
    });

    test('saving a null last date removes the stored date', () async {
      final store = await storeWith({'streak_last_completed': '2026-11-25'});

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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/models/ai_settings.dart';
import 'package:mindscroll/theme/mindscroll_theme.dart';
import 'package:mindscroll/views/ai_settings_screen.dart';

Future<void> pumpAiSettings(WidgetTester tester, AiSettingsStore store) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: mindScrollDarkTheme,
      home: AiSettingsScreen(store: store),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('AI settings', () {
    testWidgets('loads the default endpoint and model', (tester) async {
      final store = InMemoryAiSettingsStore();

      await pumpAiSettings(tester, store);

      expect(find.text(AiSettings.defaultEndpoint), findsOneWidget);
      expect(find.text(AiSettings.defaultModel), findsOneWidget);
    });

    testWidgets('invalid input shows validation and is not saved', (
      tester,
    ) async {
      final store = InMemoryAiSettingsStore();
      await pumpAiSettings(tester, store);

      await tester.tap(find.text('Save settings'));
      await tester.pump();

      expect(find.text('Enter an API key'), findsOneWidget);
      expect((await store.load()).apiKey, isEmpty);
    });

    testWidgets('valid save persists trimmed values', (tester) async {
      final store = InMemoryAiSettingsStore();
      await pumpAiSettings(tester, store);
      final fields = find.byType(TextField);

      await tester.enterText(fields.at(0), '  secret-key  ');
      await tester.enterText(
        fields.at(1),
        '  https://example.com/chat/completions  ',
      );
      await tester.enterText(fields.at(2), '  custom-model  ');
      await tester.tap(find.text('Save settings'));
      await tester.pumpAndSettle();

      final saved = await store.load();
      expect(saved.apiKey, 'secret-key');
      expect(saved.endpoint, 'https://example.com/chat/completions');
      expect(saved.model, 'custom-model');
      expect(find.text('Settings saved'), findsOneWidget);
    });

    testWidgets('show and hide toggle API key obscuring', (tester) async {
      final store = InMemoryAiSettingsStore();
      await pumpAiSettings(tester, store);
      final apiKeyField = find.byType(TextField).first;

      expect(tester.widget<TextField>(apiKeyField).obscureText, isTrue);
      await tester.tap(find.byTooltip('Show API key'));
      await tester.pump();
      expect(tester.widget<TextField>(apiKeyField).obscureText, isFalse);
      await tester.tap(find.byTooltip('Hide API key'));
      await tester.pump();
      expect(tester.widget<TextField>(apiKeyField).obscureText, isTrue);
    });

    testWidgets('Clear API key removes only the key', (tester) async {
      final store = InMemoryAiSettingsStore();
      await store.save(
        const AiSettings(
          apiKey: 'secret-key',
          endpoint: 'https://example.com/chat/completions',
          model: 'custom-model',
        ),
      );
      await pumpAiSettings(tester, store);

      await tester.tap(find.text('Clear API key'));
      await tester.pumpAndSettle();

      final saved = await store.load();
      expect(saved.apiKey, isEmpty);
      expect(saved.endpoint, 'https://example.com/chat/completions');
      expect(saved.model, 'custom-model');
      expect(find.text('https://example.com/chat/completions'), findsOneWidget);
      expect(find.text('custom-model'), findsOneWidget);
      expect(find.text('API key cleared'), findsOneWidget);
    });
  });
}

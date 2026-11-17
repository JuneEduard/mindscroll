import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/models/ai_settings.dart';

void main() {
  test('defaults are empty key with DeepSeek endpoint and model', () {
    const settings = AiSettings();
    expect(settings.configured, isFalse);
    expect(settings.endpoint, 'https://api.deepseek.com/chat/completions');
    expect(settings.model, 'deepseek-chat');
  });

  test(
    'validation requires key, model and an absolute HTTPS URI with a host',
    () {
      expect(const AiSettings().validationError, contains('API key'));
      expect(
        const AiSettings(apiKey: 'k', endpoint: 'not a uri').validationError,
        contains('HTTPS'),
      );
      expect(
        const AiSettings(
          apiKey: 'k',
          endpoint: 'http://example.com/chat/completions',
        ).validationError,
        'Enter an absolute HTTPS endpoint',
      );
      expect(
        const AiSettings(
          apiKey: 'k',
          endpoint: 'https:///path',
        ).validationError,
        'Enter an absolute HTTPS endpoint',
      );
      expect(
        const AiSettings(apiKey: 'k', model: ' ').validationError,
        contains('model'),
      );
      expect(const AiSettings(apiKey: 'k').validationError, isNull);
    },
  );

  test(
    'store round-trips settings and clearing preserves endpoint/model',
    () async {
      final store = InMemoryAiSettingsStore();
      await store.save(
        const AiSettings(
          apiKey: 'secret',
          endpoint: 'https://example.com/v1',
          model: 'm',
        ),
      );
      expect((await store.load()).apiKey, 'secret');
      await store.clearApiKey();
      final cleared = await store.load();
      expect(cleared.apiKey, isEmpty);
      expect(cleared.endpoint, 'https://example.com/v1');
      expect(cleared.model, 'm');
    },
  );
}

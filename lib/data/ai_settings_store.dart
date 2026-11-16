import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/ai_settings.dart';

abstract class AiSettingsStore {
  Future<AiSettings> load();
  Future<void> save(AiSettings settings);
  Future<void> clearApiKey();
}

class SecureAiSettingsStore implements AiSettingsStore {
  SecureAiSettingsStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'ai_api_key';
  static const _endpoint = 'ai_endpoint';
  static const _model = 'ai_model';
  final FlutterSecureStorage _storage;

  @override
  Future<AiSettings> load() async {
    final values = await Future.wait([
      _storage.read(key: _key),
      _storage.read(key: _endpoint),
      _storage.read(key: _model),
    ]);
    return AiSettings(
      apiKey: values[0] ?? '',
      endpoint: values[1] ?? AiSettings.defaultEndpoint,
      model: values[2] ?? AiSettings.defaultModel,
    );
  }

  @override
  Future<void> save(AiSettings settings) async {
    await Future.wait([
      _storage.write(key: _key, value: settings.apiKey.trim()),
      _storage.write(key: _endpoint, value: settings.endpoint.trim()),
      _storage.write(key: _model, value: settings.model.trim()),
    ]);
  }

  @override
  Future<void> clearApiKey() => _storage.delete(key: _key);
}

class InMemoryAiSettingsStore implements AiSettingsStore {
  AiSettings _settings = const AiSettings();

  @override
  Future<AiSettings> load() async => _settings;

  @override
  Future<void> save(AiSettings settings) async {
    _settings = AiSettings(
      apiKey: settings.apiKey.trim(),
      endpoint: settings.endpoint.trim(),
      model: settings.model.trim(),
    );
  }

  @override
  Future<void> clearApiKey() async {
    _settings = _settings.copyWith(apiKey: '');
  }
}

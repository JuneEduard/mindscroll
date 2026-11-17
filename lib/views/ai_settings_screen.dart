import 'package:flutter/material.dart';

import '../data/ai_settings_store.dart';
import '../models/ai_settings.dart';

class AiSettingsScreen extends StatefulWidget {
  const AiSettingsScreen({super.key, required this.store});

  final AiSettingsStore store;

  @override
  State<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends State<AiSettingsScreen> {
  final _apiKeyController = TextEditingController();
  final _endpointController = TextEditingController();
  final _modelController = TextEditingController();
  bool _obscureApiKey = true;
  bool _loading = true;
  bool _busy = false;
  int _inputRevision = 0;

  @override
  void initState() {
    super.initState();
    for (final controller in [
      _apiKeyController,
      _endpointController,
      _modelController,
    ]) {
      controller.addListener(_recordInputChange);
    }
    _loadSettings();
  }

  void _recordInputChange() {
    _inputRevision++;
  }

  Future<void> _loadSettings() async {
    final loadRevision = _inputRevision;
    try {
      final settings = await widget.store.load();
      if (!mounted || loadRevision != _inputRevision) return;
      _apiKeyController.text = settings.apiKey;
      _endpointController.text = settings.endpoint;
      _modelController.text = settings.model;
    } catch (_) {
      if (!mounted) return;
      _showMessage(
        'Could not load settings. Reopen AI Settings and try again.',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _apiKeyController,
      _endpointController,
      _modelController,
    ]) {
      controller
        ..removeListener(_recordInputChange)
        ..dispose();
    }
    super.dispose();
  }

  Future<void> _saveSettings() async {
    if (_loading || _busy) return;
    final settings = AiSettings(
      apiKey: _apiKeyController.text,
      endpoint: _endpointController.text,
      model: _modelController.text,
    );
    final validationError = settings.validationError;
    if (validationError != null) {
      _showMessage(validationError);
      return;
    }

    setState(() => _busy = true);
    try {
      await widget.store.save(settings);
      if (!mounted) return;
      _showMessage('Settings saved');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not save settings. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearApiKey() async {
    if (_loading || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.store.clearApiKey();
      if (!mounted) return;
      _apiKeyController.clear();
      _showMessage('API key cleared');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not clear API key. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final controlsEnabled = !_loading && !_busy;
    return Scaffold(
      appBar: AppBar(title: const Text('AI Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Your API key and settings are stored locally on this device.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _apiKeyController,
            enabled: controlsEnabled,
            obscureText: _obscureApiKey,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'API key',
              suffixIcon: IconButton(
                tooltip: _obscureApiKey ? 'Show API key' : 'Hide API key',
                onPressed: controlsEnabled
                    ? () {
                        setState(() => _obscureApiKey = !_obscureApiKey);
                      }
                    : null,
                icon: Icon(
                  _obscureApiKey ? Icons.visibility : Icons.visibility_off,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _endpointController,
            enabled: controlsEnabled,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Endpoint'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _modelController,
            enabled: controlsEnabled,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Model'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: controlsEnabled ? _saveSettings : null,
            child: const Text('Save settings'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: controlsEnabled ? _clearApiKey : null,
            child: const Text('Clear API key'),
          ),
        ],
      ),
    );
  }
}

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

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final settings = await widget.store.load();
    if (!mounted) return;
    _apiKeyController.text = settings.apiKey;
    _endpointController.text = settings.endpoint;
    _modelController.text = settings.model;
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _endpointController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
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

    await widget.store.save(settings);
    if (!mounted) return;
    _showMessage('Settings saved');
  }

  Future<void> _clearApiKey() async {
    await widget.store.clearApiKey();
    if (!mounted) return;
    _apiKeyController.clear();
    _showMessage('API key cleared');
  }

  void _showMessage(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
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
            obscureText: _obscureApiKey,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'API key',
              suffixIcon: IconButton(
                tooltip: _obscureApiKey ? 'Show API key' : 'Hide API key',
                onPressed: () {
                  setState(() => _obscureApiKey = !_obscureApiKey);
                },
                icon: Icon(
                  _obscureApiKey ? Icons.visibility : Icons.visibility_off,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _endpointController,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Endpoint'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _modelController,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Model'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saveSettings,
            child: const Text('Save settings'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _clearApiKey,
            child: const Text('Clear API key'),
          ),
        ],
      ),
    );
  }
}

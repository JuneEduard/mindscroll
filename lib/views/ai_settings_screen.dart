import 'package:flutter/material.dart';

import '../data/ai_settings_store.dart';
import '../models/ai_settings.dart';
import '../theme/mindscroll_theme.dart';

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
    final colors = Theme.of(context).colorScheme;
    InputDecoration decoration({String? hintText, Widget? suffixIcon}) =>
        InputDecoration(
          hintText: hintText,
          filled: true,
          fillColor: colors.surfaceContainer,
          suffixIcon: suffixIcon,
          suffixIconConstraints: const BoxConstraints(
            minWidth: 64,
            minHeight: 48,
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('AI Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Connect your AI provider',
            style: inter(
              fontSize: 18,
              height: 1.45,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Use an OpenAI-compatible endpoint to turn study material into quiz drafts.',
            style: inter(
              color: colors.onSurfaceVariant,
              fontSize: 13,
              height: 1.46,
            ),
          ),
          const SizedBox(height: 18),
          const _FormLabel('API key'),
          TextField(
            controller: _apiKeyController,
            enabled: controlsEnabled,
            obscureText: _obscureApiKey,
            autocorrect: false,
            decoration: decoration(
              hintText: 'Enter your API key',
              suffixIcon: Tooltip(
                message: _obscureApiKey ? 'Show API key' : 'Hide API key',
                child: TextButton(
                  onPressed: controlsEnabled
                      ? () {
                          setState(() => _obscureApiKey = !_obscureApiKey);
                        }
                      : null,
                  child: Text(_obscureApiKey ? 'Show' : 'Hide'),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _FormLabel('Endpoint'),
          TextField(
            controller: _endpointController,
            enabled: controlsEnabled,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: decoration(),
          ),
          const SizedBox(height: 16),
          const _FormLabel('Model'),
          TextField(
            controller: _modelController,
            enabled: controlsEnabled,
            autocorrect: false,
            decoration: decoration(),
          ),
          const SizedBox(height: 16),
          Text(
            'Settings are stored locally on this device. Your API key is sent only to your endpoint.',
            style: inter(
              color: colors.onSurfaceVariant,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: controlsEnabled ? _saveSettings : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Save settings'),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: controlsEnabled ? _clearApiKey : null,
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.error,
              side: BorderSide(color: colors.outlineVariant),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Clear API key'),
          ),
          const SizedBox(height: 16),
          Text(
            'PDF text is extracted on-device. Only extracted text is sent when you generate questions.',
            style: inter(
              color: colors.onSurfaceVariant,
              fontSize: 12,
              height: 1.42,
            ),
          ),
        ],
      ),
    );
  }
}

class _FormLabel extends StatelessWidget {
  const _FormLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: inter(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

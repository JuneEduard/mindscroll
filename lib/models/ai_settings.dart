class AiSettings {
  static const defaultEndpoint = 'https://api.deepseek.com/chat/completions';
  static const defaultModel = 'deepseek-chat';

  final String apiKey;
  final String endpoint;
  final String model;

  const AiSettings({
    this.apiKey = '',
    this.endpoint = defaultEndpoint,
    this.model = defaultModel,
  });

  bool get configured => apiKey.trim().isNotEmpty;

  String? get validationError {
    if (apiKey.trim().isEmpty) return 'Enter an API key';
    if (model.trim().isEmpty) return 'Enter a model';
    final uri = Uri.tryParse(endpoint.trim());
    if (uri == null ||
        !uri.isAbsolute ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return 'Enter an absolute HTTP or HTTPS endpoint';
    }
    return null;
  }

  AiSettings copyWith({String? apiKey, String? endpoint, String? model}) {
    return AiSettings(
      apiKey: apiKey ?? this.apiKey,
      endpoint: endpoint ?? this.endpoint,
      model: model ?? this.model,
    );
  }
}

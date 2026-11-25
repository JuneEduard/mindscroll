import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:mindscroll/models/ai_settings.dart';
import 'package:mindscroll/models/question_draft.dart';
import 'package:mindscroll/models/questions.dart';

class AiHttpResponse {
  final int statusCode;
  final String body;

  const AiHttpResponse(this.statusCode, this.body);
}

class QuestionGenerationException implements Exception {
  final String message;

  const QuestionGenerationException(this.message);

  @override
  String toString() => message;
}

abstract class AiHttpTransport {
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
  });

  Future<void> cancelActiveRequests();
}

abstract class QuestionGenerator {
  Future<List<QuestionDraft>> generate({
    required AiSettings settings,
    required String text,
    required int count,
    List<Question> existingQuestions = const [],
  });
}

class _ActiveHttpRequest {
  _ActiveHttpRequest(this.client);

  final HttpClient client;
  final done = Completer<void>();
  HttpClientRequest? request;
  bool cancelled = false;

  void cancel() {
    cancelled = true;
    try {
      request?.abort();
    } finally {
      client.close(force: true);
    }
  }
}

class DartIoHttpTransport implements AiHttpTransport {
  DartIoHttpTransport({HttpClient Function()? clientFactory})
    : _clientFactory = clientFactory ?? HttpClient.new;

  final HttpClient Function() _clientFactory;
  final _activeRequests = <_ActiveHttpRequest>{};

  @override
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) async {
    final active = _ActiveHttpRequest(_clientFactory());
    _activeRequests.add(active);
    try {
      final request = await active.client.postUrl(uri);
      active.request = request;
      if (active.cancelled) request.abort();
      headers.forEach(request.headers.set);
      request.add(utf8.encode(jsonEncode(body)));
      final response = await request.close();
      return AiHttpResponse(
        response.statusCode,
        await response.transform(utf8.decoder).join(),
      );
    } finally {
      active.client.close(force: true);
      _activeRequests.remove(active);
      if (!active.done.isCompleted) active.done.complete();
    }
  }

  @override
  Future<void> cancelActiveRequests() async {
    final requests = List<_ActiveHttpRequest>.from(_activeRequests);
    for (final active in requests) {
      active.cancel();
    }
    await Future.wait([for (final active in requests) active.done.future]);
  }
}

class DeepSeekQuestionGenerator implements QuestionGenerator {
  DeepSeekQuestionGenerator({
    required this.transport,
    this.timeout = defaultTimeout,
  });

  static const defaultTimeout = Duration(seconds: 60);

  final AiHttpTransport transport;
  final Duration timeout;

  @override
  Future<List<QuestionDraft>> generate({
    required AiSettings settings,
    required String text,
    required int count,
    List<Question> existingQuestions = const [],
  }) async {
    try {
      if (!settings.configured) {
        throw const QuestionGenerationException(
          'Configure an API key before generating questions',
        );
      }
      final response = await transport
          .postJson(
            uri: Uri.parse(settings.endpoint.trim()),
            headers: {
              'Authorization': 'Bearer ${settings.apiKey.trim()}',
              'Content-Type': 'application/json',
            },
            body: {
              'model': settings.model.trim(),
              'messages': [
                {
                  'role': 'system',
                  'content': _buildSystemPrompt(count, existingQuestions),
                },
                {'role': 'user', 'content': text},
              ],
            },
          )
          .timeout(
            timeout,
            onTimeout: () async {
              await transport.cancelActiveRequests();
              throw TimeoutException('AI request timed out', timeout);
            },
          );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw QuestionGenerationException(
          'AI request failed (${response.statusCode}): ${response.body}',
        );
      }
      final envelope = jsonDecode(response.body);
      final content = envelope['choices'][0]['message']['content'] as String;
      return _removeDuplicatePrompts(
        parseGeneratedQuestions(content, count),
        existingQuestions,
      );
    } catch (error) {
      final secret = settings.apiKey.trim();
      final raw = error.toString();
      final safe = secret.isEmpty ? raw : raw.replaceAll(secret, '[redacted]');
      throw QuestionGenerationException(safe);
    }
  }
}

const _existingPromptLimit = 100;
const _existingPromptCharacters = 200;

String _buildSystemPrompt(int count, List<Question> existingQuestions) {
  final buffer = StringBuffer(
    'Return only a JSON array of exactly $count questions. Include both mcq '
    'and trueFalse. Use fields type, category, prompt, options, correctIndex, '
    'explanation; trueFalse may use answer.',
  );
  buffer.write(
    ' Every mathematical expression must be LaTeX: wrap inline math in '
    '\$...\$ and standalone equations in \$\$...\$\$. Use commands such as '
    r'\int, \frac, \sqrt, \sum, \infty, \omega, \pi, \tau, \alpha, and '
    r'limits such as \int_{a}^{b}. Do not write mathematical operations as '
    'words (for example, write \$\\int_{a}^{b} f(t)\\,dt\$, not "integral '
    'from a to b of f(t) dt"), and do not use raw ^{...} or _{...} outside '
    'math delimiters. Use LaTeX in the prompt, every option, and the '
    'explanation. Do not use LaTeX environments, packages, or macros beyond '
    'common commands.',
  );
  if (existingQuestions.isEmpty) return buffer.toString();

  final start = existingQuestions.length <= _existingPromptLimit
      ? 0
      : existingQuestions.length - _existingPromptLimit;
  buffer.write(
    '\n\nDo not repeat or closely paraphrase any of the existing '
    'questions. Generate only new questions.\nExisting questions:\n',
  );
  for (var index = start; index < existingQuestions.length; index++) {
    final question = existingQuestions[index];
    final prompt = question.prompt.length <= _existingPromptCharacters
        ? question.prompt
        : question.prompt.substring(0, _existingPromptCharacters);
    final type = question.type == QuestionType.trueFalse ? 'True/False' : 'MCQ';
    buffer.writeln('- [$type | ${question.category}] $prompt');
  }
  return buffer.toString();
}

List<QuestionDraft> _removeDuplicatePrompts(
  List<QuestionDraft> drafts,
  List<Question> existingQuestions,
) {
  final seen = {
    for (final question in existingQuestions) _normalizePrompt(question.prompt),
  };
  final unique = <QuestionDraft>[];
  for (final draft in drafts) {
    if (seen.add(_normalizePrompt(draft.prompt))) unique.add(draft);
  }
  return unique;
}

String _normalizePrompt(String prompt) =>
    prompt.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

List<QuestionDraft> parseGeneratedQuestions(
  String content,
  int count, {
  Random? random,
}) {
  final fence = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$')
      .firstMatch(content.trim());
  final decoded = jsonDecode(fence?.group(1) ?? content);
  if (decoded is! List || decoded.length != count) {
    throw const QuestionGenerationException(
      'AI returned the wrong question count',
    );
  }
  final drafts = [for (final item in decoded) _parseQuestion(item)];
  final randomizer = random ?? Random();
  for (var i = 0; i < drafts.length; i++) {
    final draft = drafts[i];
    if (draft.type == QuestionType.mcq) {
      drafts[i] = _shuffleMcqOptions(draft, randomizer);
    }
  }
  if (!drafts.any((q) => q.type == QuestionType.mcq) ||
      !drafts.any((q) => q.type == QuestionType.trueFalse)) {
    throw const QuestionGenerationException(
      'AI must return both MCQ and True/False questions',
    );
  }
  return drafts;
}

QuestionDraft _shuffleMcqOptions(QuestionDraft draft, Random random) {
  final correctAnswer = draft.options[draft.correctIndex];
  final options = List<String>.of(draft.options)..shuffle(random);
  return QuestionDraft(
    category: draft.category,
    prompt: draft.prompt,
    type: draft.type,
    options: options,
    correctIndex: options.indexOf(correctAnswer),
    explanation: draft.explanation,
  );
}

QuestionDraft _parseQuestion(Object? item) {
  if (item is! Map) {
    throw const QuestionGenerationException('AI returned a non-map question');
  }

  final prompt = item['prompt'];
  if (prompt is! String || prompt.trim().isEmpty) {
    throw const QuestionGenerationException(
      'AI returned a question with an invalid prompt',
    );
  }
  final category = item['category'];
  if (category is! String) {
    throw const QuestionGenerationException(
      'AI returned a question with an invalid category',
    );
  }
  final explanation = item.containsKey('explanation')
      ? item['explanation']
      : '';
  if (explanation is! String) {
    throw const QuestionGenerationException(
      'AI returned a question with an invalid explanation',
    );
  }

  final normalizedCategory = category.trim().isEmpty ? 'General' : category;
  switch (item['type']) {
    case 'mcq':
      return _parseMcq(item, normalizedCategory, prompt, explanation);
    case 'trueFalse':
      return _parseTrueFalse(item, normalizedCategory, prompt, explanation);
    default:
      throw const QuestionGenerationException(
        'AI returned an unknown question type',
      );
  }
}

QuestionDraft _parseMcq(
  Map item,
  String category,
  String prompt,
  String explanation,
) {
  final rawOptions = item['options'];
  if (rawOptions is! List || rawOptions.length != 4) {
    throw const QuestionGenerationException(
      'MCQ questions must have exactly four options',
    );
  }
  final options = <String>[];
  for (final option in rawOptions) {
    if (option is! String || option.trim().isEmpty) {
      throw const QuestionGenerationException(
        'MCQ options must be non-empty strings',
      );
    }
    options.add(option);
  }
  if (options.toSet().length != options.length) {
    throw const QuestionGenerationException('MCQ options must be distinct');
  }

  final int correctIndex;
  if (item.containsKey('correctIndex')) {
    final index = item['correctIndex'];
    if (index is! int || index < 0 || index >= options.length) {
      throw const QuestionGenerationException(
        'MCQ correctIndex is out of range',
      );
    }
    correctIndex = index;
  } else if (item.containsKey('answer')) {
    final answer = item['answer'];
    if (answer is! String) {
      throw const QuestionGenerationException('MCQ answer must be a string');
    }
    final matches = [
      for (var i = 0; i < options.length; i++)
        if (options[i].toLowerCase() == answer.toLowerCase()) i,
    ];
    if (matches.length != 1) {
      throw const QuestionGenerationException(
        'MCQ answer must match exactly one option',
      );
    }
    correctIndex = matches.single;
  } else {
    throw const QuestionGenerationException('MCQ answer is missing');
  }

  return QuestionDraft(
    category: category,
    prompt: prompt,
    type: QuestionType.mcq,
    options: options,
    correctIndex: correctIndex,
    explanation: explanation,
  );
}

QuestionDraft _parseTrueFalse(
  Map item,
  String category,
  String prompt,
  String explanation,
) {
  final int correctIndex;
  if (item.containsKey('correctIndex')) {
    final index = item['correctIndex'];
    if (index is! int || index < 0 || index > 1) {
      throw const QuestionGenerationException(
        'True/False correctIndex must be 0 or 1',
      );
    }
    correctIndex = index;
  } else if (item.containsKey('answer')) {
    final answer = item['answer'];
    if (answer is bool) {
      correctIndex = answer ? 0 : 1;
    } else if (answer == 'true') {
      correctIndex = 0;
    } else if (answer == 'false') {
      correctIndex = 1;
    } else {
      throw const QuestionGenerationException(
        'True/False answer must be a boolean or true/false string',
      );
    }
  } else {
    throw const QuestionGenerationException('True/False answer is missing');
  }

  return QuestionDraft(
    category: category,
    prompt: prompt,
    type: QuestionType.trueFalse,
    options: const ['True', 'False'],
    correctIndex: correctIndex,
    explanation: explanation,
  );
}

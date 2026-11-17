import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/models/ai_settings.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:mindscroll/services/question_generator.dart';

class FakeTransport implements AiHttpTransport {
  FakeTransport(this.response);

  final AiHttpResponse response;
  late Uri uri;
  late Map<String, String> headers;
  late Map<String, Object?> body;

  @override
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) async {
    this.uri = uri;
    this.headers = headers;
    this.body = body;
    return response;
  }

  @override
  Future<void> cancelActiveRequests() async {}
}

class DelayedTransport implements AiHttpTransport {
  final _pending = <Completer<AiHttpResponse>>[];
  final _completions = <Future<void>>[];
  final cancellationRelease = Completer<void>();
  int calls = 0;
  int activeRequests = 0;
  int maxActiveRequests = 0;
  int cancellationCalls = 0;

  @override
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) {
    calls++;
    activeRequests++;
    maxActiveRequests = activeRequests > maxActiveRequests
        ? activeRequests
        : maxActiveRequests;
    final response = Completer<AiHttpResponse>();
    _pending.add(response);
    _completions.add(
      response.future.then<void>(
        (_) {
          activeRequests--;
          _pending.remove(response);
        },
        onError: (Object _) {
          activeRequests--;
          _pending.remove(response);
        },
      ),
    );
    return response.future;
  }

  @override
  Future<void> cancelActiveRequests() async {
    cancellationCalls++;
    await cancellationRelease.future;
    for (final request in List<Completer<AiHttpResponse>>.from(_pending)) {
      request.completeError(StateError('Request cancelled'));
    }
    await Future.wait(_completions);
  }

  void succeedNext(String body) {
    _pending.first.complete(AiHttpResponse(200, body));
  }
}

const mcq = <String, Object?>{
  'type': 'mcq',
  'category': 'Flutter',
  'prompt': 'Which widget lays out children vertically?',
  'options': ['Column', 'Row', 'Stack', 'Wrap'],
  'correctIndex': 0,
  'explanation': 'Column is vertical.',
};
const trueFalse = <String, Object?>{
  'type': 'trueFalse',
  'category': 'Flutter',
  'prompt': 'Flutter uses Dart.',
  'answer': true,
  'explanation': '',
};
String chatPayload(String content) => jsonEncode({
  'choices': [
    {
      'message': {'content': content},
    },
  ],
});
final validQuestionContent = jsonEncode([mcq, trueFalse]);
final validMixedPayload = chatPayload(validQuestionContent);
final wrongCountPayload = chatPayload(jsonEncode([mcq]));
final duplicateOptionsPayload = chatPayload(
  jsonEncode([
    {
      ...mcq,
      'options': ['Same', 'Same', 'C', 'D'],
    },
    trueFalse,
  ]),
);
final badAnswerPayload = chatPayload(
  jsonEncode([
    {...mcq, 'correctIndex': 4},
    trueFalse,
  ]),
);
final oneTypePayload = chatPayload(jsonEncode([mcq, mcq]));

void main() {
  test(
    'generates mixed validated drafts and sends configured request',
    () async {
      final transport = FakeTransport(AiHttpResponse(200, validMixedPayload));
      final generator = DeepSeekQuestionGenerator(transport: transport);
      final drafts = await generator.generate(
        settings: const AiSettings(apiKey: 'secret', model: 'deepseek-chat'),
        text: 'PDF text',
        count: 2,
      );

      expect(drafts.map((q) => q.type), containsAll(QuestionType.values));
      expect(transport.uri.toString(), AiSettings.defaultEndpoint);
      expect(transport.headers['Authorization'], 'Bearer secret');
      expect(transport.body['model'], 'deepseek-chat');
      expect(transport.body['messages'], hasLength(2));
    },
  );

  test('production request timeout is exactly 60 seconds', () {
    expect(
      DeepSeekQuestionGenerator.defaultTimeout,
      const Duration(seconds: 60),
    );
  });

  test('timeout cancels the active request before a retry can start', () async {
    final transport = DelayedTransport();
    final generator = DeepSeekQuestionGenerator(
      transport: transport,
      timeout: const Duration(milliseconds: 10),
    );

    var firstRequestFinished = false;
    final firstRequest = generator.generate(
      settings: const AiSettings(apiKey: 'secret'),
      text: 'PDF text',
      count: 2,
    );
    final firstCompletion = firstRequest.then<void>(
      (_) => firstRequestFinished = true,
      onError: (Object _) => firstRequestFinished = true,
    );
    final firstExpectation = expectLater(
      firstRequest,
      throwsA(
        isA<QuestionGenerationException>().having(
          (error) => error.message,
          'message',
          contains('timed out'),
        ),
      ),
    );

    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(transport.cancellationCalls, 1);
    expect(firstRequestFinished, isFalse);
    expect(transport.activeRequests, 1);

    transport.cancellationRelease.complete();
    await firstExpectation;
    await firstCompletion;
    expect(transport.activeRequests, 0);

    final retry = generator.generate(
      settings: const AiSettings(apiKey: 'secret'),
      text: 'PDF text',
      count: 2,
    );
    transport.succeedNext(validMixedPayload);
    expect(await retry, hasLength(2));
    expect(transport.calls, 2);
    expect(transport.maxActiveRequests, 1);
    expect(transport.activeRequests, 0);
  });

  test('accepts one surrounding JSON code fence', () async {
    final transport = FakeTransport(
      AiHttpResponse(200, chatPayload('```json\n$validQuestionContent\n```')),
    );
    final drafts = await DeepSeekQuestionGenerator(transport: transport)
        .generate(
          settings: const AiSettings(apiKey: 'secret'),
          text: 'PDF text',
          count: 2,
        );

    expect(drafts, hasLength(2));
  });

  test('rejects wrong counts, duplicate options, bad answers, and one-type responses', () async {
    for (final payload in [
      wrongCountPayload,
      duplicateOptionsPayload,
      badAnswerPayload,
      oneTypePayload,
    ]) {
      final transport = FakeTransport(AiHttpResponse(200, payload));
      expect(
        () => DeepSeekQuestionGenerator(transport: transport).generate(
          settings: const AiSettings(apiKey: 'secret'),
          text: 'PDF text',
          count: 2,
        ),
        throwsA(isA<QuestionGenerationException>()),
      );
    }
  });

  test('redacts API key from service errors', () async {
    final transport = FakeTransport(const AiHttpResponse(401, 'bad secret'));
    expect(
      () => DeepSeekQuestionGenerator(transport: transport).generate(
        settings: const AiSettings(apiKey: 'secret'),
        text: 'PDF text',
        count: 2,
      ),
      throwsA(predicate((Object e) => !e.toString().contains('secret'))),
    );
  });

  test('normalizes drafts and accepts supported answer formats', () {
    final normalizedMcq = Map<String, Object?>.from(mcq)
      ..remove('correctIndex')
      ..remove('explanation')
      ..['category'] = ' '
      ..['answer'] = 'column';
    final indexedTrueFalse = Map<String, Object?>.from(trueFalse)
      ..remove('answer')
      ..['correctIndex'] = 1;
    final stringTrueFalse = Map<String, Object?>.from(trueFalse)
      ..['answer'] = 'false';

    final drafts = parseGeneratedQuestions(
      jsonEncode([normalizedMcq, indexedTrueFalse, stringTrueFalse]),
      3,
    );

    expect(drafts[0].category, 'General');
    expect(drafts[0].correctIndex, 0);
    expect(drafts[0].explanation, '');
    expect(drafts[1].options, ['True', 'False']);
    expect(drafts[1].correctIndex, 1);
    expect(drafts[2].correctIndex, 1);

    final question = drafts[0].toQuestion('question-id');
    expect(question.id, 'question-id');
    expect(question.category, drafts[0].category);
    expect(question.prompt, drafts[0].prompt);
    expect(question.type, drafts[0].type);
    expect(question.options, drafts[0].options);
    expect(question.correctIndex, drafts[0].correctIndex);
    expect(question.explanation, drafts[0].explanation);
  });

  test('rejects malformed questions and invalid answer formats', () {
    final missingMcqAnswer = Map<String, Object?>.from(mcq)
      ..remove('correctIndex');
    final missingTrueFalseAnswer = Map<String, Object?>.from(trueFalse)
      ..remove('answer');
    final invalidQuestions = <Object?>[
      'not a map',
      {...mcq, 'type': 'unknown'},
      {...mcq, 'prompt': ' '},
      {...mcq, 'prompt': 1},
      {...mcq, 'category': 1},
      {
        ...mcq,
        'options': ['A', 'B', 'C'],
      },
      {
        ...mcq,
        'options': ['A', 'B', 'C', ' '],
      },
      {
        ...mcq,
        'options': ['A', 'B', 'C', 4],
      },
      {...mcq, 'correctIndex': -1},
      {...mcq, 'correctIndex': '0'},
      missingMcqAnswer,
      {...missingMcqAnswer, 'answer': 'not an option'},
      {...trueFalse, 'answer': 'yes'},
      {...trueFalse, 'correctIndex': 2},
      missingTrueFalseAnswer,
    ];

    for (final invalid in invalidQuestions) {
      expect(
        () => parseGeneratedQuestions(jsonEncode([invalid, trueFalse]), 2),
        throwsA(isA<QuestionGenerationException>()),
        reason: 'Should reject $invalid',
      );
    }
  });

  test(
    'wraps malformed responses and redacts every API key occurrence',
    () async {
      final malformedGenerator = DeepSeekQuestionGenerator(
        transport: FakeTransport(const AiHttpResponse(200, 'not json')),
      );
      expect(
        () => malformedGenerator.generate(
          settings: const AiSettings(apiKey: 'secret'),
          text: 'PDF text',
          count: 2,
        ),
        throwsA(isA<QuestionGenerationException>()),
      );

      final redactingGenerator = DeepSeekQuestionGenerator(
        transport: FakeTransport(
          const AiHttpResponse(500, 'secret and secret again'),
        ),
      );
      expect(
        () => redactingGenerator.generate(
          settings: const AiSettings(apiKey: 'secret'),
          text: 'PDF text',
          count: 2,
        ),
        throwsA(
          predicate(
            (Object e) =>
                e is QuestionGenerationException &&
                !e.toString().contains('secret') &&
                e.toString().split('[redacted]').length == 3,
          ),
        ),
      );
    },
  );
}

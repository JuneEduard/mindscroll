# Math Rendering and LaTeX Generation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Render LaTeX math in every read-only question view, make the AI emit LaTeX for new questions, and normalize the existing word/Unicode notation locally at display time without rewriting saved rows.

**Architecture:** A pure parser/normalizer converts legacy text into `$...$`/`$$...$$` segments; a `MathText` widget renders those segments with `flutter_math_fork` and returns a normal `Text` for plain content. Read views swap their `Text` question widgets for `MathText`; the generator's system prompt requires LaTeX for new content.

**Tech Stack:** Flutter 3.47.8, Dart 3.13.7, Material 3, `flutter_math_fork 0.7.4` (pure Dart), `flutter_test`.

## Global Constraints

- Add exactly one dependency: `flutter_math_fork: ^0.7.4` (plus its transitive `tuple`). No WebView, native setup, or other packages.
- Render math in every read-only question view: quiz reel prompt/options/explanation, session-summary missed prompt, draft-review prompt and correct answer, saved-set editor prompt. The question editor's input fields stay raw LaTeX; no preview.
- `MathText` must return a normal `Text` for plain-only input so existing plain-text UI and `find.text` tests remain unchanged.
- Existing questions are normalized **at display time only**; never rewrite saved rows, never migrate the schema, never regenerate with AI.
- Normalizer rules and exact strings:
  - Already-delimited text (contains `$`) is untouched.
  - `∫ over one period` → `\int_{\text{one period}}`.
  - Whole-formula wrapping only when the string has no sentence-ending `.`/`?`, contains `=` or one of `∫∑Σ√∞±≈πωταδμ^{_}`, and every 2+ ASCII-letter word outside LaTeX commands/`\text{...}` is one of `sin cos tan sec csc cot Sa sgn exp log ln Re Im max min where for all and or dt`.
  - Word integrals: `integral from A to B of BODY` → `$\int_{A}^{B} BODY$`; `integral of BODY from A to B` → `$\int_{A}^{B} BODY$`; `integral of BODY` → `$\int BODY$`. `A`/`B` match `[A-Za-z0-9_]+`; `BODY` stops at `]`, `,`, `.`, `?`, `;`, ` for `, ` when `, ` is `, ` equals `, or end; parentheses in the body are preserved.
  - Math-span conversion: `∫→\int`, `∑/Σ→\sum`, `√→\sqrt`, `∞→\infty`, `±→\pm`, `≈→\approx`, `ω/π/τ/α/δ/μ` to LaTeX commands, `−→-`, `·→\cdot`; functions `sin/cos/...→\sin/...`, `Sa/sgn→\mathrm{...}`; `^{...}`/`_{...}` preserved, `_x`/`^x` braced; letter-digit patterns inside math become subscripts; a differential keeps a thin `\,` space.
  - Unmatched/prose text passes through unchanged; the normalizer never throws and is idempotent.
- AI system prompt must require LaTeX for prompt, every option, and explanation; inline `$...$`, display `$$...$$`; no "integral from ..." words or raw `^{}`/`_{}` outside math; no environments/packages.
- No schema, repository, endpoint, AI-settings, navigation or other dependency changes.
- Follow TDD: observe the focused test fail for the intended reason before implementing.
- No live AI request solely for verification. The device may be secure-locked; record on-device visual checks as unverified if so.
- Work in the current workspace; do not commit or push. Leave the generated plugin-registrant files untouched.
- Run commands from `C:/Projects/IntelliJ/MindScroll` using `/c/Projects/flutter_sdk/flutter/bin`.

---

## File Map

- `lib/services/math_text_parser.dart`: pure delimiter parser and legacy normalizer.
- `lib/views/math_text.dart`: `MathText` widget and math fallback.
- `pubspec.yaml`, `pubspec.lock`: add `flutter_math_fork: ^0.7.4`.
- `lib/views/reel_quiz_feed.dart`: prompt, option labels, explanation.
- `lib/views/session_summary.dart`: missed-question prompt.
- `lib/views/set_editor.dart`: question prompt and draft correct answer.
- `lib/services/question_generator.dart`: LaTeX system-prompt clause.
- `test/math_text_parser_test.dart`: normalizer/parser unit tests.
- `test/math_text_widget_test.dart`: renderer/fallback widget tests.
- `test/math_rendering_test.dart`: read-view integration tests.
- `test/question_generator_test.dart`: system-prompt assertion.
- `docs/progress-log.md`, `docs/AI-HANDOFF.md`: implementation and verification record.

### Task 1: Pure Parser and Legacy Math Normalizer

**Files:**
- Create: `lib/services/math_text_parser.dart`
- Test: `test/math_text_parser_test.dart`

**Interfaces:**
- Produces: `enum MathSegmentKind { text, inlineMath, displayMath }`.
- Produces: `class MathSegment { const MathSegment(this.text, this.kind); final String text; final MathSegmentKind kind; }`.
- Produces: `String normalizeLegacyMath(String raw)`.
- Produces: `List<MathSegment> parseMathText(String text)`.

- [ ] **Step 1: Write the failing parser/normalizer tests**

Create `test/math_text_parser_test.dart` with:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/services/math_text_parser.dart';

void main() {
  group('normalizeLegacyMath', () {
    test('converts word-form integrals with limits and differentials', () {
      expect(
        normalizeLegacyMath(
          'c12 = [integral from t1 to t2 of f1(t)f2(t) dt] / '
          '[integral from t1 to t2 of f2^2(t) dt]',
        ),
        r'c12 = [$\int_{t_{1}}^{t_{2}} f_{1}(t)f_{2}(t) \,dt$] / '
        r'[$\int_{t_{1}}^{t_{2}} f_{2}^{2}(t) \,dt$]',
      );
    });

    test('converts integral phrases inside prose without wrapping the prose', () {
      expect(
        normalizeLegacyMath(
          'The integral of f1(t) equals the integral of f2(t)',
        ),
        r'The $\int f_{1}(t)$ equals the $\int f_{2}(t)$',
      );
    });

    test('wraps a whole Unicode formula and converts Greek/subscripts', () {
      expect(
        normalizeLegacyMath('a0 = ∫_{t0}^{t0+T0} f(t)dt'),
        r'$a_{0} = \int_{t_{0}}^{t_{0}+T_{0}} f(t)\,dt$',
      );
      expect(
        normalizeLegacyMath('F(ω)=∫ f(t)e^{-jωt}dt'),
        r'$F(\omega)=\int f(t)e^{-j\omega t}\,dt$',
      );
    });

    test('handles the over-one-period phrase and symbol-only formulas', () {
      expect(
        normalizeLegacyMath('∫ over one period |f(t)| dt < ∞'),
        r'$\int_{\text{one period}} |f(t)| \,dt < \infty$',
      );
      expect(normalizeLegacyMath('2πδ(ω)'), r'$2\pi\delta(\omega)$');
      expect(normalizeLegacyMath('∑ |F_k|^2'), r'$\sum |F_{k}|^{2}$');
    });

    test('converts prose word-order integrals', () {
      expect(
        normalizeLegacyMath(
          'The integral of f1(t)f2(t) from t1 to t2 is zero',
        ),
        r'The $\int_{t_{1}}^{t_{2}} f_{1}(t)f_{2}(t)$ is zero',
      );
      expect(
        normalizeLegacyMath('The integral of (f1(t)+f2(t))^2 is zero'),
        r'The $\int (f_{1}(t)+f_{2}(t))^{2}$ is zero',
      );
    });

    test('converts the long stored prompt formula', () {
      final normalized = normalizeLegacyMath(
        'For the trigonometric set {1, cos(nω0t), sin(nω0t)} over one period '
        'T0=2π/ω0, what is the integral from 0 to T0 of '
        'sin(nω0t)cos(mω0t) dt for integer n and m?',
      );
      expect(
        normalized,
        contains(
          r'$\int_{0}^{T_{0}} \sin(n\omega_{0}t)\cos(m\omega_{0}t) \,dt$',
        ),
      );
      expect(normalized, isNot(contains('integral from')));
    });

    test('leaves plain prose, prose math, and delimited text unchanged', () {
      for (final text in [
        'T0 when n=m',
        'The integral of the product is zero',
        'Which widget cannot change its configuration once it is built?',
        r'$x^2$ already latex',
        'The Fourier transform F(ω) of a continuous-time signal f(t) is defined as:',
      ]) {
        expect(normalizeLegacyMath(text), text);
      }
    });

    test('is idempotent', () {
      final once = normalizeLegacyMath('a0 = ∫_{t0}^{t0+T0} f(t)dt');
      expect(normalizeLegacyMath(once), once);
    });
  });

  group('parseMathText', () {
    test('returns one text segment for plain input', () {
      final segments = parseMathText('Plain question');
      expect(segments, hasLength(1));
      expect(segments.single.kind, MathSegmentKind.text);
      expect(segments.single.text, 'Plain question');
    });

    test('splits inline math and surrounding text', () {
      final segments = parseMathText(r'Before $x^2$ after');
      expect(segments.map((segment) => segment.kind), [
        MathSegmentKind.text,
        MathSegmentKind.inlineMath,
        MathSegmentKind.text,
      ]);
      expect(segments[0].text, 'Before ');
      expect(segments[1].text, 'x^2');
      expect(segments[2].text, ' after');
    });

    test('parses display math before inline math', () {
      final segments = parseMathText(r'$$E=mc^2$$');
      expect(segments.single.kind, MathSegmentKind.displayMath);
      expect(segments.single.text, r'E=mc^2');
    });

    test('parses mixed text, inline, and display segments', () {
      final segments = parseMathText(r'One $x$ and $$y$$ two');
      expect(segments.map((segment) => segment.kind), [
        MathSegmentKind.text,
        MathSegmentKind.inlineMath,
        MathSegmentKind.text,
        MathSegmentKind.displayMath,
        MathSegmentKind.text,
      ]);
    });

    test('treats unmatched dollars and escaped dollars as plain text', () {
      expect(parseMathText(r'Broken $ x').single.text, r'Broken $ x');
      expect(parseMathText(r'Cost is \$5').single.text, r'Cost is $5');
    });

    test('normalizes legacy input before splitting', () {
      final segments = parseMathText('The integral of f(t) dt');
      expect(segments, hasLength(2));
      expect(segments[0].kind, MathSegmentKind.text);
      expect(segments[0].text, 'The ');
      expect(segments[1].kind, MathSegmentKind.inlineMath);
      expect(segments[1].text, r'\int f(t) \,dt');
    });
  });
}
```

- [ ] **Step 2: Run the tests and confirm the missing-file failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/math_text_parser_test.dart`

Expected: FAIL during compilation because `math_text_parser.dart` does not exist.

- [ ] **Step 3: Implement the parser and normalizer**

Create `lib/services/math_text_parser.dart` with:

```dart
/// A parsed piece of question text.
enum MathSegmentKind { text, inlineMath, displayMath }

class MathSegment {
  const MathSegment(this.text, this.kind);

  final String text;
  final MathSegmentKind kind;
}

final _mathDelimiter = RegExp(r'\$\$([\s\S]+?)\$\$|\$([^$]+?)\$');
final _wordIntegralFrom = RegExp(
  r'integral\s+from\s+([A-Za-z0-9_]+)\s+to\s+([A-Za-z0-9_]+)\s+of\s+(.+?)(?=\s*(?:[\]},.?;]|\b(?:for|when|is|equals)\b|$))',
  caseSensitive: false,
);
final _wordIntegralOfFrom = RegExp(
  r'integral\s+of\s+(.+?)\s+from\s+([A-Za-z0-9_]+)\s+to\s+([A-Za-z0-9_]+)',
  caseSensitive: false,
);
final _wordIntegralOf = RegExp(
  r'integral\s+of\s+(.+?)(?=\s*(?:[\]},.?;]|\b(?:from|for|when|is|equals)\b|$))',
  caseSensitive: false,
);
final _mathLook = RegExp(r'[0-9()\[\]{}^_=+\-*/∫∑Σ√∞±≈πωταδμ]');
final _sentenceEnd = RegExp(r'\.(\s|$)|\?');
final _wholeFormulaTrigger = RegExp(r'[=∫∑Σ√∞±≈πωταδμ\\^_]');
final _latexText = RegExp(r'\\text\{[^}]*\}');
final _latexCommand = RegExp(r'\\[A-Za-z]+');
final _bracedScript = RegExp(r'[\^_]\{[^}]*\}');
final _singleScript = RegExp(r'[\^_][A-Za-z0-9]');
final _word = RegExp(r'[A-Za-z]{2,}');
final _differential = RegExp(r'([)A-Za-z0-9}\s])d(t|ω|τ)(?![A-Za-z])');
final _function = RegExp(r'\b(sin|cos|tan|sec|csc|cot|exp|log|ln|Sa|sgn)\b');
final _greekDigit = RegExp(r'(ω|π|τ|α|δ|μ)(\d+)');
final _letterDigit = RegExp(r'\b([A-Za-z])(\d+)\b');
final _mathSymbol = RegExp('[∫∑Σ∞±≈ωπταδμ]');
final _sqrtParens = RegExp(r'√\(([^()]*)\)');
final _scriptGroup = RegExp(r'([_^])([A-Za-z0-9]+)');

const _allowedWords = {
  'sin',
  'cos',
  'tan',
  'sec',
  'csc',
  'cot',
  'Sa',
  'sgn',
  'exp',
  'log',
  'ln',
  'Re',
  'Im',
  'max',
  'min',
  'where',
  'for',
  'all',
  'and',
  'or',
  'dt',
};

const _commands = {
  '∫': '\\int',
  '∑': '\\sum',
  'Σ': '\\sum',
  '∞': '\\infty',
  '±': '\\pm',
  '≈': '\\approx',
  'ω': '\\omega',
  'π': '\\pi',
  'τ': '\\tau',
  'α': '\\alpha',
  'δ': '\\delta',
  'μ': '\\mu',
};

/// Splits text into plain and `$...$`/`$$...$$` math segments.
List<MathSegment> parseMathText(String text) {
  final normalized = normalizeLegacyMath(text);
  const placeholder = '\u0000';
  final escaped = normalized.replaceAll(r'\$', placeholder);
  final segments = <MathSegment>[];
  var cursor = 0;
  for (final match in _mathDelimiter.allMatches(escaped)) {
    if (match.start > cursor) {
      segments.add(
        MathSegment(
          escaped
              .substring(cursor, match.start)
              .replaceAll(placeholder, r'$'),
          MathSegmentKind.text,
        ),
      );
    }
    final display = match.group(1);
    if (display != null) {
      segments.add(MathSegment(display, MathSegmentKind.displayMath));
    } else {
      segments.add(MathSegment(match.group(2)!, MathSegmentKind.inlineMath));
    }
    cursor = match.end;
  }
  if (cursor < escaped.length) {
    segments.add(
      MathSegment(
        escaped.substring(cursor).replaceAll(placeholder, r'$'),
        MathSegmentKind.text,
      ),
    );
  }
  if (segments.isEmpty) {
    segments.add(const MathSegment('', MathSegmentKind.text));
  }
  return segments;
}

/// Converts the legacy word/Unicode notation into LaTeX delimiters.
///
/// Returns text containing `$` unchanged; unmatched or prose text passes
/// through. The function never throws and is idempotent.
String normalizeLegacyMath(String raw) {
  if (raw.contains(r'$')) return raw;
  var text = raw.replaceAll('∫ over one period', r'\int_{\text{one period}}');
  if (_isWholeFormula(text)) return '\$${_texifyMath(text)}\$';
  text = text.replaceAllMapped(_wordIntegralFrom, (match) {
    if (!_looksMath(match[3]!)) return match[0]!;
    return '\$\\int_{${_texifyMath(match[1]!)}}^{${_texifyMath(match[2]!)}} '
        '${_texifyMath(match[3]!.trim())}\$';
  });
  text = text.replaceAllMapped(_wordIntegralOfFrom, (match) {
    if (!_looksMath(match[1]!)) return match[0]!;
    return '\$\\int_{${_texifyMath(match[2]!)}}^{${_texifyMath(match[3]!)}} '
        '${_texifyMath(match[1]!.trim())}\$';
  });
  text = text.replaceAllMapped(_wordIntegralOf, (match) {
    if (!_looksMath(match[1]!)) return match[0]!;
    return '\$\\int ${_texifyMath(match[1]!.trim())}\$';
  });
  return text;
}

bool _looksMath(String value) => _mathLook.hasMatch(value);

bool _isWholeFormula(String text) {
  if (_sentenceEnd.hasMatch(text)) return false;
  if (!_wholeFormulaTrigger.hasMatch(text)) return false;
  final stripped = text
      .replaceAll(_latexText, ' ')
      .replaceAll(_latexCommand, ' ')
      .replaceAll(_bracedScript, ' ')
      .replaceAll(_singleScript, ' ');
  final words = _word.allMatches(stripped).map((match) => match[0]!);
  return words.every(_allowedWords.contains);
}

String _texifyMath(String input) {
  var text = input;
  text = text.replaceAllMapped(
    _differential,
    (match) => '${match[1]}\\,d${match[2]}',
  );
  text = text.replaceAllMapped(_function, (match) {
    final function = match[1]!;
    if (function == 'Sa' || function == 'sgn') {
      return '\\mathrm{$function}';
    }
    return '\\$function';
  });
  text = text.replaceAllMapped(
    _greekDigit,
    (match) => '${match[1]}_{${match[2]}}',
  );
  text = text.replaceAllMapped(
    _letterDigit,
    (match) => '${match[1]}_{${match[2]}}',
  );
  text = text.replaceAllMapped(_mathSymbol, (match) {
    final command = _commands[match[0]]!;
    final next = match.end < text.length ? text[match.end] : '';
    return next.isNotEmpty && RegExp(r'[A-Za-z]').hasMatch(next)
        ? '$command '
        : command;
  });
  text = text.replaceAll('−', '-').replaceAll('·', '\\cdot ');
  text = text.replaceAllMapped(
    _sqrtParens,
    (match) => '\\sqrt{${match[1]}}',
  );
  text = text.replaceAll('√', '\\sqrt ');
  text = text.replaceAllMapped(
    _scriptGroup,
    (match) => '${match[1]}{${match[2]}}',
  );
  return text;
}
```

- [ ] **Step 4: Run the parser tests**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/math_text_parser_test.dart`

Expected: PASS for all normalizer, parser, idempotence and prose-passthrough cases. If an exact-string test differs only by a space inside math (spaces are ignored in math mode), fix the regex or the expected string so the test reflects the intended output rather than dropping the assertion.

### Task 2: MathText Renderer and flutter_math_fork

**Files:**
- Modify: `pubspec.yaml:30-48`, `pubspec.lock` (generated)
- Create: `lib/views/math_text.dart`
- Test: `test/math_text_widget_test.dart`

**Interfaces:**
- Consumes: `parseMathText`, `MathSegment`, `MathSegmentKind` from Task 1.
- Produces: `MathText(String text, {TextStyle? style, TextAlign? textAlign, int? maxLines, TextOverflow? overflow})`.

- [ ] **Step 1: Add the dependency**

Add under `dependencies` in `pubspec.yaml` (after `flutter_secure_storage`):

```yaml
  # Pure-Dart LaTeX renderer for quiz math (no WebView).
  flutter_math_fork: ^0.7.4
```

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter pub get`

Expected: resolves `flutter_math_fork 0.7.4` and `tuple 2.0.2`; `pubspec.lock` updates.

- [ ] **Step 2: Write the failing widget tests**

Create `test/math_text_widget_test.dart` with:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/views/math_text.dart';

Future<void> pumpMathText(WidgetTester tester, String text) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MathText(
          text,
          style: const TextStyle(fontSize: 16, color: Colors.white),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('plain text stays a normal Text and renders no Math', (
    tester,
  ) async {
    await pumpMathText(tester, 'Plain question');
    expect(find.text('Plain question'), findsOneWidget);
    expect(find.byType(Math), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('inline and display math render Math widgets', (tester) async {
    await pumpMathText(tester, r'Area $x^2$ done');
    expect(find.byType(Math), findsOneWidget);
    expect(tester.takeException(), isNull);

    await pumpMathText(tester, r'$$E=mc^2$$');
    expect(find.byType(Math), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mixed inline and display math renders both', (tester) async {
    await pumpMathText(tester, r'One $x$ and $$y^2$$ two');
    expect(find.byType(Math), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('legacy notation is normalized into a Math widget', (
    tester,
  ) async {
    await pumpMathText(tester, 'a0 = ∫_{t0}^{t0+T0} f(t)dt');
    expect(find.byType(Math), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('malformed LaTeX falls back to raw text without throwing', (
    tester,
  ) async {
    await pumpMathText(tester, r'Broken $\frac{1}{2$ end');
    expect(tester.takeException(), isNull);
    expect(find.textContaining(r'\frac'), findsOneWidget);
  });
}
```

- [ ] **Step 3: Run the tests and confirm the missing-widget failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/math_text_widget_test.dart`

Expected: FAIL during compilation because `lib/views/math_text.dart` does not exist.

- [ ] **Step 4: Implement MathText**

Create `lib/views/math_text.dart` with:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';

import '../services/math_text_parser.dart';

/// Renders plain text and `$...$` / `$$...$$` LaTeX segments.
///
/// Plain-only input returns a normal [Text], so existing UI and `find.text`
/// behavior are unchanged. Malformed LaTeX falls back to the raw segment.
class MathText extends StatelessWidget {
  const MathText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final segments = parseMathText(text);
    if (segments.length == 1 && segments.single.kind == MathSegmentKind.text) {
      return Text(
        segments.single.text,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final hasDisplay = segments.any(
      (segment) => segment.kind == MathSegmentKind.displayMath,
    );
    if (!hasDisplay) {
      return Text.rich(
        TextSpan(children: _inlineSpans(segments, style)),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final blocks = <Widget>[];
    var pending = <MathSegment>[];

    void flushText() {
      if (pending.isEmpty) return;
      blocks.add(
        Text.rich(
          TextSpan(children: _inlineSpans(pending, style)),
          style: style,
          textAlign: textAlign,
        ),
      );
      pending = [];
    }

    for (final segment in segments) {
      if (segment.kind == MathSegmentKind.displayMath) {
        flushText();
        blocks.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Center(
              child: _MathView(tex: segment.text, style: style, display: true),
            ),
          ),
        );
      } else {
        pending.add(segment);
      }
    }
    flushText();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks,
    );
  }
}

List<InlineSpan> _inlineSpans(List<MathSegment> segments, TextStyle? style) {
  return [
    for (final segment in segments)
      if (segment.kind == MathSegmentKind.text)
        TextSpan(text: segment.text)
      else
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: _MathView(tex: segment.text, style: style, display: false),
        ),
  ];
}

class _MathView extends StatelessWidget {
  const _MathView({
    required this.tex,
    required this.style,
    required this.display,
  });

  final String tex;
  final TextStyle? style;
  final bool display;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = style ?? DefaultTextStyle.of(context).style;
    return Math.tex(
      tex,
      mathStyle: display ? MathStyle.display : MathStyle.text,
      textStyle: effectiveStyle,
      onErrorFallback: (_) => Text('\$$tex\$', style: effectiveStyle),
    );
  }
}
```

- [ ] **Step 5: Run the widget tests**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/math_text_widget_test.dart`

Expected: PASS for plain, inline, display, mixed, legacy and malformed input; no exceptions.

### Task 3: Apply MathText in Every Read View

**Files:**
- Modify: `lib/views/reel_quiz_feed.dart:1-6,160-167,343-348,425-432`
- Modify: `lib/views/session_summary.dart:1-4,238-243`
- Modify: `lib/views/set_editor.dart:1-12,537-553`
- Test: `test/math_rendering_test.dart`

**Interfaces:**
- Consumes: `MathText` from Task 2.
- Produces: rendered math in the reel, summary, draft review and saved editor.

- [ ] **Step 1: Write the failing integration tests**

Create `test/math_rendering_test.dart` with:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/data/ai_settings_store.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:mindscroll/theme/mindscroll_theme.dart';
import 'package:mindscroll/views/reel_quiz_feed.dart';
import 'package:mindscroll/views/set_editor.dart';

import 'test_doubles.dart';

const mathQuestion = Question(
  id: 'math-1',
  category: 'Signals',
  prompt: r'Evaluate $\int_{0}^{T_0} f(t)\,dt$.',
  options: [r'$T_0$', r'$T_0/2$', r'$0$', r'$2T_0$'],
  correctIndex: 2,
  explanation: r'The integral over a full period is $0$.',
);

const mathSet = StudySet(
  id: 'math-set',
  title: 'Signals math',
  folderId: 'comp4521',
  source: StudySetSource.manual,
  questions: [mathQuestion],
);

void main() {
  testWidgets('quiz reel renders math prompt, options and explanation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: mindScrollDarkTheme, home: ReelQuizFeed(studySet: mathSet)),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsAtLeastNWidgets(6));
  });

  testWidgets('session summary renders a math missed prompt', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: mindScrollDarkTheme, home: ReelQuizFeed(studySet: mathSet)),
    );
    await tester.pump();
    await tester.fling(find.byType(PageView), const Offset(0, -400), 800);
    await tester.pumpAndSettle();

    expect(find.text('Set complete!'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsWidgets);
  });

  testWidgets('draft review renders a math prompt and correct answer', (
    tester,
  ) async {
    final library = LibraryController(
      repository: InMemoryLibraryRepository(seed: false),
    );
    await library.load();
    const draft = StudySet(
      id: 'draft',
      title: 'Draft',
      folderId: 'f',
      source: StudySetSource.pdfAi,
      questions: [mathQuestion],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: mindScrollDarkTheme,
        home: SetEditorScreen.draft(draftSet: draft, library: library),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsNWidgets(2));
  });

  testWidgets('saved editor renders a math prompt', (tester) async {
    final library = LibraryController(
      repository: InMemoryLibraryRepository(seed: false),
    );
    await library.load();
    await library.createFolder('Folder');
    await library.createStudySet(
      title: 'Set',
      folderId: library.folders.single.id,
    );
    final id = library.studySets.single.id;
    await library.saveQuestion(id, mathQuestion);

    await tester.pumpWidget(
      MaterialApp(
        theme: mindScrollDarkTheme,
        home: SetEditorScreen(
          setId: id,
          library: library,
          settingsStore: InMemoryAiSettingsStore(),
          pdfPicker: const FakePdfPicker(),
          pdfTextService: const FakePdfTextService(),
          questionGenerator: const FakeQuestionGenerator(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run the integration tests and confirm failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/math_rendering_test.dart`

Expected: FAIL because the views still use plain `Text`; the `find.byType(Math)` assertions find nothing (except where the widget tree already includes none).

- [ ] **Step 3: Apply MathText to the reel**

In `lib/views/reel_quiz_feed.dart`, add `import 'math_text.dart';` after the session-summary import, then:

Replace the prompt `Text`:

```dart
                    MathText(
                      question.prompt,
                      style: const TextStyle(
                        fontSize: 22,
                        height: 1.3,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
```

Replace the option label inside `_OptionTile`:

```dart
              Expanded(
                child: MathText(
                  label,
                  style: const TextStyle(fontSize: 15, height: 1.25),
                ),
              ),
```

Replace the explanation `Text`:

```dart
          MathText(
            question.explanation,
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 14,
              height: 1.4,
            ),
          ),
```

- [ ] **Step 4: Apply MathText to the session summary**

In `lib/views/session_summary.dart`, add `import 'math_text.dart';` after the theme import, then replace the missed prompt:

```dart
                    MathText(
                      prompt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: inter(fontSize: 13, height: 1.4),
                    ),
```

- [ ] **Step 5: Apply MathText to the editor**

In `lib/views/set_editor.dart`, add `import 'math_text.dart';` after the PDF import import, then replace the question prompt:

```dart
        MathText(
          question.prompt,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: inter(fontSize: 14, height: 1.42, fontWeight: FontWeight.w600),
        ),
```

Replace the correct-answer `Text` with:

```dart
        MathText(
          draft
              ? question.type == QuestionType.trueFalse
                    ? 'Correct: $correctAnswer'
                    : 'Correct: ${String.fromCharCode(65 + question.correctIndex)} · $correctAnswer'
              : question.type == QuestionType.trueFalse
              ? 'Answer: $correctAnswer'
              : 'Answer: ${String.fromCharCode(65 + question.correctIndex)}',
          style: inter(
            color: draft ? _correctColor : colors.primary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
```

- [ ] **Step 6: Run the integration tests**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/math_rendering_test.dart`

Expected: PASS for the reel, summary, draft review and saved editor; no exceptions.

- [ ] **Step 7: Run the existing widget suites**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/widget_test.dart test/pdf_import_widget_test.dart`

Expected: PASS unchanged, because plain-only `MathText` returns a normal `Text` and plain question text still satisfies the existing `find.text` assertions.

### Task 4: AI LaTeX System Prompt

**Files:**
- Modify: `lib/services/question_generator.dart:117-130`
- Test: `test/question_generator_test.dart`

**Interfaces:**
- Produces: the generator system prompt requires LaTeX for prompt, every option and explanation.

- [ ] **Step 1: Write the failing prompt test**

Append inside `main()` in `test/question_generator_test.dart` (the `systemMessage` helper already exists):

```dart
test('system prompt requires LaTeX for every math field', () async {
  final transport = FakeTransport(AiHttpResponse(200, validMixedPayload));
  await DeepSeekQuestionGenerator(transport: transport).generate(
    settings: const AiSettings(apiKey: 'secret'),
    text: 'PDF text',
    count: 2,
  );

  final system = systemMessage(transport);
  expect(system, contains('Every mathematical expression must be LaTeX'));
  expect(system, contains(r'\int'));
  expect(system, contains('every option'));
  expect(system, contains('Do not use LaTeX environments'));
});
```

- [ ] **Step 2: Run the test and confirm failure**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/question_generator_test.dart --plain-name 'system prompt requires LaTeX for every math field'`

Expected: FAIL because the system prompt has no LaTeX clause.

- [ ] **Step 3: Add the clause**

In `_buildSystemPrompt`, immediately after the base `StringBuffer` construction and before the existing-question block, add:

```dart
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
```

- [ ] **Step 4: Run the generator tests**

Run: `/c/Projects/flutter_sdk/flutter/bin/flutter test test/question_generator_test.dart`

Expected: PASS, including the LaTeX-clause test and all prior prompt/dedup/parsing tests.

### Task 5: Full Verification, Build/Install, and Documentation

**Files:**
- Verify: all files changed in Tasks 1–4
- Modify: `docs/progress-log.md`
- Modify: `docs/AI-HANDOFF.md`

**Interfaces:**
- Consumes: the completed implementation and focused evidence.
- Produces: reproducible verification evidence and an accurate handoff.

- [ ] **Step 1: Format and inspect the scoped diff**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/dart format lib test
/c/Projects/flutter_sdk/flutter/bin/dart format --output=none --set-exit-if-changed lib test
git diff --check
git status --short
```

Expected: the second format command exits 0 with 0 changes; `git diff --check` emits no whitespace errors (LF/CRLF notices are acceptable). Confirm `pubspec.yaml` and `pubspec.lock` contain only the `flutter_math_fork` addition and its transitive `tuple`.

- [ ] **Step 2: Run static analysis and the full hermetic suite**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter analyze
/c/Projects/flutter_sdk/flutter/bin/flutter test
```

Expected: `No issues found!` and `All tests passed!`. Record the exact count. Do not make a live AI request.

- [ ] **Step 3: Build and install the standard Android profile APK**

Run:

```bash
/c/Projects/flutter_sdk/flutter/bin/flutter build apk --profile --target-platform android-arm64
adb devices -l
adb install -r build/app/outputs/flutter-apk/app-profile.apk
```

Expected: the build succeeds without a `-P` override and the connected device installs with `Success` while preserving data. Record the APK size (the math fonts may increase it). If the device is secure-locked, state that on-device visual inspection was not possible; do not claim it.

- [ ] **Step 4: Update the report and handoff with observed facts**

Prepend a dated **Math rendering and LaTeX generation (18 Nov)** section to `docs/progress-log.md`. Document:

- The exact evidence from the device DB (word `integral`, Unicode math, zero LaTeX).
- The `flutter_math_fork` dependency and the plain-`Text` behavior.
- The normalizer rules and the before/after examples.
- The AI prompt clause and that new generations use LaTeX.
- Red/green focused evidence, full test count, APK size/install result.
- That existing rows were not rewritten and the normalizer runs at display time.
- That on-device visual math checks were unverified if the device was locked; no live AI request.

Add a **Claude Code (AI coding assistant)** bullet under the Sprint 3 AI Tool Usage Log noting subagent-driven TDD, fake/host verification and no live AI requests.

Refresh `docs/AI-HANDOFF.md` in place: timestamp, working tree, dependency, test counts, build/install evidence, current focus, and a new handoff-log entry. State that SQLite remains schema v4, no rows were migrated, and no commit/push occurred. Do not claim Sprint 4 started.

- [ ] **Step 5: Clean artifacts and review the final deliverable**

Run:

```bash
git status --short
git diff --check
```

Remove only temporary screenshots/logs created by this task. Re-read the final diff against the spec and confirm: plain content still renders as `Text`; all four read views use `MathText`; the normalizer leaves prose/data untouched; the AI prompt requires LaTeX; no dependency beyond `flutter_math_fork` was added.

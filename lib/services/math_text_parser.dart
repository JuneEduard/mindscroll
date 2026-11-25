/// A parsed piece of question text.
enum MathSegmentKind { text, inlineMath, displayMath }

class MathSegment {
  const MathSegment(this.text, this.kind);

  final String text;
  final MathSegmentKind kind;
}

final _mathDelimiter = RegExp(r'\$\$([\s\S]+?)\$\$|\$([^$]+?)\$');
final _wordIntegralFrom = RegExp(
  r'integral\s+from\s+([A-Za-z0-9_]+)\s+to\s+([A-Za-z0-9_]+)\s+of\s+(.+?)(?=\s*(?:[\].,?;]|\b(?:for|when|is|equals)\b|$))',
  caseSensitive: false,
);
final _wordIntegralOfFrom = RegExp(
  r'integral\s+of\s+(.+?)\s+from\s+([A-Za-z0-9_]+)\s+to\s+([A-Za-z0-9_]+)',
  caseSensitive: false,
);
final _wordIntegralOf = RegExp(
  r'integral\s+of\s+(.+?)(?=\s*(?:[\].,?;]|\b(?:from|for|when|is|equals)\b|$))',
  caseSensitive: false,
);
final _mathLook = RegExp(r'[0-9()\[\]{}^_=+\-*/∫∑Σ√∞±≈πωταδμ]');
final _singleLetterBody = RegExp(r'^[A-Za-z]$');
final _mathFunctionWord = RegExp(
  r'\b(?:sin|cos|tan|sec|csc|cot|Sa|sgn|exp|log|ln)\b',
);
final _sentenceEnd = RegExp(r'\.(\s|$)|\?');
final _wholeFormulaTrigger = RegExp(r'[=∫∑Σ√∞±≈πωταδμ^_]');
final _latexText = RegExp(r'\\text\{[^}]*\}');
final _latexCommand = RegExp(r'\\[A-Za-z]+');
final _bracedScript = RegExp(r'[\^_]\{[^}]*\}');
final _singleScript = RegExp(r'[\^_][A-Za-z0-9]');
final _word = RegExp(r'[A-Za-z]{2,}');
final _differentialWord = RegExp(r'^d[A-Za-z]$');
final _differential = RegExp(r'([^A-Za-z]|^)d(t|ω|τ)(?![A-Za-z])');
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
          escaped.substring(cursor, match.start).replaceAll(placeholder, r'$'),
          MathSegmentKind.text,
        ),
      );
    }
    final display = match.group(1);
    if (display != null) {
      segments.add(
        MathSegment(
          display.replaceAll(placeholder, r'\$'),
          MathSegmentKind.displayMath,
        ),
      );
    } else {
      segments.add(
        MathSegment(
          match.group(2)!.replaceAll(placeholder, r'\$'),
          MathSegmentKind.inlineMath,
        ),
      );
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
  var text = raw;
  const phrase = '∫ over one period';
  if (text.contains(phrase)) {
    final replaced = text.replaceAll(phrase, r'\int_{\text{one period}}');
    if (_isWholeFormula(replaced)) return '\$${_texifyMath(replaced)}\$';
    text = text.replaceAll(phrase, r'$\int_{\text{one period}}$');
  }
  if (_isWholeFormula(text)) return '\$${_texifyMath(text)}\$';
  text = text.replaceAllMapped(_wordIntegralFrom, (match) {
    if (!_looksMath(match[3]!) || !_balanced(match[3]!)) return match[0]!;
    return '\$\\int_{${_texifyMath(match[1]!)}}^{${_texifyMath(match[2]!)}} '
        '${_texifyMath(match[3]!.trim())}\$';
  });
  text = text.replaceAllMapped(_wordIntegralOfFrom, (match) {
    if (!_looksMath(match[1]!) || !_balanced(match[1]!)) return match[0]!;
    return '\$\\int_{${_texifyMath(match[2]!)}}^{${_texifyMath(match[3]!)}} '
        '${_texifyMath(match[1]!.trim())}\$';
  });
  text = text.replaceAllMapped(_wordIntegralOf, (match) {
    if (!_looksMath(match[1]!) || !_balanced(match[1]!)) return match[0]!;
    return '\$\\int ${_texifyMath(match[1]!.trim())}\$';
  });
  return text;
}

bool _isAllowedWord(String word) =>
    _allowedWords.contains(word) || _differentialWord.hasMatch(word);

bool _looksMath(String value) {
  final trimmed = value.trim();
  final hasToken =
      _mathLook.hasMatch(trimmed) ||
      _singleLetterBody.hasMatch(trimmed) ||
      _mathFunctionWord.hasMatch(trimmed);
  if (!hasToken) return false;
  final stripped = trimmed
      .replaceAll(_latexText, ' ')
      .replaceAll(_latexCommand, ' ')
      .replaceAll(_bracedScript, ' ')
      .replaceAll(_singleScript, ' ');
  return _word
      .allMatches(stripped)
      .map((match) => match[0]!)
      .every(_isAllowedWord);
}

bool _balanced(String value) {
  var parens = 0;
  var brackets = 0;
  var braces = 0;
  for (var index = 0; index < value.length; index++) {
    final char = value[index];
    if (char == '(') parens++;
    if (char == ')') parens--;
    if (char == '[') brackets++;
    if (char == ']') brackets--;
    if (char == '{') braces++;
    if (char == '}') braces--;
    if (parens < 0 || brackets < 0 || braces < 0) return false;
  }
  return parens == 0 && brackets == 0 && braces == 0;
}

bool _isWholeFormula(String text) {
  if (_sentenceEnd.hasMatch(text)) return false;
  if (!_wholeFormulaTrigger.hasMatch(text)) return false;
  final stripped = text
      .replaceAll(_latexText, ' ')
      .replaceAll(_latexCommand, ' ')
      .replaceAll(_bracedScript, ' ')
      .replaceAll(_singleScript, ' ');
  final words = _word.allMatches(stripped).map((match) => match[0]!);
  return words.every(_isAllowedWord);
}

String _texifyMath(String input) {
  final protected = RegExp(r'\\text\{[^}]*\}|\\[A-Za-z]+');
  final result = StringBuffer();
  var cursor = 0;
  for (final match in protected.allMatches(input)) {
    result.write(_convertMathText(input.substring(cursor, match.start)));
    result.write(match[0]);
    cursor = match.end;
  }
  result.write(_convertMathText(input.substring(cursor)));
  return result.toString();
}

String _convertMathText(String input) {
  var text = input;
  text = text.replaceAllMapped(
    _differential,
    (match) => '${match[1] ?? ''}\\,d${match[2]}',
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
  text = text.replaceAllMapped(_sqrtParens, (match) => '\\sqrt{${match[1]}}');
  text = text.replaceAll('√', '\\sqrt ');
  text = text.replaceAllMapped(
    _scriptGroup,
    (match) => '${match[1]}{${match[2]}}',
  );
  return text;
}

# Math Rendering and LaTeX Generation

## Goal

Render mathematical notation in quiz content instead of showing plain words or raw
markup, and instruct the AI to emit LaTeX for all new questions. Existing saved
questions are normalized locally at display time; saved rows are never rewritten.

## Evidence and Scope

Device database inspection (`mindscroll.db`) found:

- 7 questions containing the word `integral` in prompts/options, e.g.
  `c12 = [integral from t1 to t2 of f1(t)f2(t) dt] / ...`.
- 7 questions containing Unicode `∫` and Greek letters, e.g.
  `a0 = ∫_{t0}^{t0+T0} f(t)dt`.
- 0 questions containing LaTeX (`\int`, `\frac`, `\sqrt`, `$...$`).

The app is rendering stored text faithfully; the missing piece is both a
renderer and a formatting instruction for the AI.

This spec covers:

- LaTeX rendering in every read-only question view.
- The AI system-prompt change that produces LaTeX for new generations.
- A display-time, local normalizer for the existing word/Unicode notation.
- Dependency, error handling, tests and verification.

Out of scope: a live preview in the question editor, database migration or row
rewriting, AI regeneration of existing content, incremental draft generation,
and folder creation. Those are separate workstreams.

## Dependency

Add `flutter_math_fork: ^0.7.4` to `pubspec.yaml` (and the resulting
`pubspec.lock` change). It resolves on Flutter 3.47.8, is pure Dart with no
WebView or native setup, and brings `tuple 2.0.2`, `nested 1.0.0` and
`provider 6.1.5+1` transitively. `provider` is used internally by
`flutter_math_fork` for its math mode; the app does not use it for app state,
which remains native `ChangeNotifier`.

## Rendering Component

### File structure

- `lib/services/math_text_parser.dart`: pure delimiter parser plus the legacy
  normalizer. No Flutter widgets, so it is unit-testable.
- `lib/views/math_text.dart`: `MathText`, the widget used by read views.

### Delimiter parser

`parseMathText(String text)` splits text into segments:

- Plain text.
- Inline math delimited by `$...$`.
- Display math delimited by `$$...$$`, matched before single dollars.

Rules:

- An unmatched `$` is plain text.
- `\$` is a literal dollar, not a delimiter. When restored, it stays escaped
  as `\$` inside inline/display math segments (so LaTeX treats it as literal)
  and becomes `$` in plain text.
- The parser never throws on malformed delimiters; it treats unmatched or
  malformed spans as plain text.
- Input that is entirely plain produces one plain segment.

### `MathText` widget

`MathText(text, {style, textAlign, maxLines, overflow})`:

- **Plain-only input** returns a normal `Text` with the supplied style and
  overflow settings. Existing plain-text UI and `find.text` tests stay
  unchanged.
- **Inline math** renders with `Math.tex(tex, mathStyle: MathStyle.text,
  textStyle: style)` inside a `WidgetSpan` with
  `PlaceholderAlignment.middle`, mixed with plain `TextSpan`s in `Text.rich`.
- **Display math** renders as a centred block; mixed content is laid out as a
  `Column` of plain/mixed text blocks and display-math blocks.
- Math inherits the surrounding colour, font size and weight through
  `textStyle`; the math font supplies its own glyphs.
- **Malformed LaTeX** falls back to the original raw segment (including its
  delimiters) instead of throwing. Inline fallback uses `$...$`; display
  fallback uses `$$...$$`. The fallback is covered by widget tests.

## AI Prompt Change

`_buildSystemPrompt` in `lib/services/question_generator.dart` gains this
requirement (rendered as clear prose, not a separate API field):

> Every mathematical expression must be LaTeX. Wrap inline math in `$...$` and
> standalone equations in `$$...$$`. Use commands such as `\int`, `\frac`,
> `\sqrt`, `\sum`, `\infty`, `\omega`, `\pi`, `\tau`, `\alpha`, and limits such
> as `\int_{a}^{b}`. Do not write mathematical operations as words (for example,
> write `$\int_{a}^{b} f(t)\,dt$`, not "integral from a to b of f(t) dt"), and
> do not use raw `^{...}` or `_{...}` outside math delimiters. Use LaTeX in the
> prompt, every option, and the explanation. Do not use LaTeX environments,
> packages, or macros beyond common commands.

The generated strings are stored unchanged in the existing `prompt`, `options`
and `explanation` fields; no schema or parser validation changes.

## Display-Time Legacy Normalizer

Existing questions contain no `$` delimiters. When `MathText` receives a string
with no `$`, it runs `normalizeLegacyMath(text)` before parsing. The normalizer
is pure, deterministic, idempotent and **never writes to the database**.

### Rules, applied in order

1. **Already delimited:** if the text contains `$`, return it unchanged.
2. **Specific observed phrase:** replace `∫ over one period` with
   `\int_{\text{one period}}`. If that replacement makes the whole string a
   formula, convert and wrap it as usual; otherwise substitute the inline span
   `$\int_{\text{one period}}$` so the surrounding prose stays readable and no
   raw LaTeX leaks outside delimiters.
3. **Whole-formula wrapping:** if the string is formula-like — no sentence-ending
   `.` or `?`, and no ordinary prose words outside known math functions/commands
   — convert it to LaTeX and wrap the whole string in `$...$`. A word is any run
   of two or more ASCII letters outside a LaTeX command or `\text{...}`. The only
   permitted words are `sin`, `cos`, `tan`, `sec`, `csc`, `cot`, `Sa`, `sgn`,
   `exp`, `log`, `ln`, `Re`, `Im`, `max`, `min`, `where`, `for`, `all`, `and`,
   `or`, plus single-letter differential forms such as `dt` (matching
   `^d[A-Za-z]$`). The string must also contain `=` or one of `∫∑Σ√∞±≈πωταδμ^{_`
   to qualify. Braced script contents (`^{...}`/`_{...}`) and existing LaTeX
   commands/`\text{...}` are treated as math and ignored for the prose-word
   check.
   Examples: `a0 = ∫_{t0}^{t0+T0} f(t)dt`, `F(ω)=∫ f(t)e^{-jωt}dt`,
   `F_k = (a_k + j b_k)/2`, `2πδ(ω)`, `∑ |F_k|^2`.
4. **Word-form integrals**, case-insensitive, most specific first:
   - `integral from A to B of BODY` → `$\int_{A}^{B} BODY$`
   - `integral of BODY from A to B` → `$\int_{A}^{B} BODY$`
   - `integral of BODY` → `$\int BODY$`

   `A` and `B` are tokens matching `[A-Za-z0-9_]+` (e.g. `t1`, `t2`, `0`, `T0`).
   `BODY` stops at `]`, `,`, `.`, `?`, `;`, ` for `, ` when `, ` is `, or
   ` equals `, or the end. Parentheses inside `BODY` are preserved (they are
   common in `f1(t)f2(t)`); a trailing closing parenthesis is allowed to remain
   inside the math span. `BODY` converts only when it contains a math token
   (`0-9`, brackets/parentheses/braces, `^`, `_`, `=`, `+`, `-`, `*`, `/`, or a
   math symbol), is exactly one ASCII letter, or contains a math function name,
   **and** every ordinary word in it is in the allowed list or is a
   single-letter differential (`^d[A-Za-z]$`); otherwise the phrase is prose and
   passes through. `BODY` must also have balanced parentheses, brackets and
   braces, so a comma-truncated body such as `f(a` does not produce malformed
   LaTeX. A trailing differential (`dt`, `dω`, `dτ`) is kept with a thin space
   before it.
5. **Math-span conversion:** inside a wrapped or replacement span, convert
   `∫`→`\int`, `∑`/`Σ`→`\sum`, `√`→`\sqrt`, `∞`→`\infty`, `±`→`\pm`,
   `≈`→`\approx`, `ω`→`\omega`, `π`→`\pi`, `τ`→`\tau`, `α`→`\alpha`,
   `δ`→`\delta`, `μ`→`\mu`, `−`→`-`, and `·`→`\cdot`. Convert the function
   names `sin`, `cos`, `tan`, `sec`, `csc`, `cot`, `exp`, `log`, `ln` to their
   LaTeX commands and `Sa`/`sgn` to `\mathrm{Sa}`/`\mathrm{sgn}`. Preserve
   existing `^{...}`/`_{...}`; brace `_x`/`^x`; convert letter-digit variable
   patterns (`t0`, `F1`, `c12`, `ω0`) to subscripts inside the math span only.
   Existing LaTeX commands (`\[A-Za-z]+`) and `\text{...}` regions are preserved
   verbatim, so an input such as `\sin x` is not double-escaped to `\\sin x`.
   A differential (`dt`, `dω`, `dτ`) keeps a thin `\,` space before it.
6. **Unmatched text** is returned unchanged. The normalizer never guesses at
   prose, never converts ordinary English, and never wraps a sentence that
   contains regular words.

### Behaviour examples

| Stored | Normalized display |
|---|---|
| `c12 = [integral from t1 to t2 of f1(t)f2(t) dt] / [integral from t1 to t2 of f2^2(t) dt]` | `c12 = [$\int_{t_1}^{t_2} f_1(t)f_2(t)\,dt$] / [$\int_{t_1}^{t_2} f_2^2(t)\,dt$]` |
| `The integral of f1(t) equals the integral of f2(t)` | `The $\int f_1(t)$ equals the $\int f_2(t)$` |
| `a0 = ∫_{t0}^{t0+T0} f(t)dt` | `$a_0 = \int_{t_0}^{t_0+T_0} f(t)\,dt$` |
| `F(ω)=∫ f(t)e^{-jωt}dt` | `$F(\omega)=\int f(t)e^{-j\omega t}\,dt$` |
| `∫ over one period \|f(t)\| dt < ∞` | `$\int_{\text{one period}} \|f(t)\|\,dt < \infty$` |
| `F_k = (a_k + j b_k)/2` | `$F_k = (a_k + j b_k)/2$` |
| `T0 when n=m` | unchanged (contains prose) |
| `Which widget cannot change its configuration once it is built?` | unchanged |

### Limitations

The normalizer is a best-effort display layer. Formulas embedded mid-sentence
without a recognized word pattern may remain plain; they still show their
Unicode signs, but are not typeset. Any unsupported LaTeX command falls back to
the raw segment. The saved text is always preserved, so a later normalizer
improvement can fix the display without data loss.

## Integration Points

Use `MathText` in every existing read-only question render site:

- `lib/views/reel_quiz_feed.dart`: question prompt, every option label, and the
  explanation.
- `lib/views/session_summary.dart`: missed-question prompt.
- `lib/views/set_editor.dart`: question prompt in the saved and draft tiles, and
  the draft's correct-answer text (including its plain `Correct: … ·` prefix).
- Plain answer letters, category/type labels, and all input `TextField`s remain
  unchanged. The question editor shows raw LaTeX by design; no preview.

## Error Handling

- Malformed LaTeX or an unsupported command renders the raw segment.
- The normalizer never throws; unmatched input passes through.
- No network access is needed to render math.
- The AI may still emit Unicode or words despite the prompt; the display
  normalizer covers the observed legacy patterns, and the prompt change applies
  to all new generations.

## Testing

### Parser/normalizer unit tests

Use representative strings from the device database as a fixture. Cover:

- Plain English passes through unchanged.
- Inline `$...$` and display `$$...$$` parsing, including mixed text.
- Unmatched or escaped `$` handling.
- Word-form integral conversion, including the examples above.
- Whole-formula conversion and the `∫ over one period` phrase.
- Prose containing math words but no formula is not wrapped incorrectly.
- Unicode/Greek/subscript conversion inside wrapped spans.
- Idempotence: normalizing already-delimited text leaves it unchanged.
- Malformed LaTeX falls back to raw at the widget level.

### Widget tests

- `MathText` with plain, inline, display, mixed and malformed input; no
  exceptions and the expected `Math` widgets appear.
- Reel feed with a math prompt, math options and a math explanation.
- Session summary with a math missed-question prompt.
- Draft review with a math prompt and correct answer.
- Saved-set editor with a math prompt.
- All existing plain-text widget tests continue to pass, because plain-only
  `MathText` returns a normal `Text`.

### Generator tests

- The system prompt contains the LaTeX instruction and the requirement applies
  to prompt, options and explanation.
- Existing parsing/validation tests are unchanged.

### Verification

- `dart format`, `flutter analyze`, full `flutter test`.
- Standard `flutter build apk --profile --target-platform android-arm64` and
  `adb install -r` in place, when a device is available.
- No live AI request solely for verification. Host tests use the real stored
  strings.
- The connected device may be secure-locked; on-device visual confirmation is
  recorded as unverified if so.
- Work in the current workspace. Do not commit or push unless explicitly
  requested. No schema, repository, endpoint or AI-settings changes.

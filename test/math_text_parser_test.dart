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

    test(
      'converts integral phrases inside prose without wrapping the prose',
      () {
        expect(
          normalizeLegacyMath(
            'The integral of f1(t) equals the integral of f2(t)',
          ),
          r'The $\int f_{1}(t)$ equals the $\int f_{2}(t)$',
        );
      },
    );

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

    test('keeps the over-one-period phrase readable in prose', () {
      expect(
        normalizeLegacyMath('What is ∫ over one period of f(t)?'),
        r'What is $\int_{\text{one period}}$ of f(t)?',
      );
    });

    test('converts prose word-order integrals', () {
      expect(
        normalizeLegacyMath('The integral of f1(t)f2(t) from t1 to t2 is zero'),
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

    test('keeps braced exponents inside word-form integrals', () {
      final normalized = normalizeLegacyMath(
        'what is the integral from 0 to T0 of f(t)e^{-jω0t} dt for integer n?',
      );
      expect(
        normalized,
        contains(r'$\int_{0}^{T_{0}} f(t)e^{-j\omega_{0}t} \,dt$'),
      );
      expect(normalized, isNot(contains(r'$}')));
    });

    test('converts bare single-letter integral bodies but not prose', () {
      expect(
        normalizeLegacyMath('The integral of x from 0 to 1 is zero'),
        r'The $\int_{0}^{1} x$ is zero',
      );
      expect(
        normalizeLegacyMath('The integral of f from a to b is zero'),
        r'The $\int_{a}^{b} f$ is zero',
      );
      expect(
        normalizeLegacyMath('The integral of the product is zero'),
        'The integral of the product is zero',
      );
    });

    test('leaves un-delimited LaTeX commands unchanged', () {
      expect(normalizeLegacyMath(r'\sin x'), r'\sin x');
    });

    test('preserves existing LaTeX commands instead of double-escaping', () {
      expect(normalizeLegacyMath(r'y = \sin x'), r'$y = \sin x$');
      expect(
        normalizeLegacyMath(r'A = \cos x + \exp x'),
        r'$A = \cos x + \exp x$',
      );
      expect(normalizeLegacyMath(r'y = \text{sin}'), r'$y = \text{sin}$');
    });

    test(
      'leaves prose with digits/hyphens and unbalanced bracket bodies alone',
      () {
        expect(
          normalizeLegacyMath('The integral of the well-known result is zero'),
          'The integral of the well-known result is zero',
        );
        expect(
          normalizeLegacyMath('The integral of the 2 signals is zero'),
          'The integral of the 2 signals is zero',
        );
        expect(
          normalizeLegacyMath('The integral from 0 to 1 of f(a,b) da is zero'),
          'The integral from 0 to 1 of f(a,b) da is zero',
        );
      },
    );

    test('converts function, symbol and differential notation', () {
      final symbolic = normalizeLegacyMath('F_k = (a_k ± b_k)/2 · √2 ≈ 1');
      expect(symbolic, contains(r'\pm'));
      expect(symbolic, contains(r'\cdot'));
      expect(symbolic, contains(r'\sqrt'));
      expect(symbolic, contains(r'\approx'));
      final functions = normalizeLegacyMath('Sa(ωτ) = sgn(t)');
      expect(functions, contains(r'\mathrm{Sa}'));
      expect(functions, contains(r'\mathrm{sgn}'));
      expect(normalizeLegacyMath('x = [dt]'), contains(r'\,dt'));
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

    test('restores escaped dollars inside math segments', () {
      final segments = parseMathText(r'$a\$b$');
      expect(segments, hasLength(1));
      expect(segments.single.kind, MathSegmentKind.inlineMath);
      expect(segments.single.text, r'a\$b');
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

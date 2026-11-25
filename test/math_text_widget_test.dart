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

  testWidgets('display math fallback keeps double delimiters', (tester) async {
    await pumpMathText(tester, r'$$\frac{1}{2$$');
    expect(tester.takeException(), isNull);
    expect(find.text(r'$$\frac{1}{2$$'), findsOneWidget);
  });
}

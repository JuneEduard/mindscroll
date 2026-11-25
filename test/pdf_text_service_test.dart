import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/services/pdf_picker.dart';
import 'package:mindscroll/services/pdf_text_service.dart';

void main() {
  test('preparePdfText normalizes whitespace', () {
    final result = preparePdfText('  Chapter 1\n\nMobile\tapps  ');
    expect(result.text, 'Chapter 1 Mobile apps');
    expect(result.truncated, isFalse);
  });

  test('preparePdfText truncates at preceding whitespace and reports it', () {
    final raw = '${'a' * 59990} ${'b' * 30}';
    final result = preparePdfText(raw);
    expect(result.text.length, 59990);
    expect(result.text, 'a' * 59990);
    expect(result.truncated, isTrue);
  });

  test('preparePdfText rejects image-only or empty extraction', () {
    expect(() => preparePdfText(' \n\t '), throwsA(isA<PdfTextException>()));
  });

  test(
    'combined PDFs retain filename boundaries, order, and normalization',
    () {
      const first = PickedPdf(name: 'one.pdf', path: '/one.pdf');
      const second = PickedPdf(name: 'two.pdf', path: '/two.pdf');
      final result = prepareCombinedPdfText([
        const PreparedPdfDocument(
          file: first,
          prepared: PreparedPdfText('  Alpha\ntext ', false),
        ),
        const PreparedPdfDocument(
          file: second,
          prepared: PreparedPdfText('Beta\ttext', false),
        ),
      ]);

      expect(result.text, 'File: one.pdf Alpha text File: two.pdf Beta text');
      expect(result.truncated, isFalse);
    },
  );

  test(
    'combined PDFs share the 60,000-character limit and truncation flag',
    () {
      const file = PickedPdf(name: 'long.pdf', path: '/long.pdf');
      final result = prepareCombinedPdfText([
        PreparedPdfDocument(
          file: file,
          prepared: PreparedPdfText('a' * 60000, false),
        ),
      ]);

      expect(result.text.length, lessThanOrEqualTo(60000));
      expect(result.truncated, isTrue);
    },
  );

  test('per-file truncation remains visible after a short combination', () {
    const file = PickedPdf(name: 'part.pdf', path: '/part.pdf');
    final result = prepareCombinedPdfText([
      const PreparedPdfDocument(
        file: file,
        prepared: PreparedPdfText('Short remaining text', true),
      ),
    ]);

    expect(result.text, 'File: part.pdf Short remaining text');
    expect(result.truncated, isTrue);
  });
}

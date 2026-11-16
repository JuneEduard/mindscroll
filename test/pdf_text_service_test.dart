import 'package:flutter_test/flutter_test.dart';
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
}

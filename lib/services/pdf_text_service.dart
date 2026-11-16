import 'package:read_pdf_text/read_pdf_text.dart';

class PreparedPdfText {
  final String text;
  final bool truncated;
  const PreparedPdfText(this.text, this.truncated);
}

class PdfTextException implements Exception {
  final String message;
  const PdfTextException(this.message);
  @override
  String toString() => message;
}

PreparedPdfText preparePdfText(String raw) {
  const limit = 60000;
  final normalized = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (normalized.isEmpty) {
    throw const PdfTextException(
      'No embedded text found. Choose a text-based PDF; scanned PDFs are not supported.',
    );
  }
  if (normalized.length <= limit) return PreparedPdfText(normalized, false);
  final breakAt = normalized.lastIndexOf(' ', limit);
  final end = breakAt > 0 ? breakAt : limit;
  return PreparedPdfText(normalized.substring(0, end).trim(), true);
}

abstract class PdfTextService {
  Future<PreparedPdfText> extract(String path);
}

class ReadPdfTextService implements PdfTextService {
  @override
  Future<PreparedPdfText> extract(String path) async {
    try {
      return preparePdfText(await ReadPdfText.getPDFtext(path));
    } on PdfTextException {
      rethrow;
    } catch (error) {
      throw PdfTextException('Could not read this PDF: $error');
    }
  }
}

import 'package:read_pdf_text/read_pdf_text.dart';

import 'pdf_picker.dart';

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

class PreparedPdfDocument {
  final PickedPdf file;
  final PreparedPdfText prepared;

  const PreparedPdfDocument({required this.file, required this.prepared});
}

PreparedPdfText prepareCombinedPdfText(List<PreparedPdfDocument> documents) {
  final combined = preparePdfText(
    [
      for (final document in documents)
        'File: ${document.file.name}\n${document.prepared.text}',
    ].join('\n\n'),
  );
  return PreparedPdfText(
    combined.text,
    combined.truncated ||
        documents.any((document) => document.prepared.truncated),
  );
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

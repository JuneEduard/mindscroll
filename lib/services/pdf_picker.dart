import 'package:file_picker/file_picker.dart';

class PickedPdf {
  final String name;
  final String path;
  const PickedPdf({required this.name, required this.path});
}

abstract class PdfPicker {
  Future<PickedPdf?> pickPdf();
}

class FilePdfPicker implements PdfPicker {
  @override
  Future<PickedPdf?> pickPdf() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    final file = result?.files.single;
    if (file == null) return null;
    final path = file.path;
    if (path == null) {
      throw const FormatException(
        'The selected PDF has no readable local path',
      );
    }
    return PickedPdf(name: file.name, path: path);
  }
}

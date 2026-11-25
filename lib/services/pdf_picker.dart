import 'package:file_picker/file_picker.dart';

class PickedPdf {
  final String name;
  final String path;
  const PickedPdf({required this.name, required this.path});
}

abstract class PdfPicker {
  Future<List<PickedPdf>> pickPdfs();
}

class FilePdfPicker implements PdfPicker {
  @override
  Future<List<PickedPdf>> pickPdfs() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      allowMultiple: true,
    );
    final files = result?.files ?? <PlatformFile>[];
    return [
      for (final file in files)
        PickedPdf(
          name: file.name,
          path:
              file.path ??
              (throw FormatException(
                '${file.name} has no readable local path',
              )),
        ),
    ];
  }
}

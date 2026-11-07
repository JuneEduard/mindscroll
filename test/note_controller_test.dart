import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/data/library_repository.dart';

void main() {
  test(
    'saveNote stores folder and rich content and returns a stable ID',
    () async {
      final repository = InMemoryLibraryRepository();
      final library = LibraryController(repository: repository);
      await library.load();

      final id = await library.saveNote(
        title: 'Architecture',
        body: 'Plain preview',
        folderId: 'comp4521',
        contentJson: '[{"insert":"Rich text\\n"}]',
      );
      final updatedId = await library.saveNote(
        id: id,
        title: 'Architecture updated',
        body: 'Updated preview',
        folderId: null,
        contentJson: '[{"insert":"Updated\\n"}]',
      );

      expect(id, isNotNull);
      expect(updatedId, id);
      expect(library.notes, hasLength(1));
      expect(library.notes.single.folderId, isNull);
      expect(library.notes.single.contentJson, '[{"insert":"Updated\\n"}]');
      expect(repository.notes.single.title, 'Architecture updated');
    },
  );

  test('deleting a folder preserves its notes as No folder', () async {
    final repository = InMemoryLibraryRepository();
    final library = LibraryController(repository: repository);
    await library.load();
    final id = await library.saveNote(
      title: 'Keep me',
      body: 'Note body',
      folderId: 'comp4521',
    );

    await library.deleteFolder('comp4521');

    expect(library.notes.single.id, id);
    expect(library.notes.single.folderId, isNull);
    expect(repository.notes.single.folderId, isNull);
  });
}

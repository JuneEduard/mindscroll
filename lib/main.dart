import 'package:flutter/material.dart';

import 'controllers/library_controller.dart';
import 'data/sqlite_library_repository.dart';
import 'theme/mindscroll_theme.dart';
import 'views/dashboard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final library = LibraryController(repository: SqliteLibraryRepository());
  await library.load(); // offline-first: DB is ready before the first frame
  runApp(MindScroll(library: library));
}

class MindScroll extends StatelessWidget {
  const MindScroll({super.key, required this.library});

  final LibraryController library;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MindScroll',
      debugShowCheckedModeBanner: false,
      theme: mindScrollDarkTheme,
      home: Dashboard(library: library),
    );
  }
}

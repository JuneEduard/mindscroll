/// A standalone note (not tied to a folder — folder linking is a later
/// feature). Plain-text body; usable as AI question-generation input in a
/// later sprint.
class Note {
  final String id;
  final String title;
  final String body;

  /// Real timestamps (epoch ms in SQLite) — unlike StudySet.lastReviewed,
  /// which is still a display string.
  final DateTime createdAt;
  final DateTime updatedAt;

  const Note({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
  });

  Note copyWith({
    String? id,
    String? title,
    String? body,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

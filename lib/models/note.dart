class Note {
  final String id;
  final String title;
  final String body;
  final String? folderId;
  final String? contentJson;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Note({
    required this.id,
    required this.title,
    required this.body,
    this.folderId,
    this.contentJson,
    required this.createdAt,
    required this.updatedAt,
  });

  static const _unset = Object();

  Note copyWith({
    String? id,
    String? title,
    String? body,
    Object? folderId = _unset,
    String? contentJson,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      folderId: identical(folderId, _unset)
          ? this.folderId
          : folderId as String?,
      contentJson: contentJson ?? this.contentJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

enum AttachmentType {
  pdf,
  image;

  String get dbValue => this == AttachmentType.pdf ? 'pdf' : 'image';

  static AttachmentType fromDbValue(String? raw) {
    return (raw ?? '').toLowerCase() == 'image'
        ? AttachmentType.image
        : AttachmentType.pdf;
  }
}

class NoteAttachment {
  const NoteAttachment({
    required this.id,
    required this.noteId,
    required this.fileName,
    required this.fileType,
    required this.mimeType,
    required this.fileSize,
    required this.storagePath,
    required this.createdAt,
    this.signedUrl,
    this.localBytesBase64,
  });

  final String id;
  final String noteId;
  final String fileName;
  final AttachmentType fileType;
  final String mimeType;
  final int fileSize;
  final String storagePath;
  final String? signedUrl;
  final String? localBytesBase64;
  final DateTime createdAt;

  String get formattedSize {
    if (fileSize < 1024) return '$fileSize B';
    if (fileSize < 1024 * 1024) {
      return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    }
    return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  NoteAttachment copyWith({
    String? id,
    String? noteId,
    String? fileName,
    AttachmentType? fileType,
    String? mimeType,
    int? fileSize,
    String? storagePath,
    String? signedUrl,
    String? localBytesBase64,
    DateTime? createdAt,
  }) {
    return NoteAttachment(
      id: id ?? this.id,
      noteId: noteId ?? this.noteId,
      fileName: fileName ?? this.fileName,
      fileType: fileType ?? this.fileType,
      mimeType: mimeType ?? this.mimeType,
      fileSize: fileSize ?? this.fileSize,
      storagePath: storagePath ?? this.storagePath,
      signedUrl: signedUrl ?? this.signedUrl,
      localBytesBase64: localBytesBase64 ?? this.localBytesBase64,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory NoteAttachment.fromJson(Map<String, dynamic> json) {
    return NoteAttachment(
      id: json['id'] as String,
      noteId: json['note_id'] as String,
      fileName: (json['file_name'] as String?) ?? 'dosya',
      fileType: AttachmentType.fromDbValue(json['file_type'] as String?),
      mimeType: (json['mime_type'] as String?) ?? 'application/octet-stream',
      fileSize: (json['file_size'] as num?)?.toInt() ?? 0,
      storagePath: (json['storage_path'] as String?) ?? '',
      signedUrl: json['signed_url'] as String?,
      localBytesBase64: json['local_bytes_base64'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String).toLocal()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson({
    String? userId,
    bool includeLocalOnly = false,
  }) {
    final map = <String, dynamic>{
      'id': id,
      'note_id': noteId,
      'file_name': fileName,
      'file_type': fileType.dbValue,
      'mime_type': mimeType,
      'file_size': fileSize,
      'storage_path': storagePath,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
    if (userId != null) {
      map['user_id'] = userId;
    }
    if (includeLocalOnly && localBytesBase64 != null) {
      map['local_bytes_base64'] = localBytesBase64;
    }
    return map;
  }
}

class CourseNote {
  const CourseNote({
    required this.id,
    required this.courseId,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.isPinned = false,
    this.attachments = const <NoteAttachment>[],
  });

  final String id;
  final String courseId;
  final String title;
  final String content;
  final bool isPinned;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<NoteAttachment> attachments;

  int get pdfCount =>
      attachments.where((a) => a.fileType == AttachmentType.pdf).length;

  int get imageCount =>
      attachments.where((a) => a.fileType == AttachmentType.image).length;

  CourseNote copyWith({
    String? id,
    String? courseId,
    String? title,
    String? content,
    bool? isPinned,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<NoteAttachment>? attachments,
  }) {
    return CourseNote(
      id: id ?? this.id,
      courseId: courseId ?? this.courseId,
      title: title ?? this.title,
      content: content ?? this.content,
      isPinned: isPinned ?? this.isPinned,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      attachments: attachments ?? this.attachments,
    );
  }

  factory CourseNote.fromJson(
    Map<String, dynamic> json, {
    List<NoteAttachment>? attachments,
  }) {
    List<NoteAttachment> parsedAttachments = attachments ?? const [];
    if (attachments == null && json['attachments'] is List) {
      parsedAttachments = (json['attachments'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(NoteAttachment.fromJson)
          .toList();
    }
    final created = json['created_at'] != null
        ? DateTime.parse(json['created_at'] as String).toLocal()
        : DateTime.now();
    final updated = json['updated_at'] != null
        ? DateTime.parse(json['updated_at'] as String).toLocal()
        : created;
    return CourseNote(
      id: json['id'] as String,
      courseId: json['course_id'] as String,
      title: (json['title'] as String?) ?? 'Adsız Not',
      content: (json['content'] as String?) ?? '',
      isPinned: (json['is_pinned'] as bool?) ?? false,
      createdAt: created,
      updatedAt: updated,
      attachments: parsedAttachments,
    );
  }

  Map<String, dynamic> toJson({
    String? userId,
    bool includeLocalAttachments = false,
  }) {
    final map = <String, dynamic>{
      'id': id,
      'course_id': courseId,
      'title': title,
      'content': content,
      'is_pinned': isPinned,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
    if (userId != null) {
      map['user_id'] = userId;
    }
    if (includeLocalAttachments) {
      map['attachments'] =
          attachments.map((a) => a.toJson(includeLocalOnly: true)).toList();
    }
    return map;
  }
}

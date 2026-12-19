class NoteModel {
  final int id;
  final int? workspaceId;
  final String title;
  final String contentHtml;
  final String plainText;
  final String fontFamily;
  final int fontSize;
  final String? colorTag;
  final bool isPinned;
  final bool isLocked;
  final int sortOrder;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const NoteModel({
    required this.id,
    this.workspaceId,
    required this.title,
    required this.contentHtml,
    required this.plainText,
    this.fontFamily = 'Inter',
    this.fontSize = 15,
    this.colorTag,
    this.isPinned = false,
    this.isLocked = false,
    this.sortOrder = 0,
    this.createdAt,
    this.updatedAt,
  });

  factory NoteModel.fromJson(Map<String, dynamic> json) {
    return NoteModel(
      id: (json['id'] as num).toInt(),
      workspaceId: (json['workspaceId'] as num?)?.toInt(),
      title: json['title']?.toString() ?? '',
      contentHtml: json['contentHtml']?.toString() ?? '',
      plainText: json['plainText']?.toString() ?? '',
      fontFamily: json['fontFamily']?.toString() ?? 'Inter',
      fontSize: ((json['fontSize'] as num?)?.toInt() ?? 15).clamp(10, 36),
      colorTag: json['colorTag']?.toString(),
      isPinned: json['isPinned'] == true || json['ghim'] == true,
      isLocked: json['isLocked'] == true || json['khoaRiengTu'] == true,
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }

  NoteModel copyWith({
    int? id,
    int? workspaceId,
    bool clearWorkspace = false,
    String? title,
    String? contentHtml,
    String? plainText,
    String? fontFamily,
    int? fontSize,
    String? colorTag,
    bool clearColorTag = false,
    bool? isPinned,
    bool? isLocked,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return NoteModel(
      id: id ?? this.id,
      workspaceId: clearWorkspace ? null : (workspaceId ?? this.workspaceId),
      title: title ?? this.title,
      contentHtml: contentHtml ?? this.contentHtml,
      plainText: plainText ?? this.plainText,
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      colorTag: clearColorTag ? null : (colorTag ?? this.colorTag),
      isPinned: isPinned ?? this.isPinned,
      isLocked: isLocked ?? this.isLocked,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class NoteUpsertRequest {
  final int? workspaceId;
  final bool? clearWorkspace;
  final String? title;
  final String? contentHtml;
  final String? fontFamily;
  final int? fontSize;
  final String? colorTag;
  final bool? clearColorTag;
  final bool? isPinned;
  final bool? isLocked;
  final int? sortOrder;

  const NoteUpsertRequest({
    this.workspaceId,
    this.clearWorkspace,
    this.title,
    this.contentHtml,
    this.fontFamily,
    this.fontSize,
    this.colorTag,
    this.clearColorTag,
    this.isPinned,
    this.isLocked,
    this.sortOrder,
  });

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    if (workspaceId != null) map['workspaceId'] = workspaceId;
    if (clearWorkspace != null) map['clearWorkspace'] = clearWorkspace;
    if (title != null) map['title'] = title;
    if (contentHtml != null) map['contentHtml'] = contentHtml;
    if (fontFamily != null) map['fontFamily'] = fontFamily;
    if (fontSize != null) map['fontSize'] = fontSize;
    if (colorTag != null) map['colorTag'] = colorTag;
    if (clearColorTag != null) map['clearColorTag'] = clearColorTag;
    if (isPinned != null) map['isPinned'] = isPinned;
    if (isLocked != null) map['isLocked'] = isLocked;
    if (sortOrder != null) map['sortOrder'] = sortOrder;
    return map;
  }
}

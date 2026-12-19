class MediaHistoryItem {
  final int id;
  final int userId;
  final String mediaType; // AVATAR, BACKGROUND_IMAGE, BACKGROUND_VIDEO
  final String url;
  final String? fileName;
  final int? fileSize;
  final String? createdAt;

  MediaHistoryItem({
    required this.id,
    required this.userId,
    required this.mediaType,
    required this.url,
    this.fileName,
    this.fileSize,
    this.createdAt,
  });

  factory MediaHistoryItem.fromJson(Map<String, dynamic> json) {
    return MediaHistoryItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      userId: (json['userId'] as num?)?.toInt() ?? 0,
      mediaType: json['mediaType']?.toString() ?? 'BACKGROUND_IMAGE',
      url: json['url']?.toString() ?? json['mediaUrl']?.toString() ?? '',
      fileName: json['fileName']?.toString(),
      fileSize: (json['fileSize'] as num?)?.toInt(),
      createdAt: json['createdAt']?.toString(),
    );
  }
}

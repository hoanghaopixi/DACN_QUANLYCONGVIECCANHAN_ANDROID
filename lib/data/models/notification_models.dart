class NotificationModel {
  final int? id;
  final int? userId;
  final int? taskId;
  final String title;
  final String? message;
  final String type; // reminder, ai, alert, success
  final bool isRead;
  final bool isDeleted;
  final String? createdAt;

  NotificationModel({
    this.id,
    this.userId,
    this.taskId,
    required this.title,
    this.message,
    this.type = 'reminder',
    this.isRead = false,
    this.isDeleted = false,
    this.createdAt,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: (json['id'] as num?)?.toInt(),
      userId: (json['userId'] as num?)?.toInt(),
      taskId: (json['taskId'] as num?)?.toInt(),
      title: json['title']?.toString() ?? '',
      message: json['message']?.toString(),
      type: json['type']?.toString() ?? 'reminder',
      isRead: json['isRead'] as bool? ?? false,
      isDeleted: json['isDeleted'] as bool? ?? false,
      createdAt: json['createdAt']?.toString(),
    );
  }

  NotificationModel copyWith({bool? isRead, bool? isDeleted}) =>
      NotificationModel(
        id: id,
        userId: userId,
        taskId: taskId,
        title: title,
        message: message,
        type: type,
        isRead: isRead ?? this.isRead,
        isDeleted: isDeleted ?? this.isDeleted,
        createdAt: createdAt,
      );
}

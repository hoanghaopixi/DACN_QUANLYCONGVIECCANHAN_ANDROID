import '../../core/utils/date_time_utils.dart';

class TaskModel {
  final int? id;
  final int? userId;
  final int? workspaceId;
  final int? categoryId;
  final String? categoryType;
  final String title;
  final String? description;
  final String? note;
  final String priority; // LOW, MEDIUM, HIGH, URGENT
  final String status; // TODO, IN_PROGRESS, COMPLETED, CANCELLED, OVERDUE
  final String eisenhowerQuadrant; // DO_FIRST, SCHEDULE, DELEGATE, DONT_DO
  final String? startTime;
  final String? endTime;
  final int? estimatedDurationMinutes;
  final int? actualDurationMinutes;
  final bool isRecurring;
  final String? recurrenceRule; // DAILY, WEEKDAYS, WEEKLY, MONTHLY
  final int streakCount;
  final String? colorCode;
  final bool isAutoScheduled;
  final String? subtext;
  final int subtasksCount;
  final int completedSubtasksCount;
  final bool isLocked;
  final String? locationName;
  final double? latitude;
  final double? longitude;
  final String? mapUrl;
  final bool enableNearbySuggestion;
  final bool isShared;
  final String? sharePermission; // OWNER, EDITOR, VIEWER
  final String? sharedByName;
  final String? sharedByEmail;
  final String? shareCode;
  final int participantCount;

  const TaskModel({
    this.id,
    this.userId,
    this.workspaceId,
    this.categoryId,
    this.categoryType,
    required this.title,
    this.description,
    this.note,
    this.priority = 'MEDIUM',
    this.status = 'TODO',
    this.eisenhowerQuadrant = 'SCHEDULE',
    this.startTime,
    this.endTime,
    this.estimatedDurationMinutes,
    this.actualDurationMinutes,
    this.isRecurring = false,
    this.recurrenceRule,
    this.streakCount = 0,
    this.colorCode,
    this.isAutoScheduled = false,
    this.subtext,
    this.subtasksCount = 0,
    this.completedSubtasksCount = 0,
    this.isLocked = false,
    this.locationName,
    this.latitude,
    this.longitude,
    this.mapUrl,
    this.enableNearbySuggestion = false,
    this.isShared = false,
    this.sharePermission,
    this.sharedByName,
    this.sharedByEmail,
    this.shareCode,
    this.participantCount = 0,
  });

  factory TaskModel.fromJson(Map<String, dynamic> json) {
    return TaskModel(
      id: (json['id'] as num?)?.toInt(),
      userId: (json['userId'] as num?)?.toInt(),
      workspaceId: (json['workspaceId'] as num?)?.toInt(),
      categoryId: (json['categoryId'] as num?)?.toInt(),
      categoryType: json['categoryType']?.toString(),
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString(),
      note: json['note']?.toString(),
      priority: json['priority']?.toString() ?? 'MEDIUM',
      status: json['status']?.toString() ?? 'TODO',
      eisenhowerQuadrant: json['eisenhowerQuadrant']?.toString() ?? 'SCHEDULE',
      startTime: json['startTime']?.toString(),
      endTime: json['endTime']?.toString(),
      estimatedDurationMinutes:
          (json['estimatedDurationMinutes'] as num?)?.toInt(),
      actualDurationMinutes: (json['actualDurationMinutes'] as num?)?.toInt(),
      isRecurring: json['isRecurring'] as bool? ?? false,
      recurrenceRule: json['recurrenceRule']?.toString(),
      streakCount: (json['streakCount'] as num?)?.toInt() ?? 0,
      colorCode: json['colorCode']?.toString(),
      isAutoScheduled: json['isAutoScheduled'] as bool? ?? false,
      subtext: json['subtext']?.toString(),
      subtasksCount: (json['subtasksCount'] as num?)?.toInt() ?? 0,
      completedSubtasksCount:
          (json['completedSubtasksCount'] as num?)?.toInt() ?? 0,
      isLocked: json['isLocked'] as bool? ?? false,
      locationName: json['locationName']?.toString(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      mapUrl: json['mapUrl']?.toString(),
      enableNearbySuggestion: json['enableNearbySuggestion'] as bool? ?? false,
      isShared: json['isShared'] as bool? ?? false,
      sharePermission: json['sharePermission']?.toString(),
      sharedByName: json['sharedByName']?.toString(),
      sharedByEmail: json['sharedByEmail']?.toString(),
      shareCode: json['shareCode']?.toString(),
      participantCount: (json['participantCount'] as num?)?.toInt() ?? 0,
    );
  }

  bool get isReadOnlyShared =>
      isShared && (sharePermission?.toUpperCase() == 'VIEWER');

  Map<String, dynamic> toJson() {
    final effectiveNote = note ?? description;
    final normalizedStart = DateTimeUtils.formatOffsetDateTime(startTime);
    final normalizedEnd = DateTimeUtils.formatOffsetDateTime(endTime);
    return {
      if (id != null) 'id': id,
      if (userId != null) 'userId': userId,
      if (!isShared && workspaceId != null) 'workspaceId': workspaceId,
      if (!isShared && categoryId != null) 'categoryId': categoryId,
      if (categoryType != null) 'categoryType': categoryType,
      'title': title,
      'description': effectiveNote,
      'note': effectiveNote,
      'priority': priority,
      'status': status,
      'eisenhowerQuadrant': eisenhowerQuadrant,
      'startTime': ?normalizedStart,
      'endTime': ?normalizedEnd,
      if (estimatedDurationMinutes != null)
        'estimatedDurationMinutes': estimatedDurationMinutes,
      if (actualDurationMinutes != null)
        'actualDurationMinutes': actualDurationMinutes,
      'isRecurring': isRecurring,
      if (recurrenceRule != null) 'recurrenceRule': recurrenceRule,
      if (colorCode != null) 'colorCode': colorCode,
      'isAutoScheduled': isAutoScheduled,
      if (!isShared) 'isLocked': isLocked,
      if (locationName != null) 'locationName': locationName,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (mapUrl != null) 'mapUrl': mapUrl,
      'enableNearbySuggestion': enableNearbySuggestion,
    };
  }

  TaskModel copyWith({
    int? id,
    int? userId,
    int? workspaceId,
    int? categoryId,
    String? categoryType,
    String? title,
    String? description,
    String? note,
    String? priority,
    String? status,
    String? eisenhowerQuadrant,
    String? startTime,
    String? endTime,
    int? estimatedDurationMinutes,
    int? actualDurationMinutes,
    bool? isRecurring,
    String? recurrenceRule,
    int? streakCount,
    String? colorCode,
    bool? isAutoScheduled,
    String? subtext,
    int? subtasksCount,
    int? completedSubtasksCount,
    bool? isLocked,
    String? locationName,
    double? latitude,
    double? longitude,
    String? mapUrl,
    bool? enableNearbySuggestion,
    bool? isShared,
    String? sharePermission,
    String? sharedByName,
    String? sharedByEmail,
    String? shareCode,
    int? participantCount,
  }) {
    return TaskModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      workspaceId: workspaceId ?? this.workspaceId,
      categoryId: categoryId ?? this.categoryId,
      categoryType: categoryType ?? this.categoryType,
      title: title ?? this.title,
      description: description ?? this.description,
      note: note ?? this.note,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      eisenhowerQuadrant: eisenhowerQuadrant ?? this.eisenhowerQuadrant,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      estimatedDurationMinutes:
          estimatedDurationMinutes ?? this.estimatedDurationMinutes,
      actualDurationMinutes:
          actualDurationMinutes ?? this.actualDurationMinutes,
      isRecurring: isRecurring ?? this.isRecurring,
      recurrenceRule: recurrenceRule ?? this.recurrenceRule,
      streakCount: streakCount ?? this.streakCount,
      colorCode: colorCode ?? this.colorCode,
      isAutoScheduled: isAutoScheduled ?? this.isAutoScheduled,
      subtext: subtext ?? this.subtext,
      subtasksCount: subtasksCount ?? this.subtasksCount,
      completedSubtasksCount:
          completedSubtasksCount ?? this.completedSubtasksCount,
      isLocked: isLocked ?? this.isLocked,
      locationName: locationName ?? this.locationName,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      mapUrl: mapUrl ?? this.mapUrl,
      enableNearbySuggestion:
          enableNearbySuggestion ?? this.enableNearbySuggestion,
      isShared: isShared ?? this.isShared,
      sharePermission: sharePermission ?? this.sharePermission,
      sharedByName: sharedByName ?? this.sharedByName,
      sharedByEmail: sharedByEmail ?? this.sharedByEmail,
      shareCode: shareCode ?? this.shareCode,
      participantCount: participantCount ?? this.participantCount,
    );
  }
}

class SubtaskModel {
  final int? id;
  final int? taskId;
  final String title;
  final bool isCompleted;
  final int? durationMinutes;
  final int orderIndex;

  SubtaskModel({
    this.id,
    this.taskId,
    required this.title,
    this.isCompleted = false,
    this.durationMinutes,
    this.orderIndex = 0,
  });

  factory SubtaskModel.fromJson(Map<String, dynamic> json) {
    return SubtaskModel(
      id: (json['id'] as num?)?.toInt(),
      taskId: (json['taskId'] as num?)?.toInt(),
      title: json['title']?.toString() ?? '',
      isCompleted: json['isCompleted'] as bool? ?? false,
      durationMinutes: (json['durationMinutes'] as num?)?.toInt(),
      orderIndex: (json['orderIndex'] as num?)?.toInt() ?? 0,
    );
  }

  /// Chỉ các subtask có `id > 0` mới thực sự đã lưu trên server.
  /// (Backend `/ai/breakdown` trả về `id` âm làm mã tạm cho preview trước khi lưu.)
  bool get isPersisted => id != null && id! > 0;

  Map<String, dynamic> toJson() => {
        if (id != null && id! > 0) 'id': id,
        if (taskId != null && taskId! > 0) 'taskId': taskId,
        'title': title,
        'isCompleted': isCompleted,
        if (durationMinutes != null) 'durationMinutes': durationMinutes,
        'orderIndex': orderIndex,
      };

  Map<String, dynamic> toCreateJson() => {
        'title': title,
        'isCompleted': isCompleted,
        if (durationMinutes != null) 'durationMinutes': durationMinutes,
        'orderIndex': orderIndex,
      };

  SubtaskModel copyWith({
    int? id,
    bool clearId = false,
    int? taskId,
    bool clearTaskId = false,
    bool? isCompleted,
    String? title,
    int? durationMinutes,
    int? orderIndex,
  }) =>
      SubtaskModel(
        id: clearId ? null : (id ?? this.id),
        taskId: clearTaskId ? null : (taskId ?? this.taskId),
        title: title ?? this.title,
        isCompleted: isCompleted ?? this.isCompleted,
        durationMinutes: durationMinutes ?? this.durationMinutes,
        orderIndex: orderIndex ?? this.orderIndex,
      );
}

class HabitLogModel {
  final int? id;
  final int? userId;
  final int taskId;
  final String? taskTitle;
  final String? checkInDate;
  final String status;
  final String? note;
  final String? createdAt;

  HabitLogModel({
    this.id,
    this.userId,
    required this.taskId,
    this.taskTitle,
    this.checkInDate,
    this.status = 'COMPLETED',
    this.note,
    this.createdAt,
  });

  factory HabitLogModel.fromJson(Map<String, dynamic> json) {
    return HabitLogModel(
      id: (json['id'] as num?)?.toInt(),
      userId: (json['userId'] as num?)?.toInt(),
      taskId: (json['taskId'] as num?)?.toInt() ?? 0,
      taskTitle: json['taskTitle']?.toString(),
      checkInDate: json['checkInDate']?.toString(),
      status: json['status']?.toString() ?? 'COMPLETED',
      note: json['note']?.toString(),
      createdAt: json['createdAt']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'taskId': taskId,
        if (checkInDate != null) 'checkInDate': checkInDate,
        'status': status,
        if (note != null) 'note': note,
      };
}

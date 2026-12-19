class ScheduleParticipant {
  final int shareId;
  final int userId;
  final String fullName;
  final String? email;
  final String? avatarUrl;
  final String permission; // VIEWER | EDITOR
  final String status; // PENDING | ACCEPTED | DECLINED
  final String? message;
  final bool isOwner;
  final String? createdAt;
  final String? updatedAt;

  ScheduleParticipant({
    required this.shareId,
    required this.userId,
    required this.fullName,
    this.email,
    this.avatarUrl,
    required this.permission,
    required this.status,
    this.message,
    required this.isOwner,
    this.createdAt,
    this.updatedAt,
  });

  factory ScheduleParticipant.fromJson(Map<String, dynamic> json) {
    return ScheduleParticipant(
      shareId: (json['shareId'] as num?)?.toInt() ?? 0,
      userId: (json['userId'] as num?)?.toInt() ?? 0,
      fullName: json['fullName']?.toString() ?? 'Người dùng',
      email: json['email']?.toString(),
      avatarUrl: json['avatarUrl']?.toString(),
      permission: json['permission']?.toString() ?? 'VIEWER',
      status: json['status']?.toString() ?? 'PENDING',
      message: json['message']?.toString(),
      isOwner: (json['isOwner'] as bool?) ??
          (json['owner'] as bool?) ??
          false,
      createdAt: json['createdAt']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
    );
  }
}

class TaskShareDetails {
  final int taskId;
  final String taskTitle;
  final int ownerId;
  final String ownerName;
  final String? ownerEmail;
  final String? ownerAvatarUrl;
  final String? shareCode;
  final String shareLinkPermission;
  final bool canManage;
  final String myPermission; // OWNER | EDITOR | VIEWER | NONE
  final List<ScheduleParticipant> participants;

  TaskShareDetails({
    required this.taskId,
    required this.taskTitle,
    required this.ownerId,
    required this.ownerName,
    this.ownerEmail,
    this.ownerAvatarUrl,
    this.shareCode,
    required this.shareLinkPermission,
    required this.canManage,
    required this.myPermission,
    required this.participants,
  });

  factory TaskShareDetails.fromJson(Map<String, dynamic> json) {
    final raw = json['participants'];
    return TaskShareDetails(
      taskId: (json['taskId'] as num?)?.toInt() ?? 0,
      taskTitle: json['taskTitle']?.toString() ?? '',
      ownerId: (json['ownerId'] as num?)?.toInt() ?? 0,
      ownerName: json['ownerName']?.toString() ?? '',
      ownerEmail: json['ownerEmail']?.toString(),
      ownerAvatarUrl: json['ownerAvatarUrl']?.toString(),
      shareCode: json['shareCode']?.toString(),
      shareLinkPermission:
          json['shareLinkPermission']?.toString() ?? 'VIEWER',
      canManage: json['canManage'] as bool? ?? false,
      myPermission: json['myPermission']?.toString() ?? 'NONE',
      participants: raw is List
          ? raw
              .whereType<Map>()
              .map((e) =>
                  ScheduleParticipant.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class ScheduleShareLinkPreview {
  final String shareCode;
  final int taskId;
  final String taskTitle;
  final String? description;
  final String? startTime;
  final String? endTime;
  final String? deadline;
  final String? priority;
  final String? status;
  final String? locationName;
  final String ownerName;
  final String? ownerEmail;
  final String? ownerAvatarUrl;
  final String shareLinkPermission;
  final int participantCount;
  final bool alreadyJoined;
  final bool isOwner;
  final String? myStatus;
  final String? myPermission;

  ScheduleShareLinkPreview({
    required this.shareCode,
    required this.taskId,
    required this.taskTitle,
    this.description,
    this.startTime,
    this.endTime,
    this.deadline,
    this.priority,
    this.status,
    this.locationName,
    required this.ownerName,
    this.ownerEmail,
    this.ownerAvatarUrl,
    required this.shareLinkPermission,
    required this.participantCount,
    required this.alreadyJoined,
    required this.isOwner,
    this.myStatus,
    this.myPermission,
  });

  factory ScheduleShareLinkPreview.fromJson(Map<String, dynamic> json) {
    return ScheduleShareLinkPreview(
      shareCode: json['shareCode']?.toString() ?? '',
      taskId: (json['taskId'] as num?)?.toInt() ?? 0,
      taskTitle: json['taskTitle']?.toString() ?? '',
      description: json['description']?.toString(),
      startTime: json['startTime']?.toString(),
      endTime: json['endTime']?.toString(),
      deadline: json['deadline']?.toString(),
      priority: json['priority']?.toString(),
      status: json['status']?.toString(),
      locationName: json['locationName']?.toString(),
      ownerName: json['ownerName']?.toString() ?? '',
      ownerEmail: json['ownerEmail']?.toString(),
      ownerAvatarUrl: json['ownerAvatarUrl']?.toString(),
      shareLinkPermission:
          json['shareLinkPermission']?.toString() ?? 'VIEWER',
      participantCount: (json['participantCount'] as num?)?.toInt() ?? 0,
      alreadyJoined: json['alreadyJoined'] as bool? ?? false,
      isOwner: (json['isOwner'] as bool?) ?? (json['owner'] as bool?) ?? false,
      myStatus: json['myStatus']?.toString(),
      myPermission: json['myPermission']?.toString(),
    );
  }
}

class ScheduleInvitationItem {
  final int shareId;
  final int taskId;
  final String taskTitle;
  final String? description;
  final String? startTime;
  final String? endTime;
  final String? deadline;
  final String? priority;
  final String status; // PENDING | ACCEPTED | DECLINED
  final String permission; // VIEWER | EDITOR
  final String? message;
  final String? locationName;
  final int inviterId;
  final String inviterName;
  final String? inviterEmail;
  final String? inviterAvatarUrl;
  final String? createdAt;
  final String? updatedAt;

  ScheduleInvitationItem({
    required this.shareId,
    required this.taskId,
    required this.taskTitle,
    this.description,
    this.startTime,
    this.endTime,
    this.deadline,
    this.priority,
    required this.status,
    required this.permission,
    this.message,
    this.locationName,
    required this.inviterId,
    required this.inviterName,
    this.inviterEmail,
    this.inviterAvatarUrl,
    this.createdAt,
    this.updatedAt,
  });

  factory ScheduleInvitationItem.fromJson(Map<String, dynamic> json) {
    return ScheduleInvitationItem(
      shareId: (json['shareId'] as num?)?.toInt() ?? 0,
      taskId: (json['taskId'] as num?)?.toInt() ?? 0,
      taskTitle: json['taskTitle']?.toString() ?? '',
      description: json['description']?.toString(),
      startTime: json['startTime']?.toString(),
      endTime: json['endTime']?.toString(),
      deadline: json['deadline']?.toString(),
      priority: json['priority']?.toString(),
      status: json['status']?.toString() ?? 'PENDING',
      permission: json['permission']?.toString() ?? 'VIEWER',
      message: json['message']?.toString(),
      locationName: json['locationName']?.toString(),
      inviterId: (json['inviterId'] as num?)?.toInt() ?? 0,
      inviterName: json['inviterName']?.toString() ?? '',
      inviterEmail: json['inviterEmail']?.toString(),
      inviterAvatarUrl: json['inviterAvatarUrl']?.toString(),
      createdAt: json['createdAt']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
    );
  }
}

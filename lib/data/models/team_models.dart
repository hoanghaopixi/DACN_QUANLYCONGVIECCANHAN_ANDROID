class TeamMemberInfo {
  final int userId;
  final String fullName;
  final String email;
  final String? avatarUrl;
  final String role; // OWNER, ADMIN, MEMBER
  final String? joinedAt;

  TeamMemberInfo({
    required this.userId,
    required this.fullName,
    required this.email,
    this.avatarUrl,
    required this.role,
    this.joinedAt,
  });

  factory TeamMemberInfo.fromJson(Map<String, dynamic> json) {
    return TeamMemberInfo(
      userId: (json['userId'] as num?)?.toInt() ?? 0,
      fullName: json['fullName']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      avatarUrl: json['avatarUrl']?.toString(),
      role: json['role']?.toString() ?? 'MEMBER',
      joinedAt: json['joinedAt']?.toString(),
    );
  }
}

class TeamWorkspaceSummary {
  final int id;
  final int ownerId;
  final String name;
  final String projectKey;
  final String? description;
  final String? iconName;
  final String myRole;
  final int memberCount;
  final int totalIssues;
  final int doneIssues;
  final List<TeamMemberInfo> members;
  final String? inviteCode;
  final String? inviteDefaultRole;
  final bool aiAllowed;
  final String? createdAt;

  TeamWorkspaceSummary({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.projectKey,
    this.description,
    this.iconName,
    required this.myRole,
    required this.memberCount,
    required this.totalIssues,
    required this.doneIssues,
    required this.members,
    this.inviteCode,
    this.inviteDefaultRole,
    this.aiAllowed = true,
    this.createdAt,
  });

  factory TeamWorkspaceSummary.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'];
    return TeamWorkspaceSummary(
      id: (json['id'] as num?)?.toInt() ?? 0,
      ownerId: (json['ownerId'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      projectKey: json['projectKey']?.toString() ?? 'TEAM',
      description: json['description']?.toString(),
      iconName: json['iconName']?.toString(),
      myRole: json['myRole']?.toString() ?? 'MEMBER',
      memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
      totalIssues: (json['totalIssues'] as num?)?.toInt() ?? 0,
      doneIssues: (json['doneIssues'] as num?)?.toInt() ?? 0,
      members: rawMembers is List
          ? rawMembers
              .whereType<Map>()
              .map((e) => TeamMemberInfo.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      inviteCode: json['inviteCode']?.toString(),
      inviteDefaultRole: json['inviteDefaultRole']?.toString(),
      aiAllowed: json['aiAllowed'] as bool? ?? true,
      createdAt: json['createdAt']?.toString(),
    );
  }
}

class TeamJoinPreview {
  final int workspaceId;
  final String name;
  final String projectKey;
  final String? description;
  final String? iconName;
  final int memberCount;
  final String inviteDefaultRole;
  final bool alreadyMember;
  final String? ownerName;

  TeamJoinPreview({
    required this.workspaceId,
    required this.name,
    required this.projectKey,
    this.description,
    this.iconName,
    required this.memberCount,
    required this.inviteDefaultRole,
    required this.alreadyMember,
    this.ownerName,
  });

  factory TeamJoinPreview.fromJson(Map<String, dynamic> json) {
    return TeamJoinPreview(
      workspaceId: (json['workspaceId'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      projectKey: json['projectKey']?.toString() ?? '',
      description: json['description']?.toString(),
      iconName: json['iconName']?.toString(),
      memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
      inviteDefaultRole: json['inviteDefaultRole']?.toString() ?? 'MEMBER',
      alreadyMember: json['alreadyMember'] as bool? ?? false,
      ownerName: json['ownerName']?.toString(),
    );
  }
}

class TeamIssueItem {
  final int id;
  final int workspaceId;
  final String issueKey;
  final String issueType; // TASK, STORY, BUG, MEETING
  final String title;
  final String? description;
  final String boardStatus; // BACKLOG, TODO, IN_PROGRESS, IN_REVIEW, DONE
  final String priority; // LOW, MEDIUM, HIGH, URGENT
  final int? storyPoints;
  final int? assigneeId;
  final String? assigneeName;
  final String? assigneeEmail;
  final String? assigneeAvatarUrl;
  final int? reporterId;
  final String? reporterName;
  final String? startTime;
  final String? endTime;
  final String? dueDate;
  final int subtasksCount;
  final int completedSubtasksCount;
  final int commentCount;
  final String? createdAt;
  final String? updatedAt;

  TeamIssueItem({
    required this.id,
    required this.workspaceId,
    required this.issueKey,
    required this.issueType,
    required this.title,
    this.description,
    required this.boardStatus,
    required this.priority,
    this.storyPoints,
    this.assigneeId,
    this.assigneeName,
    this.assigneeEmail,
    this.assigneeAvatarUrl,
    this.reporterId,
    this.reporterName,
    this.startTime,
    this.endTime,
    this.dueDate,
    this.subtasksCount = 0,
    this.completedSubtasksCount = 0,
    this.commentCount = 0,
    this.createdAt,
    this.updatedAt,
  });

  factory TeamIssueItem.fromJson(Map<String, dynamic> json) {
    return TeamIssueItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      workspaceId: (json['workspaceId'] as num?)?.toInt() ?? 0,
      issueKey: json['issueKey']?.toString() ?? '',
      issueType: json['issueType']?.toString() ?? 'TASK',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString(),
      boardStatus: json['boardStatus']?.toString() ?? 'TODO',
      priority: json['priority']?.toString() ?? 'MEDIUM',
      storyPoints: (json['storyPoints'] as num?)?.toInt(),
      assigneeId: (json['assigneeId'] as num?)?.toInt(),
      assigneeName: json['assigneeName']?.toString(),
      assigneeEmail: json['assigneeEmail']?.toString(),
      assigneeAvatarUrl: json['assigneeAvatarUrl']?.toString(),
      reporterId: (json['reporterId'] as num?)?.toInt(),
      reporterName: json['reporterName']?.toString(),
      startTime: json['startTime']?.toString(),
      endTime: json['endTime']?.toString(),
      dueDate: json['dueDate']?.toString(),
      subtasksCount: (json['subtasksCount'] as num?)?.toInt() ?? 0,
      completedSubtasksCount:
          (json['completedSubtasksCount'] as num?)?.toInt() ?? 0,
      commentCount: (json['commentCount'] as num?)?.toInt() ?? 0,
      createdAt: json['createdAt']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
    );
  }
}

class TeamCommentItem {
  final int id;
  final int taskId;
  final int userId;
  final String authorName;
  final String? authorEmail;
  final String? authorAvatarUrl;
  final String content;
  final String? createdAt;

  TeamCommentItem({
    required this.id,
    required this.taskId,
    required this.userId,
    required this.authorName,
    this.authorEmail,
    this.authorAvatarUrl,
    required this.content,
    this.createdAt,
  });

  factory TeamCommentItem.fromJson(Map<String, dynamic> json) {
    return TeamCommentItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      taskId: (json['taskId'] as num?)?.toInt() ?? 0,
      userId: (json['userId'] as num?)?.toInt() ?? 0,
      authorName: json['authorName']?.toString() ?? 'Thành viên',
      authorEmail: json['authorEmail']?.toString(),
      authorAvatarUrl: json['authorAvatarUrl']?.toString(),
      content: json['content']?.toString() ?? '',
      createdAt: json['createdAt']?.toString(),
    );
  }
}

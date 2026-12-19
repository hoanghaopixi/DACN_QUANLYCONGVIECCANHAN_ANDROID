class AiParseTaskResponse {
  final String? title;
  final String? description;
  final String categoryType;
  final String? startTime;
  final String? endTime;
  final int estimatedDurationMinutes;
  final String priority;
  final String? eisenhowerQuadrant;
  final bool isFixedTime;
  final String? formattedDateLabel;
  final String? note;
  final bool hasConflict;
  final String? conflictMessage;
  final String? conflictingTaskTitle;
  final String? suggestedAlternativeStartTime;
  final String? suggestedAlternativeEndTime;
  final bool isValidTask;
  final String? validationMessage;
  final String? validationType;
  final List<AiParseTaskResponse> tasks;

  AiParseTaskResponse({
    this.title,
    this.description,
    this.categoryType = 'WORK',
    this.startTime,
    this.endTime,
    this.estimatedDurationMinutes = 30,
    this.priority = 'MEDIUM',
    this.eisenhowerQuadrant,
    this.isFixedTime = false,
    this.formattedDateLabel,
    this.note,
    this.hasConflict = false,
    this.conflictMessage,
    this.conflictingTaskTitle,
    this.suggestedAlternativeStartTime,
    this.suggestedAlternativeEndTime,
    this.isValidTask = true,
    this.validationMessage,
    this.validationType,
    this.tasks = const [],
  });

  factory AiParseTaskResponse.fromJson(Map<String, dynamic> json) {
    final rawTasks = json['tasks'];
    return AiParseTaskResponse(
      title: json['title']?.toString(),
      description: json['description']?.toString(),
      categoryType: json['categoryType']?.toString() ?? 'WORK',
      startTime: json['startTime']?.toString(),
      endTime: json['endTime']?.toString(),
      estimatedDurationMinutes:
          (json['estimatedDurationMinutes'] as num?)?.toInt() ?? 30,
      priority: json['priority']?.toString() ?? 'MEDIUM',
      eisenhowerQuadrant: json['eisenhowerQuadrant']?.toString(),
      isFixedTime: json['isFixedTime'] as bool? ?? false,
      formattedDateLabel: json['formattedDateLabel']?.toString(),
      note: json['note']?.toString(),
      hasConflict: json['hasConflict'] as bool? ?? false,
      conflictMessage: json['conflictMessage']?.toString(),
      conflictingTaskTitle: json['conflictingTaskTitle']?.toString(),
      suggestedAlternativeStartTime:
          json['suggestedAlternativeStartTime']?.toString(),
      suggestedAlternativeEndTime:
          json['suggestedAlternativeEndTime']?.toString(),
      isValidTask: json['isValidTask'] as bool? ?? true,
      validationMessage: json['validationMessage']?.toString(),
      validationType: json['validationType']?.toString(),
      tasks: rawTasks is List
          ? rawTasks
              .whereType<Map>()
              .map((e) =>
                  AiParseTaskResponse.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class ScheduledTaskProposal {
  final int taskId;
  final String title;
  final String categoryType;
  final String priority;
  final String eisenhowerQuadrant;
  final String startTime;
  final String endTime;
  final int durationMinutes;
  final String slotRationale;

  ScheduledTaskProposal({
    required this.taskId,
    required this.title,
    required this.categoryType,
    required this.priority,
    required this.eisenhowerQuadrant,
    required this.startTime,
    required this.endTime,
    required this.durationMinutes,
    required this.slotRationale,
  });

  factory ScheduledTaskProposal.fromJson(Map<String, dynamic> json) {
    return ScheduledTaskProposal(
      taskId: (json['taskId'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? '',
      categoryType: json['categoryType']?.toString() ?? 'WORK',
      priority: json['priority']?.toString() ?? 'MEDIUM',
      eisenhowerQuadrant: json['eisenhowerQuadrant']?.toString() ?? 'SCHEDULE',
      startTime: json['startTime']?.toString() ?? '',
      endTime: json['endTime']?.toString() ?? '',
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 30,
      slotRationale: json['slotRationale']?.toString() ?? '',
    );
  }
}

class AutoScheduleResponse {
  final String targetDate;
  final int scheduledCount;
  final int remainingUnscheduled;
  final List<ScheduledTaskProposal> proposals;
  final String aiStrategySummary;
  final bool applied;

  AutoScheduleResponse({
    required this.targetDate,
    required this.scheduledCount,
    required this.remainingUnscheduled,
    required this.proposals,
    required this.aiStrategySummary,
    required this.applied,
  });

  factory AutoScheduleResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['proposals'];
    return AutoScheduleResponse(
      targetDate: json['targetDate']?.toString() ?? '',
      scheduledCount: (json['scheduledCount'] as num?)?.toInt() ?? 0,
      remainingUnscheduled:
          (json['remainingUnscheduled'] as num?)?.toInt() ?? 0,
      proposals: raw is List
          ? raw
              .whereType<Map>()
              .map((e) =>
                  ScheduledTaskProposal.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      aiStrategySummary: json['aiStrategySummary']?.toString() ?? '',
      applied: json['applied'] as bool? ?? false,
    );
  }
}

class KhungGioItem {
  final int? id;
  final String slotName;
  final int orderIndex;
  final String startTime;
  final String endTime;
  final String note;
  final String slotType;
  final bool isActive;

  KhungGioItem({
    this.id,
    required this.slotName,
    required this.orderIndex,
    required this.startTime,
    required this.endTime,
    this.note = '',
    this.slotType = 'Học tập',
    this.isActive = true,
  });

  factory KhungGioItem.fromJson(Map<String, dynamic> json) {
    return KhungGioItem(
      id: (json['id'] as num?)?.toInt(),
      slotName: json['slotName']?.toString() ?? '',
      orderIndex: (json['orderIndex'] as num?)?.toInt() ?? 1,
      startTime: json['startTime']?.toString() ?? '07:30',
      endTime: json['endTime']?.toString() ?? '08:20',
      note: json['note']?.toString() ?? '',
      slotType: json['slotType']?.toString() ?? 'Học tập',
      isActive: json['isActive'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'slotName': slotName,
        'orderIndex': orderIndex,
        'startTime': startTime,
        'endTime': endTime,
        'note': note,
        'slotType': slotType,
        'isActive': isActive,
      };

  KhungGioItem copyWith({
    String? slotName,
    int? orderIndex,
    String? startTime,
    String? endTime,
    String? note,
    String? slotType,
    bool? isActive,
  }) =>
      KhungGioItem(
        id: id,
        slotName: slotName ?? this.slotName,
        orderIndex: orderIndex ?? this.orderIndex,
        startTime: startTime ?? this.startTime,
        endTime: endTime ?? this.endTime,
        note: note ?? this.note,
        slotType: slotType ?? this.slotType,
        isActive: isActive ?? this.isActive,
      );
}

class ScheduleImportConflict {
  final int id;
  final String title;
  final String startTime;
  final String endTime;

  ScheduleImportConflict({
    required this.id,
    required this.title,
    required this.startTime,
    required this.endTime,
  });

  factory ScheduleImportConflict.fromJson(Map<String, dynamic> json) {
    return ScheduleImportConflict(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? '',
      startTime: json['startTime']?.toString() ?? '',
      endTime: json['endTime']?.toString() ?? '',
    );
  }
}

class ScheduleImportEntry {
  final String key;
  final String title;
  final String startTime;
  final String endTime;
  final String note;
  final double confidence;
  final List<ScheduleImportConflict> conflicts;

  ScheduleImportEntry({
    required this.key,
    required this.title,
    required this.startTime,
    required this.endTime,
    required this.note,
    required this.confidence,
    required this.conflicts,
  });

  factory ScheduleImportEntry.fromJson(Map<String, dynamic> json) {
    final rawConflicts = json['conflicts'];
    return ScheduleImportEntry(
      key: json['key']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      startTime: json['startTime']?.toString() ?? '',
      endTime: json['endTime']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 1.0,
      conflicts: rawConflicts is List
          ? rawConflicts
              .whereType<Map>()
              .map((e) =>
                  ScheduleImportConflict.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class ScheduleImportPreview {
  final List<ScheduleImportEntry> entries;
  final String sourceName;
  final String message;
  final String modelUsed;

  ScheduleImportPreview({
    required this.entries,
    required this.sourceName,
    required this.message,
    required this.modelUsed,
  });

  factory ScheduleImportPreview.fromJson(Map<String, dynamic> json) {
    final raw = json['entries'];
    return ScheduleImportPreview(
      entries: raw is List
          ? raw
              .whereType<Map>()
              .map((e) =>
                  ScheduleImportEntry.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      sourceName: json['sourceName']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      modelUsed: json['modelUsed']?.toString() ?? '',
    );
  }
}

class AiHistoryItem {
  final int? id;
  final String actionType;
  final String inputPrompt;
  final String status;
  final int? processingTimeMs;
  final String? createdAt;

  AiHistoryItem({
    this.id,
    required this.actionType,
    required this.inputPrompt,
    required this.status,
    this.processingTimeMs,
    this.createdAt,
  });

  factory AiHistoryItem.fromJson(Map<String, dynamic> json) {
    return AiHistoryItem(
      id: (json['id'] as num?)?.toInt(),
      actionType: json['actionType']?.toString() ??
          json['loaiHanhDong']?.toString() ??
          'AI',
      inputPrompt: json['promptInput']?.toString() ??
          json['inputPrompt']?.toString() ??
          json['cauLenhDauVao']?.toString() ??
          '',
      status: json['status']?.toString() ?? 'SUCCESS',
      processingTimeMs: (json['executionTimeMs'] as num?)?.toInt() ??
          (json['processingTimeMs'] as num?)?.toInt(),
      createdAt: json['createdAt']?.toString(),
    );
  }
}

class AiNoteSummaryActionItem {
  final String title;
  final String priority;
  final String categoryType;
  final int estimatedDurationMinutes;

  const AiNoteSummaryActionItem({
    required this.title,
    required this.priority,
    required this.categoryType,
    required this.estimatedDurationMinutes,
  });

  factory AiNoteSummaryActionItem.fromJson(Map<String, dynamic> json) {
    return AiNoteSummaryActionItem(
      title: json['title']?.toString() ?? '',
      priority: json['priority']?.toString() ?? 'MEDIUM',
      categoryType: json['categoryType']?.toString() ?? 'WORK',
      estimatedDurationMinutes:
          (json['estimatedDurationMinutes'] as num?)?.toInt() ?? 45,
    );
  }
}

class AiNoteSummaryResponse {
  final String summary;
  final List<String> keyPoints;
  final List<AiNoteSummaryActionItem> actionItems;
  final int noteCount;
  final int skippedLockedCount;
  final String modelUsed;

  const AiNoteSummaryResponse({
    required this.summary,
    required this.keyPoints,
    required this.actionItems,
    required this.noteCount,
    required this.skippedLockedCount,
    required this.modelUsed,
  });

  factory AiNoteSummaryResponse.fromJson(Map<String, dynamic> json) {
    final rawKp = json['keyPoints'];
    final rawActions = json['actionItems'];
    return AiNoteSummaryResponse(
      summary: json['summary']?.toString() ?? '',
      keyPoints: rawKp is List
          ? rawKp.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
          : const [],
      actionItems: rawActions is List
          ? rawActions
              .whereType<Map>()
              .map((e) => AiNoteSummaryActionItem.fromJson(
                  Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      noteCount: (json['noteCount'] as num?)?.toInt() ?? 0,
      skippedLockedCount: (json['skippedLockedCount'] as num?)?.toInt() ?? 0,
      modelUsed: json['modelUsed']?.toString() ?? '',
    );
  }
}

class DailySummary {
  final String date;
  final String dayOfWeek;
  final int completedTasks;
  final int focusMinutes;
  final int score;

  DailySummary({
    required this.date,
    required this.dayOfWeek,
    required this.completedTasks,
    required this.focusMinutes,
    required this.score,
  });

  factory DailySummary.fromJson(Map<String, dynamic> json) {
    return DailySummary(
      date: json['date']?.toString() ?? '',
      dayOfWeek: json['dayOfWeek']?.toString() ?? '',
      completedTasks: (json['completedTasks'] as num?)?.toInt() ?? 0,
      focusMinutes: (json['focusMinutes'] as num?)?.toInt() ?? 0,
      score: (json['score'] as num?)?.toInt() ?? 0,
    );
  }
}

class ProductivityTaskItem {
  final int id;
  final String title;
  final String priority;
  final int durationMinutes;
  final String categoryName;
  final String categoryColor;
  final String status;
  final String dueTimeStr;
  final bool isLocked;

  ProductivityTaskItem({
    required this.id,
    required this.title,
    required this.priority,
    required this.durationMinutes,
    required this.categoryName,
    required this.categoryColor,
    required this.status,
    required this.dueTimeStr,
    this.isLocked = false,
  });

  factory ProductivityTaskItem.fromJson(Map<String, dynamic> json) {
    return ProductivityTaskItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? '',
      priority: json['priority']?.toString() ?? 'MEDIUM',
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 0,
      categoryName: json['categoryName']?.toString() ?? '',
      categoryColor: json['categoryColor']?.toString() ?? '#10B981',
      status: json['status']?.toString() ?? 'TODO',
      dueTimeStr: json['dueTimeStr']?.toString() ?? '',
      isLocked: json['isLocked'] == true || json['khoaRiengTu'] == true,
    );
  }
}

class ProductivityReport {
  final String reportDate;
  final int totalCompletedTasks;
  final int totalTasks;
  final int totalFocusMinutes;
  final int totalFocusSessions;
  final double onTimeRate;
  final int overdueTaskCount;
  final int productivityScore;
  final int currentStreakDays;
  final String? aiFeedback;
  final bool aiFeedbackGenerated;
  final String? aiStrengths;
  final String? aiImprovementTips;
  final List<DailySummary> pastWeekTrends;
  final Map<String, int> categoryDistribution;
  final List<ProductivityTaskItem> completedTaskItems;
  final List<ProductivityTaskItem> pendingTaskItems;

  ProductivityReport({
    required this.reportDate,
    required this.totalCompletedTasks,
    required this.totalTasks,
    required this.totalFocusMinutes,
    required this.totalFocusSessions,
    required this.onTimeRate,
    required this.overdueTaskCount,
    required this.productivityScore,
    required this.currentStreakDays,
    this.aiFeedback,
    this.aiFeedbackGenerated = false,
    this.aiStrengths,
    this.aiImprovementTips,
    required this.pastWeekTrends,
    required this.categoryDistribution,
    required this.completedTaskItems,
    required this.pendingTaskItems,
  });

  factory ProductivityReport.fromJson(Map<String, dynamic> json) {
    final rawTrends = json['pastWeekTrends'];
    final rawDist = json['categoryDistribution'];
    final rawCompleted = json['completedTaskItems'];
    final rawPending = json['pendingTaskItems'];

    final dist = <String, int>{};
    if (rawDist is Map) {
      rawDist.forEach((k, v) {
        dist[k.toString()] = (v as num?)?.toInt() ?? 0;
      });
    }

    return ProductivityReport(
      reportDate: json['reportDate']?.toString() ?? '',
      totalCompletedTasks:
          (json['totalCompletedTasks'] as num?)?.toInt() ?? 0,
      totalTasks: (json['totalTasks'] as num?)?.toInt() ?? 0,
      totalFocusMinutes: (json['totalFocusMinutes'] as num?)?.toInt() ?? 0,
      totalFocusSessions: (json['totalFocusSessions'] as num?)?.toInt() ?? 0,
      onTimeRate: (json['onTimeRate'] as num?)?.toDouble() ?? 100.0,
      overdueTaskCount: (json['overdueTaskCount'] as num?)?.toInt() ?? 0,
      productivityScore: (json['productivityScore'] as num?)?.toInt() ?? 0,
      currentStreakDays: (json['currentStreakDays'] as num?)?.toInt() ?? 0,
      aiFeedback: json['aiFeedback']?.toString(),
      aiFeedbackGenerated: json['aiFeedbackGenerated'] as bool? ?? false,
      aiStrengths: json['aiStrengths']?.toString(),
      aiImprovementTips: json['aiImprovementTips']?.toString(),
      pastWeekTrends: rawTrends is List
          ? rawTrends
              .whereType<Map>()
              .map((e) => DailySummary.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      categoryDistribution: dist,
      completedTaskItems: rawCompleted is List
          ? rawCompleted
              .whereType<Map>()
              .map((e) =>
                  ProductivityTaskItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      pendingTaskItems: rawPending is List
          ? rawPending
              .whereType<Map>()
              .map((e) =>
                  ProductivityTaskItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

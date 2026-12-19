import '../../core/utils/task_rules.dart';

class UserPreferenceModel {
  final int? id;
  final int? userId;
  final String? fullName;
  final String? phone;
  final String? avatarUrl;
  final String language;
  final String workStartTime;
  final String workEndTime;
  final String lunchBreakStart;
  final String lunchBreakEnd;
  final String workDays;
  final int bufferMinutes;
  final bool allowWeekendTasks;
  final String peakProductivityTime;
  final bool autoReschedule;
  final bool aiAutoFindSlot;
  final bool aiAlwaysAskBeforeChange;
  final bool aiAllowSplitLongTasks;
  final bool aiAutoMoveFixedTasks;
  final String timeZone;
  final String theme; // LIGHT, DARK, SYSTEM
  final String? backgroundUrl;
  final String backgroundType; // NONE, IMAGE, VIDEO
  final int overlayDarkness;
  final int reminderMinutesBefore;
  final String dndStartTime;
  final String dndEndTime;
  final bool enableDeviceNotifications;
  final bool enableMorningSummaryEmail;
  final String morningSummaryTime;
  final String? lastMorningSummaryDate;
  final bool allowLocation;
  final double? currentLatitude;
  final double? currentLongitude;
  final String? currentAreaName;

  const UserPreferenceModel({
    this.id,
    this.userId,
    this.fullName,
    this.phone,
    this.avatarUrl,
    this.language = 'Tiếng Việt',
    this.workStartTime = '08:00',
    this.workEndTime = '18:00',
    this.lunchBreakStart = '12:00',
    this.lunchBreakEnd = '13:00',
    this.workDays = 'MON,TUE,WED,THU,FRI',
    this.bufferMinutes = 15,
    this.allowWeekendTasks = true,
    this.peakProductivityTime = 'MORNING',
    this.autoReschedule = true,
    this.aiAutoFindSlot = true,
    this.aiAlwaysAskBeforeChange = true,
    this.aiAllowSplitLongTasks = true,
    this.aiAutoMoveFixedTasks = false,
    this.timeZone = 'Asia/Ho_Chi_Minh',
    this.theme = 'LIGHT',
    this.backgroundUrl,
    this.backgroundType = 'NONE',
    this.overlayDarkness = 50,
    this.reminderMinutesBefore = 15,
    this.dndStartTime = '22:00',
    this.dndEndTime = '07:00',
    this.enableDeviceNotifications = true,
    this.enableMorningSummaryEmail = false,
    this.morningSummaryTime = '07:30',
    this.lastMorningSummaryDate,
    this.allowLocation = false,
    this.currentLatitude,
    this.currentLongitude,
    this.currentAreaName,
  });

  factory UserPreferenceModel.fromJson(Map<String, dynamic> json) {
    return UserPreferenceModel(
      id: (json['id'] as num?)?.toInt(),
      userId: (json['userId'] as num?)?.toInt(),
      fullName: json['fullName']?.toString(),
      phone: json['phone']?.toString(),
      avatarUrl: json['avatarUrl']?.toString(),
      language: json['language']?.toString() ?? 'Tiếng Việt',
      workStartTime: json['workStartTime']?.toString() ?? '08:00',
      workEndTime: json['workEndTime']?.toString() ?? '18:00',
      lunchBreakStart: json['lunchBreakStart']?.toString() ?? '12:00',
      lunchBreakEnd: json['lunchBreakEnd']?.toString() ?? '13:00',
      workDays: json['workDays']?.toString() ?? 'MON,TUE,WED,THU,FRI',
      bufferMinutes: (json['bufferMinutes'] as num?)?.toInt() ?? 15,
      allowWeekendTasks:
          (json['allowWeekendTasks'] ?? json['allowWeekends'] ?? json['allowWeekend'])
                  as bool? ??
              true,
      peakProductivityTime:
          json['peakProductivityTime']?.toString() ?? 'MORNING',
      autoReschedule: json['autoReschedule'] as bool? ?? true,
      aiAutoFindSlot:
          (json['aiAutoFindSlot'] ?? json['autoFindGaps']) as bool? ?? true,
      aiAlwaysAskBeforeChange: (json['aiAlwaysAskBeforeChange'] ??
              json['alwaysAskBeforeReschedule']) as bool? ??
          true,
      aiAllowSplitLongTasks:
          (json['aiAllowSplitLongTasks'] ?? json['allowTaskBreakdown'])
                  as bool? ??
              true,
      aiAutoMoveFixedTasks:
          (json['aiAutoMoveFixedTasks'] ?? json['autoRescheduleFixedTasks'])
                  as bool? ??
              false,
      timeZone: normalizeTimezoneIana(json['timeZone']?.toString()),
      theme: json['theme']?.toString() ?? 'LIGHT',
      backgroundUrl: json['backgroundUrl']?.toString(),
      backgroundType: json['backgroundType']?.toString() ?? 'NONE',
      overlayDarkness: (json['overlayDarkness'] as num?)?.toInt() ?? 50,
      reminderMinutesBefore:
          ((json['reminderMinutesBefore'] ?? json['reminderBeforeMinutes'])
                      as num?)
                  ?.toInt() ??
              15,
      dndStartTime:
          (json['dndStartTime'] ?? json['doNotDisturbStart'])?.toString() ??
              '22:00',
      dndEndTime:
          (json['dndEndTime'] ?? json['doNotDisturbEnd'])?.toString() ??
              '07:00',
      enableDeviceNotifications:
          (json['enableDeviceNotifications'] ?? json['deviceNotifications'])
                  as bool? ??
              true,
      enableMorningSummaryEmail:
          (json['enableMorningSummaryEmail'] ?? json['morningBriefingEmail'])
                  as bool? ??
              false,
      morningSummaryTime:
          json['morningSummaryTime']?.toString() ?? '07:30',
      lastMorningSummaryDate: json['lastMorningSummaryDate']?.toString(),
      allowLocation: json['allowLocation'] as bool? ?? false,
      currentLatitude: (json['currentLatitude'] as num?)?.toDouble(),
      currentLongitude: (json['currentLongitude'] as num?)?.toDouble(),
      currentAreaName: json['currentAreaName']?.toString(),
    );
  }

  /// Chỉ gửi các cấu hình thuộc bảng cài đặt (không gửi `fullName`/`phone`/`avatarUrl`
  /// để tránh ghi đè dữ liệu hồ sơ người dùng mới nhất trong `nguoidung`).
  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        if (userId != null) 'userId': userId,
        'language': language,
        'workStartTime': workStartTime,
        'workEndTime': workEndTime,
        'lunchBreakStart': lunchBreakStart,
        'lunchBreakEnd': lunchBreakEnd,
        'workDays': workDays,
        'bufferMinutes': bufferMinutes,
        'allowWeekendTasks': allowWeekendTasks,
        'peakProductivityTime': peakProductivityTime,
        'autoReschedule': autoReschedule,
        'aiAutoFindSlot': aiAutoFindSlot,
        'aiAlwaysAskBeforeChange': aiAlwaysAskBeforeChange,
        'aiAllowSplitLongTasks': aiAllowSplitLongTasks,
        'aiAutoMoveFixedTasks': aiAutoMoveFixedTasks,
        'timeZone': normalizeTimezoneIana(timeZone),
        'theme': theme,
        if (backgroundUrl != null) 'backgroundUrl': backgroundUrl,
        'backgroundType': backgroundType,
        'overlayDarkness': overlayDarkness,
        'reminderMinutesBefore': reminderMinutesBefore,
        'dndStartTime': dndStartTime,
        'dndEndTime': dndEndTime,
        'enableDeviceNotifications': enableDeviceNotifications,
        'enableMorningSummaryEmail': enableMorningSummaryEmail,
        'morningSummaryTime': morningSummaryTime,
        'allowLocation': allowLocation,
        if (currentLatitude != null) 'currentLatitude': currentLatitude,
        if (currentLongitude != null) 'currentLongitude': currentLongitude,
        if (currentAreaName != null) 'currentAreaName': currentAreaName,
      };

  UserPreferenceModel copyWith({
    String? fullName,
    String? phone,
    String? avatarUrl,
    String? language,
    String? workStartTime,
    String? workEndTime,
    String? lunchBreakStart,
    String? lunchBreakEnd,
    String? workDays,
    int? bufferMinutes,
    bool? allowWeekendTasks,
    String? peakProductivityTime,
    bool? autoReschedule,
    bool? aiAutoFindSlot,
    bool? aiAlwaysAskBeforeChange,
    bool? aiAllowSplitLongTasks,
    bool? aiAutoMoveFixedTasks,
    String? timeZone,
    String? theme,
    String? backgroundUrl,
    String? backgroundType,
    int? overlayDarkness,
    int? reminderMinutesBefore,
    String? dndStartTime,
    String? dndEndTime,
    bool? enableDeviceNotifications,
    bool? enableMorningSummaryEmail,
    String? morningSummaryTime,
    bool? allowLocation,
    double? currentLatitude,
    double? currentLongitude,
    String? currentAreaName,
  }) {
    return UserPreferenceModel(
      id: id,
      userId: userId,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      language: language ?? this.language,
      workStartTime: workStartTime ?? this.workStartTime,
      workEndTime: workEndTime ?? this.workEndTime,
      lunchBreakStart: lunchBreakStart ?? this.lunchBreakStart,
      lunchBreakEnd: lunchBreakEnd ?? this.lunchBreakEnd,
      workDays: workDays ?? this.workDays,
      bufferMinutes: bufferMinutes ?? this.bufferMinutes,
      allowWeekendTasks: allowWeekendTasks ?? this.allowWeekendTasks,
      peakProductivityTime: peakProductivityTime ?? this.peakProductivityTime,
      autoReschedule: autoReschedule ?? this.autoReschedule,
      aiAutoFindSlot: aiAutoFindSlot ?? this.aiAutoFindSlot,
      aiAlwaysAskBeforeChange:
          aiAlwaysAskBeforeChange ?? this.aiAlwaysAskBeforeChange,
      aiAllowSplitLongTasks:
          aiAllowSplitLongTasks ?? this.aiAllowSplitLongTasks,
      aiAutoMoveFixedTasks: aiAutoMoveFixedTasks ?? this.aiAutoMoveFixedTasks,
      timeZone: timeZone ?? this.timeZone,
      theme: theme ?? this.theme,
      backgroundUrl: backgroundUrl ?? this.backgroundUrl,
      backgroundType: backgroundType ?? this.backgroundType,
      overlayDarkness: overlayDarkness ?? this.overlayDarkness,
      reminderMinutesBefore:
          reminderMinutesBefore ?? this.reminderMinutesBefore,
      dndStartTime: dndStartTime ?? this.dndStartTime,
      dndEndTime: dndEndTime ?? this.dndEndTime,
      enableDeviceNotifications:
          enableDeviceNotifications ?? this.enableDeviceNotifications,
      enableMorningSummaryEmail:
          enableMorningSummaryEmail ?? this.enableMorningSummaryEmail,
      morningSummaryTime: morningSummaryTime ?? this.morningSummaryTime,
      lastMorningSummaryDate: lastMorningSummaryDate,
      allowLocation: allowLocation ?? this.allowLocation,
      currentLatitude: currentLatitude ?? this.currentLatitude,
      currentLongitude: currentLongitude ?? this.currentLongitude,
      currentAreaName: currentAreaName ?? this.currentAreaName,
    );
  }
}

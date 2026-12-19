import 'package:flutter/widgets.dart';

import 'error_text.dart';

bool isEnglishLanguage(String value) {
  final normalized = value.trim().toLowerCase();
  return normalized == 'english' ||
      RegExp(r'^en(?:$|[-_])').hasMatch(normalized);
}

/// Inherited scope distributing the active language (`isEnglish`) across the
/// entire app (including pushed routes, dialogs, and bottom sheets).
class AppLocaleScope extends InheritedWidget {
  final bool isEnglish;

  const AppLocaleScope({
    super.key,
    required this.isEnglish,
    required super.child,
  });

  static bool isEnglishOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppLocaleScope>();
    return scope?.isEnglish ?? false;
  }

  @override
  bool updateShouldNotify(AppLocaleScope oldWidget) =>
      isEnglish != oldWidget.isEnglish;
}

extension AppLocaleBuildContextX on BuildContext {
  /// Returns `true` when English language mode is active.
  bool get isEn => AppLocaleScope.isEnglishOf(this);

  /// Inline bilingual helper (`vi` when Vietnamese, `en` when English).
  String tr(String vi, String en) => isEn ? en : vi;

  /// Localizes a system error at the point of display.
  String errorText(String message) => localizeError(message, isEnglish: isEn);
}

class AppStrings {
  final bool isEnglish;
  const AppStrings({this.isEnglish = false});

  static AppStrings of(BuildContext context) =>
      AppStrings(isEnglish: AppLocaleScope.isEnglishOf(context));

  String get appTitle => 'SmartTask';
  String get navCalendar => isEnglish ? 'Calendar' : 'Lịch';
  String get navTasks => isEnglish ? 'Tasks' : 'Công việc';
  String get navAi => isEnglish ? 'AI Assistant' : 'Trợ lý AI';
  String get navNotes => isEnglish ? 'Notes' : 'Ghi chú';
  String get navNotifications => isEnglish ? 'Alerts' : 'Thông báo';
  String get navSettings => isEnglish ? 'Settings' : 'Cài đặt';

  String get personalScope => isEnglish ? 'Personal' : 'Cá nhân';
  String get teamScope => isEnglish ? 'Teams' : 'Đội nhóm';
  String get today => isEnglish ? 'Today' : 'Hôm nay';
  String get dayView => isEnglish ? 'Day' : 'Ngày';
  String get weekView => isEnglish ? 'Week' : 'Tuần';
  String get monthView => isEnglish ? 'Month' : 'Tháng';
  String get addSchedule => isEnglish ? 'Add event' : 'Thêm lịch';
  String get addTask => isEnglish ? 'Add task' : 'Thêm công việc';
  String get autoSchedule => isEnglish ? 'Auto-Schedule' : 'Xếp lịch tự động';
  String get eisenhowerMatrix =>
      isEnglish ? 'Priority Matrix' : 'Ma trận ưu tiên';
  String get productivityReport => isEnglish ? 'Productivity' : 'Năng suất';
  String get invitations => isEnglish ? 'Invitations' : 'Lời mời';

  String priorityLabel(String priority) {
    switch (priority.toUpperCase()) {
      case 'URGENT':
        return isEnglish ? 'Urgent' : 'Khẩn cấp';
      case 'HIGH':
        return isEnglish ? 'High' : 'Cao';
      case 'MEDIUM':
        return isEnglish ? 'Medium' : 'Trung bình';
      case 'LOW':
        return isEnglish ? 'Low' : 'Thấp';
      default:
        return priority;
    }
  }

  String statusLabel(String status) {
    switch (status.toUpperCase()) {
      case 'COMPLETED':
      case 'DONE':
        return isEnglish ? 'Completed' : 'Hoàn thành';
      case 'IN_PROGRESS':
        return isEnglish ? 'In progress' : 'Đang làm';
      case 'OVERDUE':
        return isEnglish ? 'Overdue' : 'Quá hạn';
      case 'CANCELLED':
        return isEnglish ? 'Cancelled' : 'Đã hủy';
      case 'TODO':
      default:
        return isEnglish ? 'To do' : 'Cần làm';
    }
  }

  String weekdayShortFromCode(String code) {
    switch (code.toUpperCase()) {
      case 'T2':
      case 'MON':
        return isEnglish ? 'Mon' : 'T2';
      case 'T3':
      case 'TUE':
        return isEnglish ? 'Tue' : 'T3';
      case 'T4':
      case 'WED':
        return isEnglish ? 'Wed' : 'T4';
      case 'T5':
      case 'THU':
        return isEnglish ? 'Thu' : 'T5';
      case 'T6':
      case 'FRI':
        return isEnglish ? 'Fri' : 'T6';
      case 'T7':
      case 'SAT':
        return isEnglish ? 'Sat' : 'T7';
      case 'CN':
      case 'SUN':
        return isEnglish ? 'Sun' : 'CN';
      default:
        return code;
    }
  }

  String builtInCategoryName(String name) {
    if (!isEnglish) return name;
    switch (name) {
      case 'Học tập':
        return 'Study';
      case 'Công việc':
        return 'Work';
      case 'Sức khỏe':
        return 'Health';
      case 'Giải trí':
        return 'Entertainment';
      case 'Lịch trình':
        return 'Schedule';
      case 'Chung':
        return 'General';
      case 'Khác':
        return 'Other';
      default:
        return name;
    }
  }

  String builtInWorkspaceName(String name) {
    if (!isEnglish) return name;
    switch (name) {
      case 'Không gian cá nhân':
        return 'Personal Workspace';
      case 'Cá nhân':
        return 'Personal';
      default:
        return name;
    }
  }
}

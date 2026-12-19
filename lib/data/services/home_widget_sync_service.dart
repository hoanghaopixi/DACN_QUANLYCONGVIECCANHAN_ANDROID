import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/localization/productivity_text.dart';
import '../../core/utils/date_time_utils.dart';
import '../models/note_models.dart';
import '../models/productivity_models.dart';
import '../models/task_models.dart';

/// Đồng bộ dữ liệu thật thời gian thực từ Flutter sang Android Home Screen Widget
/// (Material You · Công việc hôm nay & Báo cáo năng suất + Nhận xét Gemini AI).
class HomeWidgetSyncService {
  HomeWidgetSyncService._();

  static const MethodChannel _channel = MethodChannel(
    'com.hhpc.smarttask_android/home_widget',
  );

  static final StreamController<String> _routeController =
      StreamController<String>.broadcast();

  static bool _initialized = false;

  static Stream<String> get routeStream => _routeController.stream;

  static bool get _isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static void ensureInitialized() {
    if (_initialized || !_isSupportedPlatform) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWidgetRoute') {
        final route = call.arguments?.toString().trim() ?? '';
        if (route.isNotEmpty) {
          _routeController.add(route);
        }
      }
    });
  }

  static Future<String?> consumeInitialRoute() async {
    if (!_isSupportedPlatform) return null;
    try {
      final res = await _channel.invokeMethod<String>('consumeInitialRoute');
      final trimmed = res?.trim() ?? '';
      return trimmed.isEmpty ? null : trimmed;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> isPinWidgetSupported() async {
    if (!_isSupportedPlatform) return false;
    try {
      return await _channel.invokeMethod<bool>('isPinWidgetSupported') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestPinWidget() async {
    if (!_isSupportedPlatform) return false;
    try {
      return await _channel.invokeMethod<bool>('requestPinWidget') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Trả về trạng thái chi tiết: `'shown'`, `'blocked_oem'`, hoặc `'unsupported'`.
  static Future<String> requestPinWidgetWithStatus() async {
    if (!_isSupportedPlatform) return 'unsupported';
    try {
      return await _channel.invokeMethod<String>(
            'requestPinWidgetWithStatus',
          ) ??
          'unsupported';
    } catch (_) {
      return 'unsupported';
    }
  }

  static Future<bool> requestPinNoteWidget({int? noteId}) async {
    if (!_isSupportedPlatform) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'requestPinNoteWidget',
            noteId != null ? {'noteId': noteId} : null,
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Trả về trạng thái chi tiết khi ghim Widget Ghi chú:
  /// `'shown'` (đã mở hộp thoại hệ thống), `'blocked_oem'` (launcher OEM chặn ngầm),
  /// hoặc `'unsupported'`.
  static Future<String> requestPinNoteWidgetWithStatus({int? noteId}) async {
    if (!_isSupportedPlatform) return 'unsupported';
    try {
      return await _channel.invokeMethod<String>(
            'requestPinNoteWidgetWithStatus',
            noteId != null ? {'noteId': noteId} : null,
          ) ??
          'unsupported';
    } catch (_) {
      return 'unsupported';
    }
  }

  static Future<void> removeNoteFromWidgetCache(int noteId) async {
    if (!_isSupportedPlatform || noteId <= 0) return;
    try {
      await _channel.invokeMethod<void>('removeNoteFromWidgetCache', {
        'noteId': noteId,
      });
    } catch (_) {
      // An toàn cho unit test & môi trường chưa đăng ký channel
    }
  }

  static Future<bool> openAppDetailsSettings() async {
    if (!_isSupportedPlatform) return false;
    try {
      return await _channel.invokeMethod<bool>('openAppDetailsSettings') ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> clearWidget() async {
    if (!_isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<void>('clearWidgetData');
    } catch (_) {
      // Không chặn luồng đăng xuất nếu không có widget đang ghim
    }
  }

  static Future<void> clearNoteWidget() async {
    if (!_isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<void>('clearNoteWidgetData');
    } catch (_) {
      // An toàn khi chưa ghim widget ghi chú
    }
  }

  static Future<void> syncNoteWidget({
    required List<NoteModel> notes,
    String? workspaceName,
    int? featuredNoteId,
    bool isEnglish = false,
  }) async {
    if (!_isSupportedPlatform) return;
    try {
      final snapshot = buildNoteSnapshotMap(
        notes: notes,
        workspaceName: workspaceName,
        featuredNoteId: featuredNoteId,
        isEnglish: isEnglish,
      );
      await _channel.invokeMethod<void>('updateNoteWidgetData', {
        'json': jsonEncode(snapshot),
      });
    } catch (_) {
      // An toàn cho unit test & môi trường chưa đăng ký channel
    }
  }

  /// Chuyển HTML ghi chú sang văn bản sạch giữ nguyên xuống dòng & gạch đầu dòng
  /// để hiển thị trực tiếp nội dung ghi chú trên Widget màn hình chính.
  static String _formatNoteBodyForWidget(NoteModel note) {
    final html = note.contentHtml.trim();
    if (html.isNotEmpty) {
      var text = html
          .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
          .replaceAll(
            RegExp(r'</(p|div|li|h[1-6]|blockquote|tr)>', caseSensitive: false),
            '\n',
          )
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .replaceAll('&nbsp;', ' ')
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;', "'")
          .replaceAll('\r\n', '\n')
          .replaceAll(RegExp(r'[ \t]+\n'), '\n')
          .replaceAll(RegExp(r'\n{3,}'), '\n\n')
          .trim();
      if (text.isNotEmpty) {
        return text;
      }
    }
    return note.plainText
        .replaceAll('\r\n', '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  /// Xây dựng JSON snapshot cho Android Home Screen Widget Ghi chú (hiển thị nội dung 1 ghi chú).
  static Map<String, dynamic> buildNoteSnapshotMap({
    required List<NoteModel> notes,
    String? workspaceName,
    int? featuredNoteId,
    bool isEnglish = false,
  }) {
    final ordered = List<NoteModel>.from(notes)
      ..sort((a, b) {
        if (featuredNoteId != null) {
          if (a.id == featuredNoteId && b.id != featuredNoteId) return -1;
          if (b.id == featuredNoteId && a.id != featuredNoteId) return 1;
        }
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        final bTime = b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final aTime = a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      });

    final serialized = ordered.take(100).map((n) {
      final locked = n.isLocked;
      final safeTitle = locked
          ? (isEnglish ? 'Private note' : 'Ghi chú riêng tư')
          : (n.title.trim().isEmpty
                ? (isEnglish ? 'Untitled' : 'Chưa có tiêu đề')
                : n.title.trim());
      final formattedBody = _formatNoteBodyForWidget(n);
      final safeBody = locked
          ? (isEnglish
                ? 'Protected by privacy password. Tap to unlock in SmartTask.'
                : 'Nội dung được bảo vệ bằng mật khẩu. Chạm để mở khóa trong SmartTask.')
          : formattedBody;
      final safePreview = locked
          ? (isEnglish
                ? 'Protected by privacy password.'
                : 'Nội dung được bảo vệ bằng mật khẩu.')
          : formattedBody.replaceAll(RegExp(r'\s+'), ' ').trim();
      final updatedLabel = n.updatedAt != null
          ? DateTimeUtils.formatDateDDMMYYYY(n.updatedAt!.toLocal())
                .substring(0, 5)
          : '';

      return {
        'id': n.id,
        'title': safeTitle,
        'body': safeBody,
        'preview': safePreview,
        'updatedLabel': updatedLabel,
        'isPinned':
            n.isPinned || (featuredNoteId != null && n.id == featuredNoteId),
        'isLocked': locked,
      };
    }).toList();

    return {
      'isLoggedIn': true,
      'isEnglish': isEnglish,
      'workspaceName': (workspaceName ?? '').trim(),
      'totalCount': notes.length,
      'featuredNote': serialized.isNotEmpty ? serialized.first : null,
      'notes': serialized,
    };
  }

  static Future<void> syncWidget({
    required List<TaskModel> tasks,
    required List<HabitLogModel> habitLogs,
    required ProductivityReport? report,
    required bool isEnglish,
    required Color Function(TaskModel task) resolveColor,
    DateTime? nowOverride,
  }) async {
    if (!_isSupportedPlatform) return;
    try {
      final snapshot = buildSnapshotMap(
        tasks: tasks,
        habitLogs: habitLogs,
        report: report,
        isEnglish: isEnglish,
        resolveColor: resolveColor,
        nowOverride: nowOverride,
      );
      await _channel.invokeMethod<void>('updateWidgetData', {
        'json': jsonEncode(snapshot),
      });
    } catch (_) {
      // An toàn cho unit test & môi trường chưa đăng ký channel
    }
  }

  /// Xây dựng JSON snapshot 100% từ dữ liệu thật (không tạo số liệu ảo).
  static Map<String, dynamic> buildSnapshotMap({
    required List<TaskModel> tasks,
    required List<HabitLogModel> habitLogs,
    required ProductivityReport? report,
    required bool isEnglish,
    required Color Function(TaskModel task) resolveColor,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final sevenDaysEnd = todayStart.add(const Duration(days: 7));
    final todayYmd = DateTimeUtils.formatDateYYYYMMDD(todayStart);

    final activeTasks = tasks.where((t) {
      final s = t.status.toUpperCase();
      return s != 'CANCELLED';
    }).toList();

    // Tạo HashSet O(1) các thói quen đã hoàn thành trong ngày hôm nay (tránh O(H * T log T) trong sort)
    final completedTodayHabitIds = HashSet<int>();
    for (final log in habitLogs) {
      if (log.checkInDate == todayYmd &&
          log.status.toUpperCase() == 'COMPLETED') {
        completedTodayHabitIds.add(log.taskId);
      }
    }

    bool isHabitCompletedToday(int? taskId) {
      if (taskId == null) return false;
      return completedTodayHabitIds.contains(taskId);
    }

    bool occursOnDate(TaskModel task, DateTime targetDay) {
      final targetEnd = targetDay.add(const Duration(days: 1));
      final startDt = DateTimeUtils.parseIsoToLocal(task.startTime);
      final endDt = DateTimeUtils.parseIsoToLocal(task.endTime);

      // Chỉ lấy đúng các công việc có thời gian thực tế rơi vào ngày targetDay
      // (đồng bộ 100% với CalendarScreen & Backend /productivity/daily, không tự phóng chiếu việc cũ).
      if (startDt != null) {
        final effectiveEnd = (endDt != null && endDt.isAfter(startDt))
            ? endDt
            : startDt;
        return !effectiveEnd.isBefore(targetDay) && startDt.isBefore(targetEnd);
      }
      if (endDt != null) {
        return !endDt.isBefore(targetDay) && endDt.isBefore(targetEnd);
      }
      return false;
    }

    bool isCompletedOnDate(TaskModel task, String ymd) {
      if (task.status.toUpperCase() == 'COMPLETED') return true;
      if (task.isRecurring && task.id != null) {
        return isHabitCompletedToday(task.id);
      }
      return false;
    }

    final todayCandidates = activeTasks
        .where((t) => occursOnDate(t, todayStart))
        .toList();

    int todayCompleted = 0;
    for (final t in todayCandidates) {
      if (isCompletedOnDate(t, todayYmd)) {
        todayCompleted++;
      }
    }
    final todayTotal = todayCandidates.length;
    final todayPending = (todayTotal - todayCompleted).clamp(0, todayTotal);

    int overdueCount = 0;
    int upcoming7DaysCount = 0;
    for (final t in activeTasks) {
      final isDone = isCompletedOnDate(t, todayYmd);
      if (!isDone) {
        final statusUpper = t.status.toUpperCase();
        final dueDt =
            DateTimeUtils.parseIsoToLocal(t.endTime) ??
            DateTimeUtils.parseIsoToLocal(t.startTime);
        if (statusUpper == 'OVERDUE' ||
            (dueDt != null && dueDt.isBefore(now))) {
          overdueCount++;
        }
        if (dueDt != null &&
            !dueDt.isBefore(todayStart) &&
            dueDt.isBefore(sevenDaysEnd)) {
          upcoming7DaysCount++;
        }
      }
    }

    int priorityRank(String p) {
      switch (p.toUpperCase()) {
        case 'URGENT':
          return 4;
        case 'HIGH':
          return 3;
        case 'MEDIUM':
          return 2;
        default:
          return 1;
      }
    }

    todayCandidates.sort((a, b) {
      final aDone = isCompletedOnDate(a, todayYmd);
      final bDone = isCompletedOnDate(b, todayYmd);
      if (aDone != bDone) return aDone ? 1 : -1;

      final aMin = DateTimeUtils.parseTimeToMinutes(a.startTime ?? a.endTime);
      final bMin = DateTimeUtils.parseTimeToMinutes(b.startTime ?? b.endTime);
      if (aMin != bMin) return aMin.compareTo(bMin);

      final pCmp = priorityRank(b.priority).compareTo(priorityRank(a.priority));
      if (pCmp != 0) return pCmp;
      return (b.id ?? 0).compareTo(a.id ?? 0);
    });

    final serializedTodayTasks = todayCandidates.take(10).map((t) {
      final done = isCompletedOnDate(t, todayYmd);
      // Luôn che tiêu đề công việc khóa riêng tư trên màn hình chính Android
      final safeTitle = t.isLocked
          ? (isEnglish ? '🔒 Private task' : '🔒 Công việc riêng tư')
          : t.title.trim();

      final hasTime =
          (t.startTime != null && t.startTime!.trim().isNotEmpty) ||
          (t.endTime != null && t.endTime!.trim().isNotEmpty);
      final timeLabel = hasTime
          ? DateTimeUtils.extractHHmm(t.startTime ?? t.endTime)
          : (isEnglish ? 'All day' : 'Cả ngày');

      final c = resolveColor(t);
      final hex =
          '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

      return {
        'id': t.id ?? 0,
        'title': safeTitle,
        'timeLabel': timeLabel,
        'completed': done,
        'priority': t.priority.toUpperCase(),
        'colorHex': hex,
      };
    }).toList();

    // Báo cáo năng suất 100% từ dữ liệu Backend `/productivity/daily` (không chế data ảo)
    final Map<String, dynamic> reportMap;
    if (report != null) {
      final hasOnTimeData =
          report.totalCompletedTasks + report.overdueTaskCount > 0;
      final onTimeLabel = hasOnTimeData
          ? _formatOnTime(report.onTimeRate)
          : '--';
      final score = report.productivityScore.clamp(0, 100);

      final weeklyTrends = <Map<String, dynamic>>[];
      for (final d in report.pastWeekTrends) {
        final dateStr = d.date.length >= 10 ? d.date.substring(0, 10) : d.date;
        final isDayToday = dateStr == todayYmd;
        String label = d.dayOfWeek.trim();
        if (label.isEmpty) {
          final parsed = DateTime.tryParse(dateStr);
          if (parsed != null) {
            label = isEnglish
                ? _weekdayShortEn(parsed)
                : DateTimeUtils.weekdayShortVi(parsed);
          }
        }
        weeklyTrends.add({
          'date': dateStr,
          'label': label,
          'value': d.score.clamp(0, 100),
          'isToday': isDayToday,
        });
      }

      reportMap = {
        'hasReport': true,
        'productivityScore': score,
        'completedTasks': report.totalCompletedTasks,
        'totalTasks': report.totalTasks,
        'onTimeRateLabel': onTimeLabel,
        'overdueTasks': report.overdueTaskCount,
        'focusMinutes': report.totalFocusMinutes,
        'focusLabel': _formatFocusDuration(
          report.totalFocusMinutes,
          isEnglish: isEnglish,
        ),
        'streakDays': report.currentStreakDays,
        'statusBadge': _resolveStatusBadge(score, report.totalTasks, isEnglish),
        'aiFeedback': localizeProductivityFeedback(
          (report.aiFeedback ?? '').trim(),
          isEnglish: isEnglish,
        ),
        'aiStrengths': localizeProductivityStrengths(
          (report.aiStrengths ?? '').trim(),
          isEnglish: isEnglish,
        ),
        'aiImprovementTips': localizeProductivityTips(
          (report.aiImprovementTips ?? '').trim(),
          isEnglish: isEnglish,
        ),
        'weeklyTrends': weeklyTrends,
      };
    } else {
      reportMap = {'hasReport': false};
    }

    final dd = todayStart.day.toString().padLeft(2, '0');
    final mm = todayStart.month.toString().padLeft(2, '0');
    final dateLabel = isEnglish
        ? '${DateTimeUtils.weekdayFullEn(todayStart).substring(0, 3)}, $dd/$mm'
        : '${DateTimeUtils.weekdayFullVi(todayStart)}, $dd/$mm';

    return {
      'isLoggedIn': true,
      'isEnglish': isEnglish,
      'dateLabel': dateLabel,
      'todayTotal': todayTotal,
      'todayCompleted': todayCompleted,
      'todayPending': todayPending,
      'overdueCount': overdueCount,
      'upcoming7DaysCount': upcoming7DaysCount,
      'todayTasks': serializedTodayTasks,
      'report': reportMap,
    };
  }

  static String _formatOnTime(double rate) {
    final normalized = rate.clamp(0.0, 100.0);
    return normalized % 1 == 0
        ? '${normalized.round()}%'
        : '${normalized.toStringAsFixed(1)}%';
  }

  static String _formatFocusDuration(int minutes, {required bool isEnglish}) {
    final safe = minutes < 0 ? 0 : minutes;
    if (safe >= 60) {
      final h = safe ~/ 60;
      final m = safe % 60;
      if (isEnglish) return m > 0 ? '${h}h ${m}m' : '${h}h';
      return m > 0 ? '${h}h ${m}p' : '${h}h';
    }
    return isEnglish ? '${safe}m' : '${safe}p';
  }

  static String _resolveStatusBadge(int score, int totalTasks, bool isEnglish) {
    if (totalTasks == 0 && score == 0) {
      return isEnglish ? 'No tasks' : 'Chưa có việc';
    }
    if (score >= 85) return isEnglish ? 'Excellent' : 'Xuất sắc';
    if (score >= 65) return isEnglish ? 'Effective' : 'Hiệu quả';
    if (score >= 40) return isEnglish ? 'Steady' : 'Ổn định';
    return isEnglish ? 'Keep going' : 'Cần tập trung';
  }

  static String _weekdayShortEn(DateTime dt) {
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return labels[(dt.weekday - 1).clamp(0, 6)];
  }
}

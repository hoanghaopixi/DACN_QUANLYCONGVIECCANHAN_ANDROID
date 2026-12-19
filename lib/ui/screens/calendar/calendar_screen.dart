import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../data/models/task_models.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/note_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../../providers/task_provider.dart';
import '../../../providers/team_provider.dart';
import '../../widgets/ai/auto_schedule_modal.dart';
import '../../widgets/common/app_animations.dart';
import '../../widgets/common/brand_logo.dart';
import '../../widgets/common/eye_lock_icon.dart';
import '../../widgets/common/google_account_link_dialog.dart';
import '../../widgets/common/notification_bell_button.dart';
import '../../widgets/common/verify_password_dialog.dart';
import '../../widgets/common/workspace_category_dialogs.dart';
import '../../widgets/task/duplicate_schedule_modal.dart';
import '../../widgets/task/schedule_invitations_modal.dart';
import '../../widgets/task/schedule_share_modal.dart';
import '../../widgets/task/task_form_modal.dart';
import '../analytics/analytics_screen.dart';
import '../tasks/eisenhower_screen.dart';
import '../team/team_workspace_screen.dart';
import '../../widgets/team/team_analytics_panel.dart';

enum CalendarViewMode { day, week, month }

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  CalendarViewMode _viewMode = CalendarViewMode.day;
  DateTime _selectedDate = DateTime.now();

  final _searchCtrl = TextEditingController();
  final _searchFocusNode = FocusNode();
  final ScrollController _dayScrollController = ScrollController();
  final GlobalKey _dayListKey = GlobalKey();
  final ScrollController _weekScrollController = ScrollController();
  final GlobalKey _weekListKey = GlobalKey();
  final Map<String, GlobalKey> _weekDayKeys = <String, GlobalKey>{};
  String _searchQuery = '';
  String _statusFilter = 'ALL'; // ALL, TODO, IN_PROGRESS, OVERDUE, COMPLETED
  int? _categoryFilterId;
  Timer? _clockTimer;
  final ValueNotifier<DateTime> _nowNotifier = ValueNotifier<DateTime>(
    DateTime.now(),
  );

  // Hold-to-drag rescheduling state
  TaskModel? _draggingTask;
  int? _hoverHour;
  int? _hoverMinute;
  String? _hoverWeekDayKey;
  Offset? _lastDragGlobalPos;
  Timer? _autoScrollTimer;
  double _autoScrollDelta = 0;
  String? _lastAutoScrolledDate;
  bool _lastAutoScrolledHadTasks = false;
  List<TaskModel>? _cachedDateIndexSource;
  HashMap<String, List<TaskModel>> _cachedTasksByDateKey =
      HashMap<String, List<TaskModel>>();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      _nowNotifier.value = DateTime.now();
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _nowNotifier.dispose();
    _autoScrollTimer?.cancel();
    _dayScrollController.dispose();
    _weekScrollController.dispose();
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool _isTaskOverdue(TaskModel t) {
    if (t.status == 'COMPLETED' || t.status == 'CANCELLED') return false;
    if (t.status == 'OVERDUE') return true;
    final end =
        DateTimeUtils.parseIsoToLocal(t.endTime) ??
        DateTimeUtils.parseIsoToLocal(t.startTime);
    if (end == null) return false;
    return end.isBefore(DateTime.now());
  }

  List<TaskModel> _applyCalendarFilters(List<TaskModel> source) {
    return source.where((t) {
      if (_statusFilter == 'TODO') {
        if (t.status != 'TODO' || _isTaskOverdue(t)) return false;
      } else if (_statusFilter == 'IN_PROGRESS') {
        if (t.status != 'IN_PROGRESS' || _isTaskOverdue(t)) return false;
      } else if (_statusFilter == 'OVERDUE') {
        if (!_isTaskOverdue(t)) return false;
      } else if (_statusFilter == 'COMPLETED') {
        if (t.status != 'COMPLETED') return false;
      }
      if (_categoryFilterId != null && t.categoryId != _categoryFilterId) {
        return false;
      }
      if (_searchQuery.trim().isNotEmpty) {
        final matchTitle = DateTimeUtils.matchesSearch(t.title, _searchQuery);
        final matchDesc = DateTimeUtils.matchesSearch(
          t.description ?? t.note ?? '',
          _searchQuery,
        );
        final matchLocation = DateTimeUtils.matchesSearch(
          t.locationName ?? '',
          _searchQuery,
        );
        if (!matchTitle && !matchDesc && !matchLocation) return false;
      }
      return true;
    }).toList();
  }

  /// Nhóm danh sách công việc theo ngày (`YYYY-MM-DD`) vào `HashMap` một lần duy nhất
  /// cho mỗi tập dữ liệu để lịch Tuần (7 ngày) và lịch Tháng (42 ô) tra cứu O(1).
  HashMap<String, List<TaskModel>> _ensureTasksByDateIndex(
    List<TaskModel> all,
  ) {
    if (identical(_cachedDateIndexSource, all)) {
      return _cachedTasksByDateKey;
    }
    final grouped = HashMap<String, List<TaskModel>>();
    for (final t in all) {
      final rawStart = t.startTime;
      if (rawStart == null || rawStart.isEmpty) continue;
      final parsed = DateTimeUtils.parseIsoToLocal(rawStart);
      if (parsed == null) continue;
      final key = DateTimeUtils.formatDateYYYYMMDD(parsed);
      (grouped[key] ??= <TaskModel>[]).add(t);
    }
    for (final dayList in grouped.values) {
      if (dayList.length > 1) {
        dayList.sort(
          (a, b) =>
              DateTimeUtils.parseTimeToMinutes(a.startTime)
                  .compareTo(DateTimeUtils.parseTimeToMinutes(b.startTime)),
        );
      }
    }
    _cachedDateIndexSource = all;
    _cachedTasksByDateKey = grouped;
    return grouped;
  }

  List<TaskModel> _tasksForDate(List<TaskModel> all, DateTime date) {
    final targetKey = DateTimeUtils.formatDateYYYYMMDD(date);
    return _ensureTasksByDateIndex(all)[targetKey] ?? const <TaskModel>[];
  }

  Future<void> _openTask(TaskModel task) async {
    final tp = context.read<TaskProvider>();
    if (task.isLocked && !tp.isTaskTemporarilyUnlocked(task.id)) {
      final ok = await showVerifyPasswordDialog(context);
      if (!ok || !mounted) return;
      if (task.id != null) {
        tp.unlockTaskTemporarily(task.id!);
        showValidationSnackBar(
          context,
          context.tr(
            'Đã hiện lịch trình "${task.title}".',
            'Revealed schedule "${task.title}".',
          ),
          isError: false,
        );
      }
      return;
    }
    if (mounted) {
      await showTaskFormModal(context, task: task);
    }
  }

  Future<void> _toggleGlobalPrivacy(TaskProvider tp) async {
    if (tp.isGlobalPrivacyUnlocked) {
      tp.clearAllTemporaryUnlocks();
      showValidationSnackBar(
        context,
        context.tr(
          'Đã khóa lại toàn bộ lịch trình riêng tư.',
          'Locked all private schedules.',
        ),
        isError: false,
      );
      return;
    }
    if (!context.read<AuthProvider>().hasPassword) {
      final linked = await showGoogleAccountLinkDialog(context);
      if (!mounted || !linked) return;
    }
    final ok = await showVerifyPasswordDialog(context);
    if (ok && mounted) {
      tp.unlockAllPrivacyTemporarily();
      showValidationSnackBar(
        context,
        context.tr(
          'Đã mở khóa toàn bộ lịch trình riêng tư.',
          'Unlocked all private schedules.',
        ),
        isError: false,
      );
    }
  }

  Future<void> _quickShiftTask(
    TaskProvider tp,
    TaskModel task,
    Duration delta,
  ) async {
    if (task.id == null) return;
    if (task.isReadOnlyShared) {
      if (mounted) {
        showValidationSnackBar(
          context,
          context.tr(
            'Bạn chỉ có quyền xem lịch trình được chia sẻ này.',
            'You only have view permission for this shared schedule.',
          ),
        );
      }
      return;
    }
    final start = DateTimeUtils.parseIsoToLocal(task.startTime);
    if (start == null) return;
    final end =
        DateTimeUtils.parseIsoToLocal(task.endTime) ??
        start.add(Duration(minutes: task.estimatedDurationMinutes ?? 60));
    final nextStart = start.add(delta);
    final nextEnd = end.add(delta);

    final startDate = DateTimeUtils.formatDateDDMMYYYY(nextStart);
    final endDate = DateTimeUtils.formatDateDDMMYYYY(nextEnd);
    final startHm =
        '${nextStart.hour.toString().padLeft(2, '0')}:${nextStart.minute.toString().padLeft(2, '0')}';
    final endHm =
        '${nextEnd.hour.toString().padLeft(2, '0')}:${nextEnd.minute.toString().padLeft(2, '0')}';

    try {
      await tp.updateTask(
        task.id!,
        task.copyWith(
          startTime: DateTimeUtils.normalizeToIsoDateTime(startDate, startHm),
          endTime: DateTimeUtils.normalizeToIsoDateTime(endDate, endHm),
        ),
      );
      if (mounted) {
        showValidationSnackBar(
          context,
          context.tr(
            'Đã dời "${task.title}" sang $startHm ($startDate).',
            'Moved "${task.title}" to $startHm ($startDate).',
          ),
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        showValidationSnackBar(
          context,
          context.errorText(ApiErrorParser.parse(e)),
        );
      }
    }
  }

  Duration _taskDuration(TaskModel task) {
    final start = DateTimeUtils.parseIsoToLocal(task.startTime);
    final end = DateTimeUtils.parseIsoToLocal(task.endTime);
    if (start != null && end != null && end.isAfter(start)) {
      return end.difference(start);
    }
    return Duration(
      minutes: (task.estimatedDurationMinutes ?? 60).clamp(15, 720),
    );
  }

  String _formatHm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  Future<void> _rescheduleTaskToSlot({
    required TaskProvider tp,
    required TaskModel task,
    required DateTime targetDate,
    required int targetHour,
    required int targetMinute,
    bool preserveTimeOfDay = false,
  }) async {
    if (task.id == null) return;
    if (task.isReadOnlyShared) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'Bạn chỉ có quyền xem lịch trình được chia sẻ này.',
                'You only have view permission for this shared schedule.',
              ),
            ),
          ),
        );
      }
      return;
    }

    final origStart = DateTimeUtils.parseIsoToLocal(task.startTime);
    final duration = _taskDuration(task);
    final nextStart = preserveTimeOfDay && origStart != null
        ? DateTime(
            targetDate.year,
            targetDate.month,
            targetDate.day,
            origStart.hour,
            origStart.minute,
          )
        : DateTime(
            targetDate.year,
            targetDate.month,
            targetDate.day,
            targetHour,
            targetMinute,
          );
    final nextEnd = nextStart.add(duration);

    if (origStart != null && origStart.isAtSameMomentAs(nextStart)) {
      return;
    }

    final prevStartIso = task.startTime;
    final prevEndIso = task.endTime;
    final startDate = DateTimeUtils.formatDateDDMMYYYY(nextStart);
    final endDate = DateTimeUtils.formatDateDDMMYYYY(nextEnd);
    final startHm = _formatHm(nextStart);
    final endHm = _formatHm(nextEnd);
    final newStartIso = DateTimeUtils.normalizeToIsoDateTime(
      startDate,
      startHm,
    );
    final newEndIso = DateTimeUtils.normalizeToIsoDateTime(endDate, endHm);

    HapticFeedback.mediumImpact();
    try {
      await tp.updateTask(
        task.id!,
        task.copyWith(startTime: newStartIso, endTime: newEndIso),
      );
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            duration: kAppNotificationDuration,
            persist: false,
            content: Text(
              context.tr(
                'Đã dời "${task.title}" sang $startHm - $endHm ($startDate)',
                'Moved "${task.title}" to $startHm - $endHm (${DateTimeUtils.formatDisplayDate(nextStart, isEnglish: true)})',
              ),
            ),
            action: SnackBarAction(
              label: context.tr('Hoàn tác', 'Undo'),
              onPressed: () {
                tp.updateTask(
                  task.id!,
                  task.copyWith(startTime: prevStartIso, endTime: prevEndIso),
                );
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.errorText(ApiErrorParser.parse(e)))),
        );
      }
    }
  }

  ScrollController? get _activeScrollController {
    if (_viewMode == CalendarViewMode.day) return _dayScrollController;
    if (_viewMode == CalendarViewMode.week) return _weekScrollController;
    return null;
  }

  GlobalKey? get _activeScrollListKey {
    if (_viewMode == CalendarViewMode.day) return _dayListKey;
    if (_viewMode == CalendarViewMode.week) return _weekListKey;
    return null;
  }

  ({int hour, int minute})? _resolveDaySlotFromGlobalPos(Offset globalPos) {
    if (!_dayScrollController.hasClients) return null;
    final renderObj = _dayListKey.currentContext?.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return null;
    final viewportTop = renderObj.localToGlobal(Offset.zero).dy;
    // SingleChildScrollView top padding is 4.0
    final canvasY =
        (globalPos.dy - viewportTop) + _dayScrollController.offset - 4.0;
    final relY = (canvasY - kCalendarTimelineTopPadding).clamp(
      0.0,
      kCalendarTimelineTotalHeight - 1.0,
    );
    final slotIndex =
        (relY / kCalendarQuarterSlotHeight).floor().clamp(0, 95);
    return (hour: slotIndex ~/ 4, minute: (slotIndex % 4) * 15);
  }

  String? _resolveWeekDayKeyFromGlobalPos(Offset globalPos) {
    for (final entry in _weekDayKeys.entries) {
      final box = entry.value.currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        final topLeft = box.localToGlobal(Offset.zero);
        if (globalPos.dy >= topLeft.dy &&
            globalPos.dy <= topLeft.dy + box.size.height) {
          return entry.key;
        }
      }
    }
    return null;
  }

  void _syncHoverFromGlobalPos(Offset globalPos) {
    if (_draggingTask == null) return;
    if (_viewMode == CalendarViewMode.day) {
      final renderObj = _dayListKey.currentContext?.findRenderObject();
      if (renderObj is! RenderBox || !renderObj.hasSize) return;
      final viewportTop = renderObj.localToGlobal(Offset.zero).dy;
      final viewportBottom = viewportTop + renderObj.size.height;
      if (globalPos.dy < viewportTop || globalPos.dy > viewportBottom) return;

      final slot = _resolveDaySlotFromGlobalPos(globalPos);
      if (slot != null &&
          (_hoverHour != slot.hour || _hoverMinute != slot.minute)) {
        HapticFeedback.selectionClick();
        setState(() {
          _hoverHour = slot.hour;
          _hoverMinute = slot.minute;
        });
      }
    } else if (_viewMode == CalendarViewMode.week) {
      final dayKey = _resolveWeekDayKeyFromGlobalPos(globalPos);
      if (dayKey != null && _hoverWeekDayKey != dayKey) {
        HapticFeedback.selectionClick();
        setState(() => _hoverWeekDayKey = dayKey);
      }
    }
  }

  void _updateAutoScroll(Offset globalPos) {
    _lastDragGlobalPos = globalPos;
    final ctrl = _activeScrollController;
    final listKey = _activeScrollListKey;
    if (ctrl == null || listKey == null || !ctrl.hasClients) return;
    final renderObj = listKey.currentContext?.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return;

    final boxTopLeft = renderObj.localToGlobal(Offset.zero);
    final topEdge = boxTopLeft.dy;
    final bottomEdge = boxTopLeft.dy + renderObj.size.height;
    // Subtract overlaid bottom nav / safe-area padding so the scroll hot zone
    // sits in the visible area just above the bottom bar and FAB.
    final bottomOverlayClearance = math.min(
      MediaQuery.paddingOf(context).bottom,
      renderObj.size.height * 0.35,
    );
    final visibleBottomEdge = bottomEdge - bottomOverlayClearance;

    const topHotZone = 104.0;
    const bottomHotZone = 112.0;
    const maxScrollSpeed = 18.0;

    if (globalPos.dy < topEdge + topHotZone) {
      final ratio = ((topEdge + topHotZone - globalPos.dy) / topHotZone).clamp(
        0.25,
        1.0,
      );
      _autoScrollDelta = -maxScrollSpeed * ratio;
      _ensureAutoScrollRunning();
    } else if (globalPos.dy > visibleBottomEdge - bottomHotZone) {
      final ratio =
          ((globalPos.dy - (visibleBottomEdge - bottomHotZone)) / bottomHotZone)
              .clamp(0.25, 1.0);
      _autoScrollDelta = maxScrollSpeed * ratio;
      _ensureAutoScrollRunning();
    } else {
      _stopAutoScroll();
    }
  }

  void _ensureAutoScrollRunning() {
    if (_autoScrollTimer != null) return;
    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      final ctrl = _activeScrollController;
      if (ctrl == null || !ctrl.hasClients || _autoScrollDelta == 0) {
        _stopAutoScroll();
        return;
      }
      final pos = ctrl.position;
      final next = (pos.pixels + _autoScrollDelta).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      if (next != pos.pixels) {
        ctrl.jumpTo(next);
        if (_lastDragGlobalPos != null && _draggingTask != null && mounted) {
          if (_viewMode == CalendarViewMode.day) {
            _syncHoverFromGlobalPos(_lastDragGlobalPos!);
          } else if (_viewMode == CalendarViewMode.week) {
            final pointer = _lastDragGlobalPos!;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _draggingTask != null) {
                _syncHoverFromGlobalPos(pointer);
              }
            });
          }
        }
      }
    });
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    _autoScrollDelta = 0;
  }

  void _clearDragState() {
    _stopAutoScroll();
    _lastDragGlobalPos = null;
    if (_draggingTask != null ||
        _hoverHour != null ||
        _hoverMinute != null ||
        _hoverWeekDayKey != null) {
      setState(() {
        _draggingTask = null;
        _hoverHour = null;
        _hoverMinute = null;
        _hoverWeekDayKey = null;
      });
    }
  }

  void _maybeInitialScrollToDayTasks(List<TaskModel> dayTasks) {
    if (_viewMode != CalendarViewMode.day || _draggingTask != null) return;
    final dateKey = DateTimeUtils.formatDateYYYYMMDD(_selectedDate);
    final hasTasks = dayTasks.isNotEmpty;
    final shouldScroll =
        _lastAutoScrolledDate != dateKey ||
        (!_lastAutoScrolledHadTasks && hasTasks);
    if (!shouldScroll) return;

    _lastAutoScrolledDate = dateKey;
    _lastAutoScrolledHadTasks = hasTasks;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_dayScrollController.hasClients) return;
      final now = DateTime.now();
      final isToday = DateTimeUtils.formatDateYYYYMMDD(now) == dateKey;
      double targetMinute;
      if (isToday) {
        // Đặt thanh thời gian hiện tại (màu đỏ) ở khoảng 1/3 phía trên màn hình
        targetMinute = (now.hour * 60 + now.minute - 90)
            .clamp(0, 21 * 60)
            .toDouble();
      } else if (dayTasks.isNotEmpty) {
        final firstMin = DateTimeUtils.parseTimeToMinutes(
          dayTasks.first.startTime,
        );
        targetMinute = (firstMin - 45).clamp(0, 21 * 60).toDouble();
      } else {
        targetMinute = 7 * 60.0;
      }
      final targetOffset =
          (kCalendarTimelineTopPadding + targetMinute * kCalendarPxPerMinute)
              .clamp(0.0, _dayScrollController.position.maxScrollExtent);
      _dayScrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _shiftDate(int delta) {
    setState(() {
      switch (_viewMode) {
        case CalendarViewMode.day:
          _selectedDate = _selectedDate.add(Duration(days: delta));
          break;
        case CalendarViewMode.week:
          _selectedDate = _selectedDate.add(Duration(days: delta * 7));
          break;
        case CalendarViewMode.month:
          final targetMonthFirst = DateTime(
            _selectedDate.year,
            _selectedDate.month + delta,
            1,
          );
          final maxDays = DateTime(
            targetMonthFirst.year,
            targetMonthFirst.month + 1,
            0,
          ).day;
          _selectedDate = DateTime(
            targetMonthFirst.year,
            targetMonthFirst.month,
            _selectedDate.day.clamp(1, maxDays),
          );
          break;
      }
    });
  }

  DateTime _mondayOf(DateTime d) {
    final dayOnly = DateTime(d.year, d.month, d.day);
    return dayOnly.subtract(Duration(days: dayOnly.weekday - 1));
  }

  String _formatActiveDateHeaderLabel(bool isEnglish) {
    switch (_viewMode) {
      case CalendarViewMode.day:
        final weekday = isEnglish
            ? DateTimeUtils.weekdayFullEn(_selectedDate)
            : DateTimeUtils.weekdayFullVi(_selectedDate);
        return '$weekday, ${DateTimeUtils.formatDisplayDate(_selectedDate, isEnglish: isEnglish)}';
      case CalendarViewMode.week:
        final monday = _mondayOf(_selectedDate);
        final sunday = DateTime(monday.year, monday.month, monday.day + 6);
        return '${DateTimeUtils.formatDisplayDate(monday, isEnglish: isEnglish)} – ${DateTimeUtils.formatDisplayDate(sunday, isEnglish: isEnglish)}';
      case CalendarViewMode.month:
        final mm = _selectedDate.month.toString().padLeft(2, '0');
        return isEnglish
            ? DateTimeUtils.formatEnglishMonth(_selectedDate)
            : 'Tháng $mm/${_selectedDate.year}';
    }
  }

  bool _isAwayFromCurrentPeriod() {
    final now = DateTime.now();
    switch (_viewMode) {
      case CalendarViewMode.day:
        return DateTimeUtils.formatDateYYYYMMDD(_selectedDate) !=
            DateTimeUtils.formatDateYYYYMMDD(now);
      case CalendarViewMode.week:
        return DateTimeUtils.formatDateYYYYMMDD(_mondayOf(_selectedDate)) !=
            DateTimeUtils.formatDateYYYYMMDD(_mondayOf(now));
      case CalendarViewMode.month:
        return _selectedDate.year != now.year ||
            _selectedDate.month != now.month;
    }
  }

  String _resetPeriodLabel(bool isEnglish) {
    switch (_viewMode) {
      case CalendarViewMode.day:
        return isEnglish ? 'Today' : 'Hôm nay';
      case CalendarViewMode.week:
        return isEnglish ? 'This week' : 'Tuần này';
      case CalendarViewMode.month:
        return isEnglish ? 'This month' : 'Tháng này';
    }
  }

  Future<void> _openCalendarDateSelector() async {
    final picked = await showSmoothBottomSheet<DateTime>(
      context: context,
      builder: (_) => _CalendarDatePickerSheet(
        initialDate: _selectedDate,
        viewMode: _viewMode,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  _WeekStats _computeWeekStats(List<TaskModel> tasks) {
    final monday = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    ).subtract(Duration(days: _selectedDate.weekday - 1));
    final sundayEnd = DateTime(
      monday.year,
      monday.month,
      monday.day + 6,
      23,
      59,
      59,
    );

    final weekTasks = tasks.where((t) {
      final s = DateTimeUtils.parseIsoToLocal(t.startTime);
      if (s == null) return false;
      final e = DateTimeUtils.parseIsoToLocal(t.endTime) ?? s;
      return !e.isBefore(monday) && !s.isAfter(sundayEnd);
    }).toList();

    final completed = weekTasks.where((t) => t.status == 'COMPLETED').length;
    var focusMinutes = 0;
    for (final t in weekTasks) {
      final s = DateTimeUtils.parseIsoToLocal(t.startTime);
      final e = DateTimeUtils.parseIsoToLocal(t.endTime);
      if (s != null && e != null && e.isAfter(s)) {
        focusMinutes += e.difference(s).inMinutes;
      } else {
        focusMinutes += t.estimatedDurationMinutes ?? 30;
      }
    }

    var freeSlots = 0;
    var freeMinutes = 0;
    for (var i = 0; i < 7; i++) {
      final dayStart = DateTime(
        monday.year,
        monday.month,
        monday.day + i,
        8,
        0,
      );
      final dayEnd = DateTime(monday.year, monday.month, monday.day + i, 21, 0);
      final intervals = <({DateTime s, DateTime e})>[];
      for (final t in weekTasks) {
        final s = DateTimeUtils.parseIsoToLocal(t.startTime);
        final e = DateTimeUtils.parseIsoToLocal(t.endTime);
        if (s == null || e == null) continue;
        final clampedS = s.isBefore(dayStart) ? dayStart : s;
        final clampedE = e.isAfter(dayEnd) ? dayEnd : e;
        if (clampedE.isAfter(clampedS)) {
          intervals.add((s: clampedS, e: clampedE));
        }
      }
      intervals.sort((a, b) => a.s.compareTo(b.s));
      final merged = <({DateTime s, DateTime e})>[];
      for (final iv in intervals) {
        if (merged.isEmpty) {
          merged.add(iv);
        } else {
          final last = merged.last;
          if (!iv.s.isAfter(last.e)) {
            merged[merged.length - 1] = (
              s: last.s,
              e: iv.e.isAfter(last.e) ? iv.e : last.e,
            );
          } else {
            merged.add(iv);
          }
        }
      }
      var cursor = dayStart;
      for (final m in merged) {
        final gap = m.s.difference(cursor).inMinutes;
        if (gap > 0) {
          freeMinutes += gap;
          if (gap >= 60) freeSlots += (gap ~/ 90).clamp(1, 12);
        }
        if (m.e.isAfter(cursor)) cursor = m.e;
      }
      final tail = dayEnd.difference(cursor).inMinutes;
      if (tail > 0) {
        freeMinutes += tail;
        if (tail >= 60) freeSlots += (tail ~/ 90).clamp(1, 12);
      }
    }

    return _WeekStats(
      total: weekTasks.length,
      completed: completed,
      focusHours: double.parse((focusMinutes / 60).toStringAsFixed(1)),
      freeSlots: freeSlots,
      freeHours: double.parse((freeMinutes / 60).toStringAsFixed(1)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final isTeamMode = context.select<TeamProvider, bool>((t) => t.isTeamMode);
    final pendingInvitationCount = context.select<NotificationProvider, int>(
      (n) => n.pendingInvitationCount,
    );

    final workspaceTasks = tp.filteredTasks;
    final tasks = _applyCalendarFilters(workspaceTasks);
    final keyboardOpen = KeyboardVisibilityScope.isOpen(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Scaffold already reserves viewPadding.bottom + 16dp FAB margin, so only
    // add the floating bottom nav bar height above the system bar.
    final fabBottomPadding =
        (bottomInset - MediaQuery.viewPaddingOf(context).bottom - 6.0).clamp(
          0.0,
          bottomInset,
        );

    final hasFilterChipActive =
        _statusFilter != 'ALL' || _categoryFilterId != null;
    final hasSearchQuery = _searchQuery.trim().isNotEmpty;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          // Row 1 (Neo cố định): Nút 3 gạch không nền (mở Panel trái) + Thanh tìm kiếm có Logo + Chuông không nền
          if (!isTeamMode)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: tp.isEnglish
                            ? 'Open tools panel'
                            : 'Mở bảng công cụ',
                        onPressed: _openCalendarToolsPanel,
                        icon: Icon(
                          Icons.menu_rounded,
                          size: 23,
                          color: palette.textPrimary,
                        ),
                      ),
                      if (pendingInvitationCount > 0 || hasFilterChipActive)
                        Positioned(
                          right: 6,
                          top: 6,
                          child: IgnorePointer(
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: pendingInvitationCount > 0
                                    ? palette.warning
                                    : palette.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.only(left: 7, right: 4),
                      decoration: BoxDecoration(
                        color: palette.glassSurface.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: hasSearchQuery
                              ? palette.primary.withValues(alpha: 0.60)
                              : palette.glassBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          const BrandFavicon(size: 26, borderRadius: 13),
                          const SizedBox(width: 9),
                          Expanded(
                            child: TextField(
                              controller: _searchCtrl,
                              focusNode: _searchFocusNode,
                              onChanged: (v) =>
                                  setState(() => _searchQuery = v),
                              textInputAction: TextInputAction.search,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: palette.textPrimary,
                                fontWeight: FontWeight.w500,
                              ),
                              decoration: InputDecoration(
                                hintText: tp.isEnglish
                                    ? 'Search tasks...'
                                    : 'Tìm kiếm công việc...',
                                hintStyle: TextStyle(
                                  fontSize: 13.2,
                                  color: palette.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                                filled: false,
                                fillColor: Colors.transparent,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                          if (hasSearchQuery)
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                                dismissKeyboard(context);
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ),
                          InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _searchFocusNode.requestFocus(),
                            child: SizedBox(
                              width: 34,
                              height: 34,
                              child: Icon(
                                Icons.search_rounded,
                                size: 20,
                                color: hasSearchQuery
                                    ? palette.primary
                                    : palette.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const NotificationBellButton(boxed: false, size: 40),
                ],
              ),
            ),

          // Phần thân trượt ngang siêu mượt (giữ nguyên state & RepaintBoundary của cả Cá nhân và Đội nhóm)
          Expanded(
            child: AnimatedIndexedStack(
              index: isTeamMode ? 1 : 0,
              duration: const Duration(milliseconds: 280),
              children: [
                Scaffold(
                  resizeToAvoidBottomInset: false,
                  backgroundColor: Colors.transparent,
                  floatingActionButton: keyboardOpen
                      ? null
                      : Padding(
                          padding: EdgeInsets.only(bottom: fabBottomPadding),
                          child: TapScaleEffect(
                            pressedScale: 0.94,
                            child: FloatingActionButton(
                              tooltip: tp.isEnglish ? 'Add event' : 'Thêm lịch',
                              backgroundColor: palette.primary,
                              foregroundColor: palette.onPrimary,
                              onPressed: () => showTaskFormModal(
                                context,
                                initialDate: _selectedDate,
                              ),
                              child: const Icon(Icons.add_rounded, size: 28),
                            ),
                          ),
                        ),
                  body: Stack(
                    children: [
                      Column(
                        children: [
                          // Chip báo ngắn gọn chỉ hiện khi đang bật lọc trạng thái/phân loại trong panel trái
                          if (!hasSearchQuery && hasFilterChipActive)
                            _buildActiveFilterBanner(tp, palette),

                          // Row 4: Unified Date Navigation + View Mode Card
                          Container(
                            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: palette.glassSurface.withValues(
                                alpha: 0.92,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: palette.glassBorder),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    _miniSquareBtn(
                                      palette: palette,
                                      icon: Icons.chevron_left_rounded,
                                      tooltip: tp.isEnglish
                                          ? 'Previous'
                                          : 'Trước',
                                      onTap: () => _shiftDate(-1),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Flexible(
                                            child: TapScaleEffect(
                                              pressedScale: 0.97,
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                onTap:
                                                    _openCalendarDateSelector,
                                                child: SizedBox(
                                                  height: 36,
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 8,
                                                        ),
                                                    child: SmoothAnimatedSwitcher(
                                                      duration: const Duration(
                                                        milliseconds: 220,
                                                      ),
                                                      slideBegin: const Offset(
                                                        0,
                                                        0.14,
                                                      ),
                                                      child: FittedBox(
                                                        key: ValueKey<String>(
                                                          '${_viewMode.name}_${_formatActiveDateHeaderLabel(tp.isEnglish)}',
                                                        ),
                                                        fit: BoxFit.scaleDown,
                                                        alignment:
                                                            Alignment.center,
                                                        child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Text(
                                                              _formatActiveDateHeaderLabel(
                                                                tp.isEnglish,
                                                              ),
                                                              style: TextStyle(
                                                                color: palette
                                                                    .textPrimary,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                fontSize: 14.5,
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                              width: 4,
                                                            ),
                                                            Icon(
                                                              Icons
                                                                  .keyboard_arrow_down_rounded,
                                                              size: 17,
                                                              color: palette
                                                                  .textSecondary,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          SmoothExpandable(
                                            axis: Axis.horizontal,
                                            expanded:
                                                _isAwayFromCurrentPeriod(),
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                left: 6,
                                              ),
                                              child: TapScaleEffect(
                                                pressedScale: 0.93,
                                                child: SizedBox(
                                                  height: 36,
                                                  child: TextButton(
                                                    style: TextButton.styleFrom(
                                                      minimumSize: const Size(
                                                        0,
                                                        36,
                                                      ),
                                                      tapTargetSize:
                                                          MaterialTapTargetSize
                                                              .shrinkWrap,
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 10,
                                                          ),
                                                      backgroundColor: palette
                                                          .primary
                                                          .withValues(
                                                            alpha: 0.12,
                                                          ),
                                                      shape: RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              10,
                                                            ),
                                                        side: BorderSide(
                                                          color: palette.primary
                                                              .withValues(
                                                                alpha: 0.35,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                    onPressed: () {
                                                      final now =
                                                          DateTime.now();
                                                      _nowNotifier.value = now;
                                                      setState(() {
                                                        _selectedDate = now;
                                                        _lastAutoScrolledDate =
                                                            null;
                                                      });
                                                    },
                                                    child: Text(
                                                      _resetPeriodLabel(
                                                        tp.isEnglish,
                                                      ),
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: palette.primary,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _miniSquareBtn(
                                      palette: palette,
                                      icon: Icons.chevron_right_rounded,
                                      tooltip: tp.isEnglish ? 'Next' : 'Sau',
                                      onTap: () => _shiftDate(1),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  height: 38,
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    color: palette.bgMid.withValues(
                                      alpha: 0.65,
                                    ),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Stack(
                                    children: [
                                      AnimatedAlign(
                                        duration: const Duration(
                                          milliseconds: 240,
                                        ),
                                        curve: Curves.easeOutCubic,
                                        alignment:
                                            _viewMode == CalendarViewMode.day
                                            ? Alignment.centerLeft
                                            : _viewMode == CalendarViewMode.week
                                            ? Alignment.center
                                            : Alignment.centerRight,
                                        child: FractionallySizedBox(
                                          widthFactor: 1 / 3,
                                          heightFactor: 1.0,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: palette.primary,
                                              borderRadius:
                                                  BorderRadius.circular(8.5),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Row(
                                        children: [
                                          _viewModeTab(
                                            CalendarViewMode.day,
                                            tp.isEnglish ? 'Day' : 'Ngày',
                                            palette,
                                          ),
                                          _viewModeTab(
                                            CalendarViewMode.week,
                                            tp.isEnglish ? 'Week' : 'Tuần',
                                            palette,
                                          ),
                                          _viewModeTab(
                                            CalendarViewMode.month,
                                            tp.isEnglish ? 'Month' : 'Tháng',
                                            palette,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          Expanded(
                            child: RefreshIndicator(
                              onRefresh: () => tp.fetchAllData(silent: false),
                              child: SmoothAnimatedSwitcher(
                                child: KeyedSubtree(
                                  key: ValueKey(_viewMode),
                                  child: _viewMode == CalendarViewMode.day
                                      ? _buildDayTimetable(tasks, tp, palette)
                                      : _viewMode == CalendarViewMode.week
                                      ? _buildWeekView(tasks, tp, palette)
                                      : _buildMonthView(tasks, tp, palette),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      // Bảng kết quả tìm kiếm realtime hiện nổi độc lập bên trên, không đẩy thanh chọn ngày xuống
                      if (hasSearchQuery) ...[
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                              dismissKeyboard(context);
                            },
                            child: ColoredBox(
                              color: Colors.black.withValues(
                                alpha: palette.isDark ? 0.36 : 0.14,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: _buildRealtimeSearchResults(
                            tasks,
                            tp,
                            palette,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                TeamWorkspaceScreen(onOpenMenu: _openCalendarToolsPanel),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statMini(
    String label,
    String value,
    Color color,
    SmartTaskPalette palette,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(color: palette.textSecondary, fontSize: 10.5),
            ),
          ),
        ],
      ),
    );
  }

  String _statusLabelLocalized(String code, bool isEnglish) {
    switch (code) {
      case 'TODO':
        return isEnglish ? 'To do' : 'Cần làm';
      case 'IN_PROGRESS':
        return isEnglish ? 'In progress' : 'Đang làm';
      case 'OVERDUE':
        return isEnglish ? 'Overdue' : 'Quá hạn';
      case 'COMPLETED':
        return isEnglish ? 'Completed' : 'Hoàn thành';
      default:
        return isEnglish ? 'All' : 'Tất cả';
    }
  }

  Widget _buildActiveFilterBanner(TaskProvider tp, SmartTaskPalette palette) {
    final rawCatName = tp.findCategoryById(_categoryFilterId)?.name;
    final catName = rawCatName == null
        ? null
        : AppStrings.of(context).builtInCategoryName(rawCatName);
    final parts = <String>[
      if (_statusFilter != 'ALL')
        _statusLabelLocalized(_statusFilter, tp.isEnglish),
      ?catName,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: palette.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.primary.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(Icons.filter_alt_outlined, size: 15, color: palette.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                tp.isEnglish
                    ? 'Filtered: ${parts.join(' • ')}'
                    : 'Đang lọc: ${parts.join(' • ')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            GestureDetector(
              onTap: () => setState(() {
                _statusFilter = 'ALL';
                _categoryFilterId = null;
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  tp.isEnglish ? 'Clear filter' : 'Xóa lọc',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRealtimeSearchResults(
    List<TaskModel> matches,
    TaskProvider tp,
    SmartTaskPalette palette,
  ) {
    final sorted = List<TaskModel>.from(matches)
      ..sort((a, b) {
        final aDone = a.status == 'COMPLETED' ? 1 : 0;
        final bDone = b.status == 'COMPLETED' ? 1 : 0;
        if (aDone != bDone) return aDone.compareTo(bDone);
        final aDate = DateTimeUtils.parseIsoToLocal(a.startTime);
        final bDate = DateTimeUtils.parseIsoToLocal(b.startTime);
        if (aDate == null && bDate == null) return 0;
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        return bDate.compareTo(aDate);
      });

    return Container(
      key: const Key('calendar_realtime_search_overlay'),
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      constraints: const BoxConstraints(maxHeight: 320),
      decoration: BoxDecoration(
        color: palette.glassSurface.withValues(alpha: 0.99),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.primary.withValues(alpha: 0.48)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: palette.isDark ? 0.46 : 0.16),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 15, color: palette.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    tp.isEnglish
                        ? 'Matching tasks (${sorted.length})'
                        : 'Công việc liên quan (${sorted.length})',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _searchQuery = '');
                    dismissKeyboard(context);
                  },
                  child: Text(
                    tp.isEnglish ? 'Clear' : 'Đóng',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: palette.glassBorder),
          if (sorted.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              child: Text(
                tp.isEnglish
                    ? 'No tasks match "$_searchQuery".'
                    : 'Không tìm thấy công việc phù hợp với "$_searchQuery".',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.textSecondary, fontSize: 12.5),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: sorted.length > 20 ? 20 : sorted.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  indent: 12,
                  endIndent: 12,
                  color: palette.glassBorder.withValues(alpha: 0.55),
                ),
                itemBuilder: (_, idx) {
                  final t = sorted[idx];
                  final masked =
                      t.isLocked && !tp.isTaskTemporarilyUnlocked(t.id);
                  final catColor = tp.resolveTaskCategoryColor(t);
                  final startDt = DateTimeUtils.parseIsoToLocal(t.startTime);
                  final endDt = DateTimeUtils.parseIsoToLocal(t.endTime);
                  final isOverdue = _isTaskOverdue(t);
                  final isDone = t.status == 'COMPLETED';

                  String timeText;
                  if (startDt != null) {
                    final dateStr = DateTimeUtils.formatDisplayDate(
                      startDt,
                      isEnglish: tp.isEnglish,
                    );
                    final startHm = _formatHm(startDt);
                    final endHm = endDt != null ? ' - ${_formatHm(endDt)}' : '';
                    timeText = '$dateStr • $startHm$endHm';
                  } else {
                    timeText = tp.isEnglish
                        ? 'Unscheduled'
                        : 'Chưa xếp thời gian';
                  }

                  final statusColor = isDone
                      ? palette.success
                      : (isOverdue ? palette.danger : palette.primary);
                  final statusText = isDone
                      ? (tp.isEnglish ? 'Done' : 'Xong')
                      : (isOverdue
                            ? (tp.isEnglish ? 'Overdue' : 'Quá hạn')
                            : (t.status == 'IN_PROGRESS'
                                  ? (tp.isEnglish ? 'In progress' : 'Đang làm')
                                  : (tp.isEnglish ? 'To do' : 'Cần làm')));

                  return InkWell(
                    onTap: () {
                      _searchFocusNode.unfocus();
                      if (startDt != null) {
                        setState(() {
                          _selectedDate = DateTime(
                            startDt.year,
                            startDt.month,
                            startDt.day,
                          );
                        });
                      }
                      _openTask(t);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: catColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  masked
                                      ? (tp.isEnglish
                                            ? '🔒 Private task'
                                            : '🔒 Công việc riêng tư')
                                      : t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    decoration: isDone
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  timeText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 11.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              statusText,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (startDt != null) ...[
                            const SizedBox(width: 4),
                            Tooltip(
                              message: tp.isEnglish
                                  ? 'View on calendar'
                                  : 'Xem trên lịch',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  _searchCtrl.clear();
                                  _searchFocusNode.unfocus();
                                  setState(() {
                                    _searchQuery = '';
                                    _selectedDate = DateTime(
                                      startDt.year,
                                      startDt.month,
                                      startDt.day,
                                    );
                                    _viewMode = CalendarViewMode.day;
                                  });
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(5),
                                  child: Icon(
                                    Icons.event_available_rounded,
                                    size: 17,
                                    color: palette.primary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openCalendarToolsPanel() async {
    FocusScope.of(context).unfocus();
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: context.tr('Đóng bảng công cụ', 'Close tools panel'),
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (dialogCtx, _, _) {
        return Align(
          alignment: Alignment.centerLeft,
          child: StatefulBuilder(
            builder: (panelCtx, setPanelState) {
              final palette = panelCtx.palette;
              final tp = panelCtx.watch<TaskProvider>();
              final isTeamMode = panelCtx.select<TeamProvider, bool>(
                (t) => t.isTeamMode,
              );
              final pendingInvitationCount = panelCtx
                  .select<NotificationProvider, int>(
                    (n) => n.pendingInvitationCount,
                  );
              final weekStats = _computeWeekStats(tp.filteredTasks);
              final screenW = MediaQuery.sizeOf(panelCtx).width;
              final panelWidth = math.min(324.0, screenW * 0.84);
              final hasPanelFilters =
                  _statusFilter != 'ALL' || _categoryFilterId != null;

              void closePanel() => Navigator.of(dialogCtx).pop();

              Widget panelStatusChip(String code, String label) {
                final sel = _statusFilter == code;
                return ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text(label, style: const TextStyle(fontSize: 11.5)),
                  selected: sel,
                  selectedColor: palette.primary.withValues(alpha: 0.22),
                  onSelected: (_) {
                    setState(() => _statusFilter = code);
                    setPanelState(() {});
                  },
                );
              }

              return GestureDetector(
                onHorizontalDragEnd: (details) {
                  if ((details.primaryVelocity ?? 0) < -260) {
                    closePanel();
                  }
                },
                child: RepaintBoundary(
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      width: panelWidth,
                      height: double.infinity,
                      decoration: BoxDecoration(
                        color: palette.glassSurface.withValues(alpha: 0.98),
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(24),
                        ),
                        border: Border(
                          right: BorderSide(color: palette.glassBorder),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: palette.isDark ? 0.44 : 0.16,
                            ),
                            blurRadius: 24,
                            offset: const Offset(6, 0),
                          ),
                        ],
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Header gọn nhẹ của Panel trái: [<] Công cụ lịch + đổi giao diện
                            Padding(
                              padding: const EdgeInsets.fromLTRB(6, 8, 8, 6),
                              child: Row(
                                children: [
                                  IconButton(
                                    tooltip: tp.isEnglish ? 'Close' : 'Đóng',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: closePanel,
                                    icon: Icon(
                                      Icons.chevron_left_rounded,
                                      size: 26,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      tp.isEnglish
                                          ? 'Calendar tools'
                                          : 'Công cụ lịch',
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: tp.isDarkTheme
                                        ? (tp.isEnglish
                                              ? 'Switch to Light theme'
                                              : 'Chuyển sang Giao diện Sáng')
                                        : (tp.isEnglish
                                              ? 'Switch to Dark theme'
                                              : 'Chuyển sang Giao diện Tối'),
                                    visualDensity: VisualDensity.compact,
                                    onPressed: tp.toggleTheme,
                                    icon: SmoothIconSwap(
                                      child: Icon(
                                        tp.isDarkTheme
                                            ? Icons.wb_sunny_outlined
                                            : Icons.dark_mode_outlined,
                                        key: ValueKey<bool>(tp.isDarkTheme),
                                        size: 19,
                                        color: palette.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // 1. Thanh trượt Cá nhân | Đội nhóm
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                              child: Container(
                                height: 44,
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: palette.bgMid.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: palette.glassBorder,
                                  ),
                                ),
                                child: Stack(
                                  children: [
                                    AnimatedAlign(
                                      duration: const Duration(
                                        milliseconds: 260,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      alignment: isTeamMode
                                          ? Alignment.centerRight
                                          : Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor: 0.5,
                                        heightFactor: 1.0,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: palette.primary,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: palette.primary
                                                    .withValues(alpha: 0.28),
                                                blurRadius: 8,
                                                offset: const Offset(0, 2),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _scopePill(
                                            label: tp.isEnglish
                                                ? 'Personal'
                                                : 'Cá nhân',
                                            icon: Icons.person_outline_rounded,
                                            active: !isTeamMode,
                                            onTap: () {
                                              if (isTeamMode) {
                                                panelCtx
                                                    .read<TeamProvider>()
                                                    .setTeamMode(false);
                                                closePanel();
                                              }
                                            },
                                          ),
                                        ),
                                        Expanded(
                                          child: _scopePill(
                                            label: tp.isEnglish
                                                ? 'Team'
                                                : 'Đội nhóm',
                                            icon: Icons.groups_outlined,
                                            active: isTeamMode,
                                            onTap: () {
                                              if (!isTeamMode) {
                                                panelCtx
                                                    .read<TeamProvider>()
                                                    .setTeamMode(true);
                                                closePanel();
                                              }
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // 2. Chọn Không gian làm việc (dạng outlined floating-label giống ảnh mẫu)
                            if (!isTeamMode)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  0,
                                  14,
                                  10,
                                ),
                                child: WorkspaceSelectorBar(
                                  onWorkspaceChanged: (wsId) {
                                    panelCtx.read<NoteProvider>().fetchNotes(
                                      workspaceId: wsId,
                                    );
                                  },
                                ),
                              ),

                            // Personal calendar actions.
                            if (!isTeamMode)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _HorizontalFadeScrollStrip(
                                  key: const Key('calendar_panel_action_strip'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 4,
                                  ),
                                  children: [
                                    if (!isTeamMode)
                                      _panelQuickIconTile(
                                        palette: palette,
                                        icon: tp.isGlobalPrivacyUnlocked
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        iconColor: tp.isGlobalPrivacyUnlocked
                                            ? palette.primary
                                            : palette.warning,
                                        active: tp.isGlobalPrivacyUnlocked,
                                        label: tp.isGlobalPrivacyUnlocked
                                            ? (tp.isEnglish
                                                  ? 'Hide\nlocked'
                                                  : 'Ẩn lịch\nkhóa')
                                            : (tp.isEnglish
                                                  ? 'Show\nlocked'
                                                  : 'Hiện lịch\nkhóa'),
                                        onTap: () {
                                          closePanel();
                                          _toggleGlobalPrivacy(tp);
                                        },
                                      ),
                                    _panelQuickIconTile(
                                      palette: palette,
                                      icon: Icons.auto_fix_high_rounded,
                                      iconColor: palette.primary,
                                      label: tp.isEnglish
                                          ? 'Auto\nschedule'
                                          : 'Xếp lịch\ntự động',
                                      onTap: () {
                                        closePanel();
                                        if (!mounted) return;
                                        showAutoScheduleModal(
                                          context,
                                          initialDate: _selectedDate,
                                        );
                                      },
                                    ),
                                    _panelQuickIconTile(
                                      palette: palette,
                                      icon: Icons.grid_view_rounded,
                                      iconColor: palette.purple,
                                      label: tp.isEnglish
                                          ? 'Priority\nmatrix'
                                          : 'Ma trận\nưu tiên',
                                      onTap: () {
                                        closePanel();
                                        if (!mounted) return;
                                        pushSmoothPage(
                                          context,
                                          const EisenhowerScreen(),
                                        );
                                      },
                                    ),
                                    _panelQuickIconTile(
                                      palette: palette,
                                      icon: Icons.bar_chart_rounded,
                                      iconColor: palette.info,
                                      label: tp.isEnglish
                                          ? 'Stats'
                                          : 'Năng suất',
                                      onTap: () {
                                        closePanel();
                                        if (!mounted) return;
                                        pushSmoothPage(
                                          context,
                                          const AnalyticsScreen(),
                                        );
                                      },
                                    ),
                                    _panelQuickIconTile(
                                      palette: palette,
                                      icon: Icons.mail_outline_rounded,
                                      iconColor: palette.warning,
                                      label: tp.isEnglish
                                          ? 'Invites'
                                          : 'Lời mời',
                                      badgeCount: pendingInvitationCount,
                                      onTap: () {
                                        closePanel();
                                        if (!mounted) return;
                                        showScheduleInvitationsModal(context);
                                      },
                                    ),
                                  ],
                                ),
                              ),

                            // 3. Khu vực giữa cuộn độc lập: Lọc trạng thái + Phân loại + Không gian
                            Expanded(
                              child: isTeamMode
                                  ? const TeamAnalyticsPanel(
                                      key: Key('calendar_panel_team_analytics'),
                                    )
                                  : SingleChildScrollView(
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        2,
                                        14,
                                        16,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          if (!isTeamMode) ...[
                                            Container(
                                              padding: const EdgeInsets.all(12),
                                              decoration: BoxDecoration(
                                                color: palette.bgMid.withValues(
                                                  alpha: 0.48,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                border: Border.all(
                                                  color: palette.glassBorder
                                                      .withValues(alpha: 0.7),
                                                ),
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Expanded(
                                                        child: Text(
                                                          tp.isEnglish
                                                              ? 'Status filter'
                                                              : 'Lọc trạng thái',
                                                          style: TextStyle(
                                                            color: palette
                                                                .textSecondary,
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                      ),
                                                      if (hasPanelFilters)
                                                        GestureDetector(
                                                          onTap: () {
                                                            setState(() {
                                                              _statusFilter =
                                                                  'ALL';
                                                              _categoryFilterId =
                                                                  null;
                                                            });
                                                            setPanelState(
                                                              () {},
                                                            );
                                                          },
                                                          child: Text(
                                                            tp.isEnglish
                                                                ? 'Reset'
                                                                : 'Đặt lại',
                                                            style: TextStyle(
                                                              color: palette
                                                                  .primary,
                                                              fontSize: 11.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 8),
                                                  Wrap(
                                                    spacing: 6,
                                                    runSpacing: 6,
                                                    children: [
                                                      panelStatusChip(
                                                        'ALL',
                                                        tp.isEnglish
                                                            ? 'All'
                                                            : 'Tất cả',
                                                      ),
                                                      panelStatusChip(
                                                        'TODO',
                                                        tp.isEnglish
                                                            ? 'To do'
                                                            : 'Cần làm',
                                                      ),
                                                      panelStatusChip(
                                                        'IN_PROGRESS',
                                                        tp.isEnglish
                                                            ? 'In progress'
                                                            : 'Đang làm',
                                                      ),
                                                      panelStatusChip(
                                                        'OVERDUE',
                                                        tp.isEnglish
                                                            ? 'Overdue'
                                                            : 'Quá hạn',
                                                      ),
                                                      panelStatusChip(
                                                        'COMPLETED',
                                                        tp.isEnglish
                                                            ? 'Completed'
                                                            : 'Hoàn thành',
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 14),
                                                  Text(
                                                    tp.isEnglish
                                                        ? 'Categories'
                                                        : 'Phân loại',
                                                    style: TextStyle(
                                                      color:
                                                          palette.textSecondary,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 8),
                                                  Wrap(
                                                    spacing: 6,
                                                    runSpacing: 6,
                                                    children: [
                                                      FilterChip(
                                                        visualDensity:
                                                            VisualDensity
                                                                .compact,
                                                        materialTapTargetSize:
                                                            MaterialTapTargetSize
                                                                .shrinkWrap,
                                                        label: Text(
                                                          tp.isEnglish
                                                              ? 'All categories'
                                                              : 'Mọi nhóm',
                                                          style:
                                                              const TextStyle(
                                                                fontSize: 11.5,
                                                              ),
                                                        ),
                                                        selected:
                                                            _categoryFilterId ==
                                                            null,
                                                        onSelected: (_) {
                                                          setState(
                                                            () =>
                                                                _categoryFilterId =
                                                                    null,
                                                          );
                                                          setPanelState(() {});
                                                        },
                                                      ),
                                                      ...tp.filteredCategories.map((
                                                        cat,
                                                      ) {
                                                        final color =
                                                            AppTheme.parseHexColor(
                                                              cat.colorCode,
                                                            );
                                                        final sel =
                                                            _categoryFilterId ==
                                                            cat.id;
                                                        return FilterChip(
                                                          visualDensity:
                                                              VisualDensity
                                                                  .compact,
                                                          materialTapTargetSize:
                                                              MaterialTapTargetSize
                                                                  .shrinkWrap,
                                                          avatar: CircleAvatar(
                                                            backgroundColor:
                                                                color,
                                                            radius: 4.5,
                                                          ),
                                                          label: Text(
                                                            AppStrings.of(
                                                              context,
                                                            ).builtInCategoryName(
                                                              cat.name,
                                                            ),
                                                            style:
                                                                const TextStyle(
                                                                  fontSize:
                                                                      11.5,
                                                                ),
                                                          ),
                                                          selected: sel,
                                                          onSelected: (v) {
                                                            setState(
                                                              () =>
                                                                  _categoryFilterId =
                                                                      v
                                                                      ? cat.id
                                                                      : null,
                                                            );
                                                            setPanelState(
                                                              () {},
                                                            );
                                                          },
                                                        );
                                                      }),
                                                      ActionChip(
                                                        visualDensity:
                                                            VisualDensity
                                                                .compact,
                                                        materialTapTargetSize:
                                                            MaterialTapTargetSize
                                                                .shrinkWrap,
                                                        avatar: Icon(
                                                          Icons.add_rounded,
                                                          size: 15,
                                                          color:
                                                              palette.primary,
                                                        ),
                                                        label: Text(
                                                          tp.isEnglish
                                                              ? 'Add category'
                                                              : 'Thêm nhóm',
                                                          style: TextStyle(
                                                            fontSize: 11.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color:
                                                                palette.primary,
                                                          ),
                                                        ),
                                                        onPressed: () async {
                                                          final created =
                                                              await showCreateOrEditCategoryDialog(
                                                                panelCtx,
                                                              );
                                                          if (created?.id !=
                                                                  null &&
                                                              mounted) {
                                                            setState(
                                                              () =>
                                                                  _categoryFilterId =
                                                                      created!
                                                                          .id,
                                                            );
                                                            setPanelState(
                                                              () {},
                                                            );
                                                          }
                                                        },
                                                      ),
                                                      ActionChip(
                                                        visualDensity:
                                                            VisualDensity
                                                                .compact,
                                                        materialTapTargetSize:
                                                            MaterialTapTargetSize
                                                                .shrinkWrap,
                                                        avatar: Icon(
                                                          Icons.tune_rounded,
                                                          size: 14,
                                                          color: palette
                                                              .textSecondary,
                                                        ),
                                                        label: Text(
                                                          tp.isEnglish
                                                              ? 'Manage'
                                                              : 'Quản lý nhóm',
                                                          style: TextStyle(
                                                            fontSize: 11.5,
                                                            color: palette
                                                                .textSecondary,
                                                          ),
                                                        ),
                                                        onPressed: () =>
                                                            showCategoryPickerSheet(
                                                              panelCtx,
                                                              currentCategoryId:
                                                                  _categoryFilterId,
                                                              onSelected: (cat) {
                                                                setState(
                                                                  () => _categoryFilterId =
                                                                      cat?.id,
                                                                );
                                                                setPanelState(
                                                                  () {},
                                                                );
                                                              },
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                            ),

                            // Weekly personal calendar statistics.
                            if (!isTeamMode)
                              Container(
                                key: const Key('calendar_panel_pinned_stats'),
                                decoration: BoxDecoration(
                                  color: palette.bgMid.withValues(alpha: 0.82),
                                  border: Border(
                                    top: BorderSide(color: palette.glassBorder),
                                  ),
                                  borderRadius: const BorderRadius.only(
                                    bottomRight: Radius.circular(24),
                                  ),
                                ),
                                child: SafeArea(
                                  top: false,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: _statMini(
                                            tp.isEnglish
                                                ? 'This week'
                                                : 'Tuần này',
                                            tp.isEnglish
                                                ? '${weekStats.completed}/${weekStats.total} done'
                                                : '${weekStats.completed}/${weekStats.total} xong',
                                            palette.primary,
                                            palette,
                                          ),
                                        ),
                                        Container(
                                          width: 1,
                                          height: 28,
                                          color: palette.glassBorder,
                                        ),
                                        Expanded(
                                          child: _statMini(
                                            tp.isEnglish
                                                ? 'Focus'
                                                : 'Tập trung',
                                            '${weekStats.focusHours}h',
                                            palette.info,
                                            palette,
                                          ),
                                        ),
                                        Container(
                                          width: 1,
                                          height: 28,
                                          color: palette.glassBorder,
                                        ),
                                        Expanded(
                                          child: _statMini(
                                            tp.isEnglish
                                                ? 'Free slots'
                                                : 'Khung trống',
                                            '${weekStats.freeSlots} (${weekStats.freeHours}h)',
                                            palette.purple,
                                            palette,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
      transitionBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(-1.0, 0.0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );
  }

  Widget _panelQuickIconTile({
    required SmartTaskPalette palette,
    required IconData icon,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
    bool active = false,
    int badgeCount = 0,
  }) {
    return TapScaleEffect(
      pressedScale: 0.94,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          width: 72,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: active
                            ? iconColor.withValues(alpha: 0.24)
                            : iconColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: active
                              ? iconColor.withValues(alpha: 0.65)
                              : palette.glassBorder.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Center(
                        child: Icon(icon, size: 21, color: iconColor),
                      ),
                    ),
                    if (badgeCount > 0)
                      Positioned(
                        right: -4,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: palette.warning,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            badgeCount > 99 ? '99+' : '$badgeCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? palette.primary : palette.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniSquareBtn({
    required SmartTaskPalette palette,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
      onPressed: onTap,
      icon: Icon(
        icon,
        size: 21,
        color: active ? palette.primary : palette.textPrimary,
      ),
    );
  }

  Widget _viewModeTab(
    CalendarViewMode mode,
    String label,
    SmartTaskPalette palette,
  ) {
    final active = _viewMode == mode;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _viewMode = mode),
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: active ? palette.onPrimary : palette.textSecondary,
            ),
            child: Text(label),
          ),
        ),
      ),
    );
  }

  Widget _scopePill({
    required String label,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Builder(
      builder: (ctx) {
        final p = ctx.palette;
        final fg = active ? p.onPrimary : p.textSecondary;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 14, color: fg),
                    const SizedBox(width: 4),
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                      child: Text(label),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDayTimetable(
    List<TaskModel> allTasks,
    TaskProvider tp,
    SmartTaskPalette palette,
  ) {
    final dayTasks = _tasksForDate(allTasks, _selectedDate);
    _maybeInitialScrollToDayTasks(dayTasks);
    final positionedTasks = computeDayTimelineLayout(dayTasks);
    final isDragging = _draggingTask != null;

    String? liveRangeLabel;
    if (_draggingTask != null && _hoverHour != null && _hoverMinute != null) {
      final previewStart = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _hoverHour!,
        _hoverMinute!,
      );
      final previewEnd = previewStart.add(_taskDuration(_draggingTask!));
      liveRangeLabel = '${_formatHm(previewStart)} – ${_formatHm(previewEnd)}';
    }

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final listBottomPadding = bottomInset + 84.0;
    const totalCanvasHeight =
        kCalendarTimelineTopPadding + kCalendarTimelineTotalHeight + 20.0;

    return Stack(
      children: [
        DragTarget<TaskModel>(
          onWillAcceptWithDetails: (_) {
            if (_lastDragGlobalPos != null) {
              _syncHoverFromGlobalPos(_lastDragGlobalPos!);
            }
            return true;
          },
          onLeave: (_) {
            if (_hoverHour != null || _hoverMinute != null) {
              setState(() {
                _hoverHour = null;
                _hoverMinute = null;
              });
            }
          },
          onAcceptWithDetails: (details) {
            final task = details.data;
            final resolved = _lastDragGlobalPos != null
                ? _resolveDaySlotFromGlobalPos(_lastDragGlobalPos!)
                : null;
            final targetHour = resolved?.hour ?? _hoverHour;
            final targetMinute = resolved?.minute ?? _hoverMinute;
            _clearDragState();
            if (targetHour != null && targetMinute != null) {
              _rescheduleTaskToSlot(
                tp: tp,
                task: task,
                targetDate: _selectedDate,
                targetHour: targetHour,
                targetMinute: targetMinute,
              );
            }
          },
          builder: (context, _, _) {
            return SingleChildScrollView(
              key: _dayListKey,
              controller: _dayScrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(12, 4, 14, listBottomPadding),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final totalWidth = constraints.maxWidth;
                  final trackLeft = kCalendarTimeAxisWidth + 6.0;
                  final trackWidth = math.max(120.0, totalWidth - trackLeft);

                  return SizedBox(
                    height: totalCanvasHeight,
                    width: totalWidth,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // 1. Lưới thời gian cách nhau mỗi 15 phút (vẽ 1 lượt bằng CustomPainter)
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: isDragging
                                ? null
                                : (details) {
                                    final relY =
                                        details.localPosition.dy -
                                        kCalendarTimelineTopPadding;
                                    if (relY < 0 ||
                                        relY > kCalendarTimelineTotalHeight) {
                                      return;
                                    }
                                    final slotIndex =
                                        (relY / kCalendarQuarterSlotHeight)
                                            .floor()
                                            .clamp(0, 95);
                                    final hour = slotIndex ~/ 4;
                                    final minute = (slotIndex % 4) * 15;
                                    final slotStr =
                                        '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
                                    showTaskFormModal(
                                      context,
                                      initialDate: _selectedDate,
                                      initialStartHHmm: slotStr,
                                    );
                                  },
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _DayTimelineGridPainter(
                                  palette: palette,
                                  hoverHour: _hoverHour,
                                  hoverMinute: _hoverMinute,
                                ),
                              ),
                            ),
                          ),
                        ),

                        // 2. Thẻ công việc bố trí theo đúng phút bắt đầu & thời lượng
                        for (final item in positionedTasks)
                          Positioned(
                            top: item.top,
                            left:
                                trackLeft +
                                (trackWidth / item.columnCount) *
                                    item.columnIndex,
                            width:
                                (trackWidth / item.columnCount) -
                                (item.columnCount > 1 ? 4.0 : 0.0),
                            height: item.height,
                            child: _calendarTaskCard(
                              item.task,
                              tp,
                              palette,
                              draggable: true,
                              fixedHeight: item.height,
                            ),
                          ),

                        // 3. Khung gợi ý vị trí thả 15 phút đồng bộ theo con trỏ & cuộn tự động
                        if (isDragging &&
                            _hoverHour != null &&
                            _hoverMinute != null)
                          Positioned(
                            top:
                                kCalendarTimelineTopPadding +
                                (_hoverHour! * 4 + _hoverMinute! ~/ 15) *
                                    kCalendarQuarterSlotHeight,
                            left: trackLeft,
                            width: trackWidth,
                            height: kCalendarQuarterSlotHeight,
                            child: IgnorePointer(
                              child: _buildDayDropHighlight(
                                tp: tp,
                                palette: palette,
                                task: _draggingTask!,
                                hour: _hoverHour!,
                                minute: _hoverMinute!,
                              ),
                            ),
                          ),

                        // 4. Thanh màu đỏ chạy theo thời gian thực trên lịch
                        _buildLiveNowIndicator(),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
        if (isDragging)
          Positioned(
            top: 4,
            left: 16,
            right: 16,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: palette.glassSurface.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.primary, width: 1.3),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.open_with_rounded,
                      size: 16,
                      color: palette.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        liveRangeLabel != null
                            ? (tp.isEnglish
                                  ? 'Drop to move "${_draggingTask!.title}" → $liveRangeLabel'
                                  : 'Thả để dời "${_draggingTask!.title}" → $liveRangeLabel')
                            : (tp.isEnglish
                                  ? 'Drag "${_draggingTask!.title}" to a 15-min time slot'
                                  : 'Kéo "${_draggingTask!.title}" đến khung giờ (15 phút) muốn dời'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLiveNowIndicator() {
    return ValueListenableBuilder<DateTime>(
      valueListenable: _nowNotifier,
      builder: (context, now, _) {
        final isToday =
            DateTimeUtils.formatDateYYYYMMDD(now) ==
            DateTimeUtils.formatDateYYYYMMDD(_selectedDate);
        if (!isToday) return const SizedBox.shrink();

        final exactMinutes = now.hour * 60 + now.minute + now.second / 60.0;
        final lineY =
            kCalendarTimelineTopPadding + exactMinutes * kCalendarPxPerMinute;
        final nowLabel = _formatHm(now);
        const liveRed = Color(0xFFEF4444);

        return Positioned(
          key: const Key('calendar_live_now_indicator'),
          top: lineY - 10.0,
          left: 0,
          right: 0,
          height: 20.0,
          child: IgnorePointer(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: kCalendarTimeAxisWidth - 4.0,
                  height: 19.0,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: liveRed,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: [
                      BoxShadow(
                        color: liveRed.withValues(alpha: 0.42),
                        blurRadius: 6,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Text(
                    nowLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      height: 1.0,
                    ),
                  ),
                ),
                Container(
                  width: 9.0,
                  height: 9.0,
                  decoration: BoxDecoration(
                    color: liveRed,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.9),
                      width: 1.3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: liveRed.withValues(alpha: 0.55),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    height: 2.2,
                    decoration: BoxDecoration(
                      color: liveRed,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: [
                        BoxShadow(
                          color: liveRed.withValues(alpha: 0.45),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDayDropHighlight({
    required TaskProvider tp,
    required SmartTaskPalette palette,
    required TaskModel task,
    required int hour,
    required int minute,
  }) {
    final previewStart = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      hour,
      minute,
    );
    final previewEnd = previewStart.add(_taskDuration(task));
    final dropHint = tp.isEnglish
        ? 'Drop at ${_formatHm(previewStart)} – ${_formatHm(previewEnd)}'
        : 'Thả vào ${_formatHm(previewStart)} – ${_formatHm(previewEnd)}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: palette.primary.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.primary, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(
            Icons.schedule_rounded,
            size: 13,
            color: palette.primary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              dropHint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.primary,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _calendarTaskCard(
    TaskModel task,
    TaskProvider tp,
    SmartTaskPalette palette, {
    bool draggable = false,
    double? fixedHeight,
  }) {
    final masked = task.isLocked && !tp.isTaskTemporarilyUnlocked(task.id);
    final canDrag =
        draggable && !masked && !task.isReadOnlyShared && task.id != null;
    final card = _buildTaskCardSurface(
      task: task,
      tp: tp,
      palette: palette,
      masked: masked,
      showDragHandle: canDrag,
      fixedHeight: fixedHeight,
    );

    if (!canDrag) {
      return GestureDetector(
        onTap: () => _openTask(task),
        onLongPress: task.isReadOnlyShared
            ? () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      context.tr(
                        'Bạn chỉ có quyền xem lịch trình được chia sẻ này.',
                        'You only have view permission for this shared schedule.',
                      ),
                    ),
                  ),
                );
              }
            : null,
        child: card,
      );
    }

    final feedbackWidth = (MediaQuery.sizeOf(context).width - 96).clamp(
      220.0,
      420.0,
    );

    return LongPressDraggable<TaskModel>(
      data: task,
      delay: const Duration(milliseconds: 260),
      hapticFeedbackOnStart: true,
      dragAnchorStrategy: childDragAnchorStrategy,
      onDragStarted: () {
        setState(() {
          _draggingTask = task;
          _hoverHour = null;
          _hoverMinute = null;
          _hoverWeekDayKey = null;
          _lastDragGlobalPos = null;
        });
      },
      onDragUpdate: (details) {
        _lastDragGlobalPos = details.globalPosition;
        _syncHoverFromGlobalPos(details.globalPosition);
        _updateAutoScroll(details.globalPosition);
      },
      onDragEnd: (_) => _clearDragState(),
      onDraggableCanceled: (_, _) => _clearDragState(),
      onDragCompleted: _clearDragState,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(
          width: feedbackWidth,
          child: Transform.scale(
            scale: 1.03,
            child: _buildTaskCardSurface(
              task: task,
              tp: tp,
              palette: palette,
              masked: masked,
              showDragHandle: true,
              isFeedback: true,
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.28, child: card),
      child: GestureDetector(onTap: () => _openTask(task), child: card),
    );
  }

  Widget _buildTaskCardSurface({
    required TaskModel task,
    required TaskProvider tp,
    required SmartTaskPalette palette,
    required bool masked,
    bool showDragHandle = false,
    bool isFeedback = false,
    double? fixedHeight,
  }) {
    final accent = tp.resolveTaskCategoryColor(task);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = masked
        ? palette.glassSurface.withValues(alpha: isFeedback ? 0.98 : 0.93)
        : Color.alphaBlend(
            accent.withValues(alpha: isDark ? 0.22 : 0.14),
            palette.glassSurface.withValues(alpha: isFeedback ? 0.98 : 0.94),
          );
    final cardBorderColor = isFeedback
        ? accent
        : (masked
              ? palette.glassBorder
              : accent.withValues(alpha: isDark ? 0.48 : 0.38));
    final startHm = DateTimeUtils.extractHHmm(task.startTime);
    final endHm = DateTimeUtils.extractHHmm(task.endTime);

    String timeLabel = '$startHm - $endHm';
    if (isFeedback && _hoverHour != null && _hoverMinute != null) {
      final previewStart = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _hoverHour!,
        _hoverMinute!,
      );
      final previewEnd = previewStart.add(_taskDuration(task));
      timeLabel = '→ ${_formatHm(previewStart)} - ${_formatHm(previewEnd)}';
    }

    final isCompact = fixedHeight != null && fixedHeight < 58.0;
    final isMedium = fixedHeight != null && fixedHeight < 86.0;
    final titleMaxLines = fixedHeight == null
        ? 2
        : (isCompact
              ? 1
              : (fixedHeight < 78.0 ? 1 : (fixedHeight < 120.0 ? 2 : 3)));
    final noteText =
        (task.note?.trim().isNotEmpty == true
                ? task.note!
                : (task.description ?? ''))
            .trim();
    final locationText = (task.locationName ?? '').trim();
    final showNote =
        !masked &&
        !isCompact &&
        noteText.isNotEmpty &&
        (fixedHeight == null || fixedHeight >= 92.0);
    final noteMaxLines = fixedHeight == null
        ? 2
        : (fixedHeight < 128.0
              ? 1
              : (fixedHeight < 175.0
                    ? 2
                    : (fixedHeight < 235.0
                          ? 3
                          : (fixedHeight < 310.0 ? 5 : 7))));
    final showLocation =
        !masked &&
        !isCompact &&
        locationText.isNotEmpty &&
        (fixedHeight == null || fixedHeight >= 86.0);
    final showTallMeta =
        !masked &&
        !isCompact &&
        (fixedHeight != null && fixedHeight >= 150.0) &&
        (task.subtasksCount > 0 || task.isRecurring);
    final actionSize = isCompact ? 26.0 : 30.0;
    final isDone = task.status == 'COMPLETED';
    final contentLeftIndent = (showDragHandle && !isCompact) ? 20.0 : 0.0;

    Widget buildCircularDoneButton() {
      final circleDiameter = isCompact ? 20.0 : 25.0;
      return SizedBox(
        width: actionSize,
        height: actionSize,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () async {
              final wasDone = task.status == 'COMPLETED';
              try {
                await tp.toggleTaskCompleted(task);
                if (mounted) {
                  showValidationSnackBar(
                    context,
                    wasDone
                        ? (tp.isEnglish
                              ? 'Reopened "${task.title}".'
                              : 'Đã mở lại công việc "${task.title}".')
                        : (tp.isEnglish
                              ? 'Completed "${task.title}"!'
                              : 'Đã hoàn thành "${task.title}"!'),
                    isError: false,
                  );
                }
              } catch (e) {
                if (mounted) {
                  showValidationSnackBar(
                    context,
                    context.errorText(ApiErrorParser.parse(e)),
                  );
                }
              }
            },
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                width: circleDiameter,
                height: circleDiameter,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDone
                      ? palette.success.withValues(alpha: 0.14)
                      : Colors.transparent,
                  border: Border.all(
                    color: isDone
                        ? palette.success
                        : palette.textSecondary.withValues(alpha: 0.55),
                    width: isDone ? 1.8 : 1.5,
                  ),
                ),
                child: isDone
                    ? Icon(
                        Icons.check_rounded,
                        size: isCompact ? 13 : 15,
                        color: palette.success,
                      )
                    : null,
              ),
            ),
          ),
        ),
      );
    }

    Widget buildPopupMenuButton() {
      return SizedBox(
        width: isCompact ? 24.0 : 28.0,
        height: actionSize,
        child: PopupMenuButton<String>(
          tooltip: context.tr('Tùy chọn lịch trình', 'Schedule options'),
          padding: EdgeInsets.zero,
          iconSize: isCompact ? 16 : 19,
          icon: Icon(
            Icons.more_vert_rounded,
            size: isCompact ? 16 : 19,
            color: palette.textSecondary,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          onSelected: (action) async {
            if (action == 'SHIFT_1H') {
              await _quickShiftTask(tp, task, const Duration(hours: 1));
            } else if (action == 'SHIFT_TOMORROW') {
              await _quickShiftTask(tp, task, const Duration(days: 1));
            } else if (action == 'DUPLICATE') {
              await showDuplicateScheduleModal(context, task: task);
            } else if (action == 'LOCK_PERMANENT') {
              if (!context.read<AuthProvider>().hasPassword) {
                final linked = await showGoogleAccountLinkDialog(context);
                if (!mounted || !linked) return;
              }
              try {
                await tp.updateTask(task.id!, task.copyWith(isLocked: true));
                tp.lockTaskTemporarily(task.id!);
                if (mounted) {
                  showValidationSnackBar(
                    context,
                    tp.isEnglish
                        ? 'Locked schedule "${task.title}".'
                        : 'Đã khóa lịch trình "${task.title}".',
                    isError: false,
                  );
                }
              } catch (e) {
                if (mounted) {
                  showValidationSnackBar(
                    context,
                    context.errorText(ApiErrorParser.parse(e)),
                  );
                }
              }
            } else if (action == 'LOCK_SINGLE') {
              tp.lockTaskTemporarily(task.id!);
              showValidationSnackBar(
                context,
                tp.isEnglish
                    ? 'Temporarily hid "${task.title}".'
                    : 'Đã ẩn tạm thời lịch trình "${task.title}".',
                isError: false,
              );
            } else if (action == 'UNLOCK_PERMANENT') {
              try {
                await tp.updateTask(task.id!, task.copyWith(isLocked: false));
                if (mounted) {
                  showValidationSnackBar(
                    context,
                    tp.isEnglish
                        ? 'Unlocked schedule "${task.title}".'
                        : 'Đã gỡ khóa lịch trình "${task.title}".',
                    isError: false,
                  );
                }
              } catch (e) {
                if (mounted) {
                  showValidationSnackBar(
                    context,
                    context.errorText(ApiErrorParser.parse(e)),
                  );
                }
              }
            } else if (action == 'SHARE') {
              await showScheduleShareModal(
                context,
                taskId: task.id!,
                taskTitle: task.title,
                onUpdated: () => tp.fetchAllData(silent: true),
              );
            } else if (action == 'DELETE') {
              final ok = await showSmoothDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(tp.isEnglish ? 'Delete task' : 'Xóa công việc'),
                  content: Text(
                    tp.isEnglish
                        ? 'Are you sure you want to delete "${task.title}"?'
                        : 'Bạn có chắc muốn xóa "${task.title}" không?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(tp.isEnglish ? 'Cancel' : 'Hủy'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.dangerFill,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(tp.isEnglish ? 'Delete' : 'Xóa'),
                    ),
                  ],
                ),
              );
              if (ok == true && mounted) {
                try {
                  await tp.deleteTask(task.id!);
                  if (mounted) {
                    showValidationSnackBar(
                      context,
                      tp.isEnglish
                          ? 'Deleted "${task.title}".'
                          : 'Đã xóa công việc "${task.title}".',
                      isError: false,
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    showValidationSnackBar(
                      context,
                      context.errorText(ApiErrorParser.parse(e)),
                    );
                  }
                }
              }
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'SHIFT_1H',
              child: Row(
                children: [
                  Icon(
                    Icons.more_time_rounded,
                    size: 18,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Text(tp.isEnglish ? 'Delay by 1 hour' : 'Dời trễ thêm 1 giờ'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'SHIFT_TOMORROW',
              child: Row(
                children: [
                  Icon(
                    Icons.next_plan_outlined,
                    size: 18,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Text(tp.isEnglish ? 'Move to tomorrow' : 'Dời sang ngày mai'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'DUPLICATE',
              child: Row(
                children: [
                  Icon(
                    Icons.copy_all_rounded,
                    size: 18,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Text(tp.isEnglish ? 'Duplicate task' : 'Nhân bản công việc'),
                ],
              ),
            ),
            if (!task.isShared && !task.isLocked)
              PopupMenuItem(
                value: 'LOCK_PERMANENT',
                child: Row(
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 18,
                      color: palette.warning,
                    ),
                    const SizedBox(width: 10),
                    Text(tp.isEnglish ? 'Lock schedule' : 'Khóa lịch trình'),
                  ],
                ),
              ),
            if (task.isLocked)
              PopupMenuItem(
                value: 'LOCK_SINGLE',
                child: Row(
                  children: [
                    Icon(
                      Icons.visibility_off_outlined,
                      size: 18,
                      color: palette.warning,
                    ),
                    const SizedBox(width: 10),
                    Text(tp.isEnglish ? 'Hide again now' : 'Khóa ẩn lại ngay'),
                  ],
                ),
              ),
            if (!task.isShared && task.isLocked)
              PopupMenuItem(
                value: 'UNLOCK_PERMANENT',
                child: Row(
                  children: [
                    Icon(
                      Icons.lock_open_rounded,
                      size: 18,
                      color: palette.primary,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      tp.isEnglish ? 'Unlock schedule' : 'Gỡ khóa lịch trình',
                    ),
                  ],
                ),
              ),
            if (!task.isShared)
              PopupMenuItem(
                value: 'SHARE',
                child: Row(
                  children: [
                    Icon(Icons.share_rounded, size: 18, color: palette.primary),
                    const SizedBox(width: 10),
                    Text(
                      tp.isEnglish ? 'Share schedule' : 'Chia sẻ lịch trình',
                    ),
                  ],
                ),
              ),
            if (!task.isShared)
              PopupMenuItem(
                value: 'DELETE',
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: palette.danger,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      tp.isEnglish ? 'Delete' : 'Xóa',
                      style: TextStyle(color: palette.danger),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    return Container(
      height: fixedHeight,
      margin: fixedHeight == null
          ? const EdgeInsets.only(bottom: 6)
          : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(isCompact ? 10 : 14),
        border: Border.all(
          color: cardBorderColor,
          width: isFeedback ? 1.6 : 1.0,
        ),
        boxShadow: isFeedback
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.30),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(isCompact ? 9 : 13),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 4.5,
              child: DecoratedBox(decoration: BoxDecoration(color: accent)),
            ),
            Padding(
              padding: isCompact
                  ? const EdgeInsets.fromLTRB(10, 2, 4, 2)
                  : EdgeInsets.fromLTRB(
                      12,
                      isMedium ? 5 : 8,
                      6,
                      isMedium ? 5 : 8,
                    ),
              child: isCompact
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          startHm,
                          style: TextStyle(
                            color: palette.readableAccent(
                              accent,
                              surface: cardBg,
                            ),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            masked
                                ? (tp.isEnglish
                                      ? '🔒 Private task'
                                      : '🔒 Công việc riêng tư')
                                : task.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              decoration: isDone
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                        if (!masked && !isFeedback) ...[
                          buildCircularDoneButton(),
                          if (task.id != null) buildPopupMenuButton(),
                        ],
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Header row: [grip] [time] [lock/shared] ... [circular tick] [⋮]
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (showDragHandle) ...[
                              Icon(
                                Icons.drag_indicator_rounded,
                                size: 15,
                                color: isFeedback
                                    ? palette.primary
                                    : palette.textSecondary,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      timeLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: isFeedback
                                            ? palette.primary
                                            : palette.readableAccent(
                                                accent,
                                                surface: cardBg,
                                              ),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (task.isShared) ...[
                                    const SizedBox(width: 5),
                                    Icon(
                                      Icons.group_rounded,
                                      size: 13.5,
                                      color: palette.info,
                                    ),
                                  ],
                                  if (task.isLocked) ...[
                                    const SizedBox(width: 6),
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: (!masked && task.id != null)
                                          ? () {
                                              tp.lockTaskTemporarily(task.id!);
                                              showValidationSnackBar(
                                                context,
                                                tp.isEnglish
                                                    ? 'Hid private schedule "${task.title}".'
                                                    : 'Đã ẩn lại lịch trình riêng tư "${task.title}".',
                                                isError: false,
                                              );
                                            }
                                          : null,
                                      child: Semantics(
                                        button: !masked && task.id != null,
                                        label: masked
                                            ? context.tr(
                                                'Lịch trình riêng tư',
                                                'Private schedule',
                                              )
                                            : context.tr(
                                                'Khóa lại lịch trình',
                                                'Relock schedule',
                                              ),
                                        child: EyeLockIcon(
                                          locked: true,
                                          size: 14.5,
                                          color: palette.warning,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (_isTaskOverdue(task)) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      tp.isEnglish ? 'Overdue' : 'Quá hạn',
                                      style: TextStyle(
                                        color: palette.danger,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (!masked && !isFeedback) ...[
                              buildCircularDoneButton(),
                              if (task.id != null) ...[
                                const SizedBox(width: 2),
                                buildPopupMenuButton(),
                              ],
                            ],
                          ],
                        ),
                        // Body aligned cleanly with the time text (to the right of drag grip)
                        Padding(
                          padding: EdgeInsets.only(
                            left: contentLeftIndent,
                            right: 6,
                            top: isMedium ? 1 : 2,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                masked
                                    ? (tp.isEnglish
                                          ? '🔒 Private task'
                                          : '🔒 Công việc riêng tư')
                                    : task.title,
                                maxLines: titleMaxLines,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  height: 1.28,
                                  decoration: isDone
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              if (showNote)
                                Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Icon(
                                          Icons.notes_rounded,
                                          size: 14,
                                          color: palette.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          noteText,
                                          maxLines: noteMaxLines,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: palette.textSecondary,
                                            fontSize: 12,
                                            height: 1.35,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (showLocation)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.location_on_outlined,
                                        size: 13.5,
                                        color: palette.readableAccent(
                                          accent,
                                          surface: cardBg,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          locationText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: palette.textSecondary,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (showTallMeta)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      if (task.subtasksCount > 0)
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.checklist_rounded,
                                              size: 13,
                                              color: palette.textSecondary,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              tp.isEnglish
                                                  ? '${task.completedSubtasksCount}/${task.subtasksCount} ${task.subtasksCount == 1 ? 'subtask' : 'subtasks'}'
                                                  : '${task.completedSubtasksCount}/${task.subtasksCount} việc nhỏ',
                                              style: TextStyle(
                                                color: palette.textSecondary,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      if (task.isRecurring)
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.repeat_rounded,
                                              size: 13,
                                              color: palette.warning,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              task.streakCount > 0
                                                  ? (tp.isEnglish
                                                        ? '${task.streakCount}-day streak'
                                                        : 'Chuỗi ${task.streakCount} ngày')
                                                  : (tp.isEnglish
                                                        ? 'Recurring'
                                                        : 'Lặp định kỳ'),
                                              style: TextStyle(
                                                color: palette.textSecondary,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeekView(
    List<TaskModel> allTasks,
    TaskProvider tp,
    SmartTaskPalette palette,
  ) {
    final monday = _selectedDate.subtract(
      Duration(days: _selectedDate.weekday - 1),
    );
    final weekDays = List.generate(7, (i) => monday.add(Duration(days: i)));
    final dayByKey = <String, DateTime>{};
    for (final d in weekDays) {
      final k = DateTimeUtils.formatDateYYYYMMDD(d);
      dayByKey[k] = d;
      _weekDayKeys.putIfAbsent(k, () => GlobalKey());
    }
    _weekDayKeys.removeWhere((k, _) => !dayByKey.containsKey(k));

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final listBottomPadding = bottomInset + 84.0;

    return DragTarget<TaskModel>(
      onWillAcceptWithDetails: (_) {
        if (_lastDragGlobalPos != null) {
          _syncHoverFromGlobalPos(_lastDragGlobalPos!);
        }
        return true;
      },
      onLeave: (_) {
        if (_hoverWeekDayKey != null) {
          setState(() => _hoverWeekDayKey = null);
        }
      },
      onAcceptWithDetails: (details) {
        final task = details.data;
        final resolvedKey = _lastDragGlobalPos != null
            ? (_resolveWeekDayKeyFromGlobalPos(_lastDragGlobalPos!) ??
                  _hoverWeekDayKey)
            : _hoverWeekDayKey;
        final targetDay = resolvedKey != null ? dayByKey[resolvedKey] : null;
        _clearDragState();
        if (targetDay != null) {
          _rescheduleTaskToSlot(
            tp: tp,
            task: task,
            targetDate: targetDay,
            targetHour: 9,
            targetMinute: 0,
            preserveTimeOfDay: true,
          );
        }
      },
      builder: (context, _, _) {
        return ListView.builder(
          key: _weekListKey,
          controller: _weekScrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 4, 16, listBottomPadding),
          itemCount: weekDays.length,
          itemBuilder: (_, idx) {
            final day = weekDays[idx];
            final dayKey = DateTimeUtils.formatDateYYYYMMDD(day);
            final dayTasks = _tasksForDate(allTasks, day);
            final isSelected =
                dayKey == DateTimeUtils.formatDateYYYYMMDD(_selectedDate);
            final isHovered =
                _draggingTask != null && _hoverWeekDayKey == dayKey;

            return AnimatedContainer(
              key: _weekDayKeys[dayKey],
              duration: const Duration(milliseconds: 160),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isHovered
                    ? palette.primary.withValues(alpha: 0.14)
                    : palette.glassSurface.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: (isHovered || isSelected)
                      ? palette.primary
                      : palette.glassBorder,
                  width: isHovered ? 1.8 : 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${DateTimeUtils.weekdayShort(day, isEnglish: tp.isEnglish)} • ${DateTimeUtils.formatDisplayDate(day, isEnglish: tp.isEnglish)}',
                        style: TextStyle(
                          color: (isHovered || isSelected)
                              ? palette.primary
                              : palette.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      if (isHovered)
                        Text(
                          tp.isEnglish
                              ? 'Drop to move to this day'
                              : 'Thả để dời sang ngày này',
                          style: TextStyle(
                            color: palette.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      else
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              showTaskFormModal(context, initialDate: day),
                          icon: Icon(
                            Icons.add_circle_outline_rounded,
                            size: 19,
                            color: palette.primary,
                          ),
                        ),
                    ],
                  ),
                  if (dayTasks.isEmpty)
                    Text(
                      tp.isEnglish ? 'Free day' : 'Trống lịch',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    )
                  else
                    ...dayTasks.map(
                      (t) => _calendarTaskCard(t, tp, palette, draggable: true),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMonthView(
    List<TaskModel> allTasks,
    TaskProvider tp,
    SmartTaskPalette palette,
  ) {
    final firstOfMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
    final daysInMonth = DateTime(
      _selectedDate.year,
      _selectedDate.month + 1,
      0,
    ).day;
    final leadingBlanks = firstOfMonth.weekday - 1;
    final totalCells = leadingBlanks + daysInMonth;
    final selectedTasks = _tasksForDate(allTasks, _selectedDate);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final listBottomPadding = bottomInset + 84.0;
    final weekdayHeaders = tp.isEnglish
        ? const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
        : const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 4, 16, listBottomPadding),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.glassSurface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.glassBorder),
          ),
          child: Column(
            children: [
              Row(
                children: weekdayHeaders
                    .map(
                      (d) => Expanded(
                        child: Center(
                          child: Text(
                            d,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: totalCells,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  childAspectRatio: 1.08,
                ),
                itemBuilder: (_, idx) {
                  if (idx < leadingBlanks) return const SizedBox.shrink();
                  final dayNum = idx - leadingBlanks + 1;
                  final cellDate = DateTime(
                    _selectedDate.year,
                    _selectedDate.month,
                    dayNum,
                  );
                  final cellTasks = _tasksForDate(allTasks, cellDate);
                  final isSelected = dayNum == _selectedDate.day;

                  return GestureDetector(
                    onTap: () => setState(() => _selectedDate = cellDate),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected
                            ? palette.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? palette.primary
                              : palette.glassBorder.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$dayNum',
                            style: TextStyle(
                              color: isSelected
                                  ? palette.onPrimary
                                  : palette.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                          if (cellTasks.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: cellTasks.take(3).map((ct) {
                                  final dotColor = isSelected
                                      ? palette.onPrimary
                                      : tp.resolveTaskCategoryColor(ct);
                                  return Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 1,
                                    ),
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: dotColor,
                                      shape: BoxShape.circle,
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          tp.isEnglish
              ? 'Schedule for ${DateTimeUtils.formatDisplayDate(_selectedDate, isEnglish: true)} (${selectedTasks.length})'
              : 'Lịch ngày ${DateTimeUtils.formatDateDDMMYYYY(_selectedDate)} (${selectedTasks.length})',
          style: TextStyle(
            color: palette.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 8),
        if (selectedTasks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                tp.isEnglish
                    ? 'No tasks on this day.'
                    : 'Không có công việc trong ngày này.',
                style: TextStyle(color: palette.textSecondary),
              ),
            ),
          )
        else
          ...selectedTasks.map((t) => _calendarTaskCard(t, tp, palette)),
      ],
    );
  }
}

class _WeekStats {
  final int total;
  final int completed;
  final double focusHours;
  final int freeSlots;
  final double freeHours;

  const _WeekStats({
    required this.total,
    required this.completed,
    required this.focusHours,
    required this.freeSlots,
    required this.freeHours,
  });
}

enum _PickerLevel { day, month, year }

class _CalendarDatePickerSheet extends StatefulWidget {
  final DateTime initialDate;
  final CalendarViewMode viewMode;

  const _CalendarDatePickerSheet({
    required this.initialDate,
    required this.viewMode,
  });

  @override
  State<_CalendarDatePickerSheet> createState() =>
      _CalendarDatePickerSheetState();
}

class _CalendarDatePickerSheetState extends State<_CalendarDatePickerSheet> {
  late DateTime _draftDate;
  late int _browseYear;
  late int _browseMonth;
  late int _yearPageStart;
  late _PickerLevel _level;

  @override
  void initState() {
    super.initState();
    _draftDate = DateTime(
      widget.initialDate.year,
      widget.initialDate.month,
      widget.initialDate.day,
    );
    _browseYear = _draftDate.year;
    _browseMonth = _draftDate.month;
    _yearPageStart = (_browseYear ~/ 12) * 12;
    _level = widget.viewMode == CalendarViewMode.month
        ? _PickerLevel.month
        : _PickerLevel.day;
  }

  DateTime _clampedDate(int year, int month, int preferredDay) {
    final maxDays = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, preferredDay.clamp(1, maxDays));
  }

  DateTime _mondayOf(DateTime d) {
    final only = DateTime(d.year, d.month, d.day);
    return only.subtract(Duration(days: only.weekday - 1));
  }

  void _shiftBrowse(int delta) {
    setState(() {
      switch (_level) {
        case _PickerLevel.day:
          final next = DateTime(_browseYear, _browseMonth + delta, 1);
          _browseYear = next.year;
          _browseMonth = next.month;
          _draftDate = _clampedDate(_browseYear, _browseMonth, _draftDate.day);
          break;
        case _PickerLevel.month:
          _browseYear = (_browseYear + delta).clamp(1996, 2060);
          _draftDate = _clampedDate(_browseYear, _browseMonth, _draftDate.day);
          break;
        case _PickerLevel.year:
          _yearPageStart = (_yearPageStart + delta * 12).clamp(1992, 2052);
          break;
      }
    });
  }

  String _previewConfirmText(bool isEnglish) {
    switch (widget.viewMode) {
      case CalendarViewMode.day:
        final wd = isEnglish
            ? DateTimeUtils.weekdayFullEn(_draftDate)
            : DateTimeUtils.weekdayFullVi(_draftDate);
        return isEnglish
            ? 'Select $wd, ${DateTimeUtils.formatDisplayDate(_draftDate, isEnglish: true)}'
            : 'Xem $wd, ${DateTimeUtils.formatDateDDMMYYYY(_draftDate)}';
      case CalendarViewMode.week:
        final mon = _mondayOf(_draftDate);
        final sun = DateTime(mon.year, mon.month, mon.day + 6);
        return isEnglish
            ? 'Select week ${DateTimeUtils.formatDisplayDate(mon, isEnglish: true)} – ${DateTimeUtils.formatDisplayDate(sun, isEnglish: true)}'
            : 'Xem tuần ${DateTimeUtils.formatDateDDMMYYYY(mon)} – ${DateTimeUtils.formatDateDDMMYYYY(sun)}';
      case CalendarViewMode.month:
        final mm = _draftDate.month.toString().padLeft(2, '0');
        return isEnglish
            ? 'Select ${DateTimeUtils.formatEnglishMonth(_draftDate)}'
            : 'Xem Tháng $mm/${_draftDate.year}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final now = DateTime.now();

    final isEnglish = context.isEn;
    final navTitle = switch (_level) {
      _PickerLevel.day =>
        isEnglish
            ? DateTimeUtils.formatEnglishMonth(
                DateTime(_browseYear, _browseMonth),
              )
            : 'Tháng ${_browseMonth.toString().padLeft(2, '0')}/$_browseYear',
      _PickerLevel.month =>
        isEnglish ? 'Year $_browseYear' : 'Năm $_browseYear',
      _PickerLevel.year => '$_yearPageStart – ${_yearPageStart + 11}',
    };

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.86,
      ),
      decoration: BoxDecoration(
        color: palette.glassSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: palette.glassBorder)),
      ),
      padding: EdgeInsets.fromLTRB(18, 14, 18, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: palette.textSecondary.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        isEnglish ? 'Select date' : 'Chọn thời gian',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 36,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          backgroundColor: palette.primary.withValues(
                            alpha: 0.12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => Navigator.of(context).pop(now),
                        icon: Icon(
                          Icons.today_rounded,
                          size: 16,
                          color: palette.primary,
                        ),
                        label: Text(
                          isEnglish ? 'Today' : 'Hôm nay',
                          style: TextStyle(
                            color: palette.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 3-mode selector: Ngày | Tháng | Năm
                Container(
                  height: 38,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: palette.bgMid.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Stack(
                    children: [
                      AnimatedAlign(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        alignment: _level == _PickerLevel.day
                            ? Alignment.centerLeft
                            : _level == _PickerLevel.month
                            ? Alignment.center
                            : Alignment.centerRight,
                        child: FractionallySizedBox(
                          widthFactor: 1 / 3,
                          heightFactor: 1.0,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: palette.primary,
                              borderRadius: BorderRadius.circular(8.5),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          _buildLevelTab(
                            _PickerLevel.day,
                            isEnglish ? 'Day' : 'Ngày',
                            palette,
                          ),
                          _buildLevelTab(
                            _PickerLevel.month,
                            isEnglish ? 'Month' : 'Tháng',
                            palette,
                          ),
                          _buildLevelTab(
                            _PickerLevel.year,
                            isEnglish ? 'Year' : 'Năm',
                            palette,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Stepper bar
                Row(
                  children: [
                    _buildStepperBtn(
                      palette: palette,
                      icon: Icons.chevron_left_rounded,
                      label: context.tr(
                        'Khoảng thời gian trước',
                        'Previous period',
                      ),
                      onTap: () => _shiftBrowse(-1),
                    ),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          setState(() {
                            if (_level == _PickerLevel.day) {
                              _level = _PickerLevel.month;
                            } else if (_level == _PickerLevel.month) {
                              _yearPageStart = (_browseYear ~/ 12) * 12;
                              _level = _PickerLevel.year;
                            }
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  navTitle,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                                if (_level != _PickerLevel.year) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.unfold_more_rounded,
                                    size: 16,
                                    color: palette.textSecondary,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    _buildStepperBtn(
                      palette: palette,
                      icon: Icons.chevron_right_rounded,
                      label: context.tr('Khoảng thời gian sau', 'Next period'),
                      onTap: () => _shiftBrowse(1),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                SmoothAnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: KeyedSubtree(
                    key: ValueKey<String>(
                      '${_level.name}_${_browseYear}_${_browseMonth}_$_yearPageStart',
                    ),
                    child: switch (_level) {
                      _PickerLevel.day => _buildDayGrid(
                        palette,
                        now,
                        isEnglish,
                      ),
                      _PickerLevel.month => _buildMonthGrid(
                        palette,
                        now,
                        isEnglish,
                      ),
                      _PickerLevel.year => _buildYearGrid(palette, now),
                    },
                  ),
                ),
                const SizedBox(height: 14),

                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.primary,
                      foregroundColor: palette.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    onPressed: () => Navigator.of(context).pop(_draftDate),
                    child: Text(
                      _previewConfirmText(isEnglish),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLevelTab(
    _PickerLevel target,
    String label,
    SmartTaskPalette palette,
  ) {
    final active = _level == target;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() {
          if (target == _PickerLevel.year) {
            _yearPageStart = (_browseYear ~/ 12) * 12;
          }
          _level = target;
        }),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: active ? palette.onPrimary : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepperBtn({
    required SmartTaskPalette palette,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: label,
      child: Material(
        color: palette.bgMid.withValues(alpha: 0.6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: palette.glassBorder),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 18, color: palette.textPrimary),
          ),
        ),
      ),
    );
  }

  Widget _buildDayGrid(SmartTaskPalette palette, DateTime now, bool isEnglish) {
    final first = DateTime(_browseYear, _browseMonth, 1);
    final daysInMonth = DateTime(_browseYear, _browseMonth + 1, 0).day;
    final leadingBlanks = first.weekday - 1;
    final totalCells = leadingBlanks + daysInMonth;
    final draftMonday = _mondayOf(_draftDate);
    final draftSunday = DateTime(
      draftMonday.year,
      draftMonday.month,
      draftMonday.day + 6,
    );
    final headers = isEnglish
        ? const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']
        : const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: headers
              .map(
                (h) => Expanded(
                  child: Center(
                    child: Text(
                      h,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: totalCells,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 5,
            crossAxisSpacing: 5,
            childAspectRatio: 1.15,
          ),
          itemBuilder: (_, idx) {
            if (idx < leadingBlanks) return const SizedBox.shrink();
            final dayNum = idx - leadingBlanks + 1;
            final cellDate = DateTime(_browseYear, _browseMonth, dayNum);
            final isSelected =
                cellDate.year == _draftDate.year &&
                cellDate.month == _draftDate.month &&
                cellDate.day == _draftDate.day;
            final isInSelectedWeek =
                widget.viewMode == CalendarViewMode.week &&
                !cellDate.isBefore(draftMonday) &&
                !cellDate.isAfter(draftSunday);
            final isToday =
                cellDate.year == now.year &&
                cellDate.month == now.month &&
                cellDate.day == now.day;

            return Material(
              color: isSelected
                  ? palette.primary
                  : isInSelectedWeek
                  ? palette.primary.withValues(alpha: 0.16)
                  : Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: isSelected
                      ? palette.primary
                      : isToday
                      ? palette.primary.withValues(alpha: 0.65)
                      : palette.glassBorder.withValues(alpha: 0.35),
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.of(context).pop(cellDate),
                child: Center(
                  child: Text(
                    '$dayNum',
                    style: TextStyle(
                      color: isSelected
                          ? palette.onPrimary
                          : isInSelectedWeek
                          ? palette.primary
                          : palette.textPrimary,
                      fontWeight: isSelected || isToday
                          ? FontWeight.w800
                          : FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildMonthGrid(
    SmartTaskPalette palette,
    DateTime now,
    bool isEnglish,
  ) {
    return GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 12,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.25,
      ),
      itemBuilder: (_, idx) {
        final month = idx + 1;
        final isSelected =
            _browseYear == _draftDate.year && month == _draftDate.month;
        final isCurrentMonth = _browseYear == now.year && month == now.month;
        final label = isEnglish
            ? DateTimeUtils.formatEnglishMonth(
                DateTime(_browseYear, month),
                includeYear: false,
              )
            : 'Tháng ${month.toString().padLeft(2, '0')}';

        return Material(
          color: isSelected
              ? palette.primary
              : palette.bgMid.withValues(alpha: 0.55),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
            side: BorderSide(
              color: isSelected
                  ? palette.primary
                  : isCurrentMonth
                  ? palette.primary.withValues(alpha: 0.65)
                  : palette.glassBorder,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            onTap: () {
              final next = _clampedDate(_browseYear, month, _draftDate.day);
              if (widget.viewMode == CalendarViewMode.month) {
                Navigator.of(context).pop(next);
              } else {
                setState(() {
                  _browseMonth = month;
                  _draftDate = next;
                  _level = _PickerLevel.day;
                });
              }
            },
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: isSelected ? palette.onPrimary : palette.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildYearGrid(SmartTaskPalette palette, DateTime now) {
    return GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 12,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.25,
      ),
      itemBuilder: (_, idx) {
        final year = _yearPageStart + idx;
        final isSelected = year == _browseYear;
        final isCurrentYear = year == now.year;

        return Material(
          color: isSelected
              ? palette.primary
              : palette.bgMid.withValues(alpha: 0.55),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
            side: BorderSide(
              color: isSelected
                  ? palette.primary
                  : isCurrentYear
                  ? palette.primary.withValues(alpha: 0.65)
                  : palette.glassBorder,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            onTap: () {
              final next = _clampedDate(year, _browseMonth, _draftDate.day);
              setState(() {
                _browseYear = year;
                _draftDate = next;
                _level = _PickerLevel.month;
              });
            },
            child: Center(
              child: Text(
                '$year',
                style: TextStyle(
                  color: isSelected ? palette.onPrimary : palette.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Thông số lưới lịch ngày chia theo từng bước 15 phút (40dp / 15 phút = 160dp / giờ).
const double kCalendarQuarterSlotHeight = 40.0;
const double kCalendarPxPerMinute = kCalendarQuarterSlotHeight / 15.0;
const double kCalendarTimelineTopPadding = 12.0;
const double kCalendarTimelineTotalHeight = 96 * kCalendarQuarterSlotHeight;
const double kCalendarTimeAxisWidth = 54.0;

class DayTimelineTaskLayout {
  final TaskModel task;
  final int startMinutes;
  final double visualEndMinutes;
  final double top;
  final double height;
  final int columnIndex;
  final int columnCount;

  const DayTimelineTaskLayout({
    required this.task,
    required this.startMinutes,
    required this.visualEndMinutes,
    required this.top,
    required this.height,
    required this.columnIndex,
    required this.columnCount,
  });
}

/// Tính tọa độ dọc (`top`, `height`) và chia cột song song cho các công việc chồng giờ trên lưới 15 phút.
List<DayTimelineTaskLayout> computeDayTimelineLayout(List<TaskModel> tasks) {
  if (tasks.isEmpty) return const [];

  final rawItems = <DayTimelineTaskLayout>[];
  const maxBottom = kCalendarTimelineTopPadding + kCalendarTimelineTotalHeight;

  for (final task in tasks) {
    final startMin = DateTimeUtils.parseTimeToMinutes(task.startTime)
        .clamp(0, 23 * 60 + 45);
    final startDt = DateTimeUtils.parseIsoToLocal(task.startTime);
    final endDt = DateTimeUtils.parseIsoToLocal(task.endTime);

    int durationMin;
    if (startDt != null && endDt != null && endDt.isAfter(startDt)) {
      durationMin = endDt.difference(startDt).inMinutes;
    } else {
      durationMin = task.estimatedDurationMinutes ?? 60;
    }
    final maxAllowedDuration = math.max(15, 1440 - startMin);
    durationMin = durationMin.clamp(15, maxAllowedDuration);

    final top = kCalendarTimelineTopPadding + startMin * kCalendarPxPerMinute;
    final desiredHeight = math.max(
      durationMin * kCalendarPxPerMinute - 3.0,
      37.0,
    );
    final height = math.min(desiredHeight, math.max(37.0, maxBottom - top));
    final visualEndMin = startMin + (height + 3.0) / kCalendarPxPerMinute;

    rawItems.add(
      DayTimelineTaskLayout(
        task: task,
        startMinutes: startMin,
        visualEndMinutes: visualEndMin,
        top: top,
        height: height,
        columnIndex: 0,
        columnCount: 1,
      ),
    );
  }

  rawItems.sort((a, b) {
    final c = a.startMinutes.compareTo(b.startMinutes);
    if (c != 0) return c;
    return b.visualEndMinutes.compareTo(a.visualEndMinutes);
  });

  final result = <DayTimelineTaskLayout>[];
  var cluster = <DayTimelineTaskLayout>[];
  double clusterMaxEnd = -1;

  void flushCluster() {
    if (cluster.isEmpty) return;
    final colEnds = <double>[];
    final assignedCols = <int>[];

    for (final item in cluster) {
      int placedCol = -1;
      for (int c = 0; c < colEnds.length; c++) {
        if (colEnds[c] <= item.startMinutes + 0.01) {
          placedCol = c;
          colEnds[c] = item.visualEndMinutes;
          break;
        }
      }
      if (placedCol == -1) {
        placedCol = colEnds.length;
        colEnds.add(item.visualEndMinutes);
      }
      assignedCols.add(placedCol);
    }

    final totalCols = colEnds.length;
    for (int i = 0; i < cluster.length; i++) {
      final item = cluster[i];
      result.add(
        DayTimelineTaskLayout(
          task: item.task,
          startMinutes: item.startMinutes,
          visualEndMinutes: item.visualEndMinutes,
          top: item.top,
          height: item.height,
          columnIndex: assignedCols[i],
          columnCount: totalCols,
        ),
      );
    }
    cluster = <DayTimelineTaskLayout>[];
    clusterMaxEnd = -1;
  }

  for (final item in rawItems) {
    if (cluster.isEmpty || item.startMinutes < clusterMaxEnd - 0.01) {
      cluster.add(item);
      if (item.visualEndMinutes > clusterMaxEnd) {
        clusterMaxEnd = item.visualEndMinutes;
      }
    } else {
      flushCluster();
      cluster.add(item);
      clusterMaxEnd = item.visualEndMinutes;
    }
  }
  flushCluster();
  return result;
}

class _DayTimelineGridPainter extends CustomPainter {
  final SmartTaskPalette palette;
  final int? hoverHour;
  final int? hoverMinute;

  const _DayTimelineGridPainter({
    required this.palette,
    required this.hoverHour,
    required this.hoverMinute,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final hourLinePaint = Paint()
      ..color = palette.glassBorder.withValues(alpha: 0.78)
      ..strokeWidth = 1.0;

    final halfHourLinePaint = Paint()
      ..color = palette.glassBorder.withValues(alpha: 0.44)
      ..strokeWidth = 0.8;

    final quarterLinePaint = Paint()
      ..color = palette.glassBorder.withValues(alpha: 0.28)
      ..strokeWidth = 0.7;

    final axisLinePaint = Paint()
      ..color = palette.glassBorder.withValues(alpha: 0.36)
      ..strokeWidth = 0.8;

    final lineStartX = kCalendarTimeAxisWidth;
    final lineEndX = size.width;

    // Đường kẻ dọc phân tách cột giờ và khung lịch
    canvas.drawLine(
      Offset(lineStartX, kCalendarTimelineTopPadding),
      Offset(
        lineStartX,
        kCalendarTimelineTopPadding + kCalendarTimelineTotalHeight,
      ),
      axisLinePaint,
    );

    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.right,
    );

    for (int slot = 0; slot <= 96; slot++) {
      final y = kCalendarTimelineTopPadding + slot * kCalendarQuarterSlotHeight;
      final hour = slot ~/ 4;
      final minute = (slot % 4) * 15;
      final isHour = minute == 0;
      final isHalf = minute == 30;
      final isHovered = slot < 96 && hoverHour == hour && hoverMinute == minute;

      final label = slot == 96
          ? '23:59'
          : '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

      final labelColor = isHovered
          ? palette.primary
          : isHour
          ? palette.textPrimary.withValues(alpha: 0.88)
          : isHalf
          ? palette.textSecondary.withValues(alpha: 0.78)
          : palette.textSecondary.withValues(alpha: 0.54);

      tp.text = TextSpan(
        text: label,
        style: TextStyle(
          color: labelColor,
          fontSize: isHour ? 11.5 : (isHalf ? 10.5 : 9.8),
          fontWeight: isHovered || isHour
              ? FontWeight.w700
              : (isHalf ? FontWeight.w600 : FontWeight.w500),
        ),
      );
      tp.layout(
        minWidth: kCalendarTimeAxisWidth - 8,
        maxWidth: kCalendarTimeAxisWidth - 8,
      );
      tp.paint(canvas, Offset(0, y - tp.height / 2));

      if (isHour) {
        canvas.drawLine(
          Offset(lineStartX, y),
          Offset(lineEndX, y),
          hourLinePaint,
        );
      } else if (isHalf) {
        canvas.drawLine(
          Offset(lineStartX, y),
          Offset(lineEndX, y),
          halfHourLinePaint,
        );
      } else {
        // Kẻ nét đứt mảnh cho các mốc :15 và :45
        const dashWidth = 4.0;
        const dashSpace = 4.0;
        double x = lineStartX;
        while (x < lineEndX) {
          final nextX = math.min(x + dashWidth, lineEndX);
          canvas.drawLine(Offset(x, y), Offset(nextX, y), quarterLinePaint);
          x += dashWidth + dashSpace;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DayTimelineGridPainter oldDelegate) {
    return oldDelegate.palette.isDark != palette.isDark ||
        oldDelegate.palette.glassBorder != palette.glassBorder ||
        oldDelegate.palette.primary != palette.primary ||
        oldDelegate.palette.textPrimary != palette.textPrimary ||
        oldDelegate.hoverHour != hoverHour ||
        oldDelegate.hoverMinute != hoverMinute;
  }
}

/// Dải công cụ vuốt ngang có hiệu ứng fade mờ động ở 2 mép trái/phải để gợi ý thao tác vuốt.
class _HorizontalFadeScrollStrip extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  const _HorizontalFadeScrollStrip({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return HorizontalFadeEdge(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: padding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < children.length; i++) ...[
              children[i],
              if (i < children.length - 1) const SizedBox(width: 6),
            ],
          ],
        ),
      ),
    );
  }
}

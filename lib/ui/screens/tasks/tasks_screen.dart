import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../core/utils/task_rules.dart';
import '../../../data/models/task_models.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/note_provider.dart';
import '../../../providers/task_provider.dart';
import '../../widgets/common/app_animations.dart';
import '../../widgets/common/eye_lock_icon.dart';
import '../../widgets/common/google_account_link_dialog.dart';
import '../../widgets/common/notification_bell_button.dart';
import '../../widgets/common/verify_password_dialog.dart';
import '../../widgets/common/workspace_category_dialogs.dart';
import '../../widgets/task/duplicate_schedule_modal.dart';
import '../../widgets/task/schedule_share_modal.dart';
import '../../widgets/task/task_form_modal.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _statusFilter =
      'ALL'; // ALL, TODO, IN_PROGRESS, OVERDUE, COMPLETED, HABITS
  int? _categoryFilterId;
  String _priorityFilter = 'ALL'; // ALL, URGENT, HIGH, MEDIUM, LOW
  bool _sortTimeDesc = true;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _isTaskPast(TaskModel t) {
    if (t.status == 'COMPLETED' || t.status == 'CANCELLED') return false;
    if (t.status == 'OVERDUE') return true;
    final end =
        DateTimeUtils.parseIsoToLocal(t.endTime) ??
        DateTimeUtils.parseIsoToLocal(t.startTime);
    if (end == null) return false;
    return end.isBefore(DateTime.now());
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

  Future<void> _quickShiftTask(
    TaskProvider tp,
    TaskModel task,
    Duration delta,
  ) async {
    if (task.id == null) return;
    final start = DateTimeUtils.parseIsoToLocal(task.startTime);
    final end = DateTimeUtils.parseIsoToLocal(task.endTime);
    if (start == null) {
      showValidationSnackBar(
        context,
        context.tr(
          'Công việc chưa có giờ bắt đầu.',
          'Task has no start time yet.',
        ),
      );
      return;
    }
    final nextStart = start.add(delta);
    final nextEnd = end?.add(delta);
    try {
      await tp.updateTask(
        task.id!,
        task.copyWith(
          startTime: DateTimeUtils.toLocalIso(nextStart),
          endTime: nextEnd != null ? DateTimeUtils.toLocalIso(nextEnd) : null,
        ),
      );
      if (mounted) {
        showValidationSnackBar(
          context,
          delta.inDays >= 1
              ? context.tr(
                  'Đã dời "${task.title}" sang ngày mai.',
                  'Moved "${task.title}" to tomorrow.',
                )
              : context.tr(
                  'Đã dời "${task.title}" thêm 1 giờ.',
                  'Shifted "${task.title}" by +1 hour.',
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

  Future<void> _confirmDeleteTask(TaskProvider tp, TaskModel task) async {
    if (task.id == null) return;
    final ok = await showSmoothDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Xóa công việc', 'Delete task')),
        content: Text(
          ctx.tr(
            'Xóa "${task.title}" khỏi lịch?',
            'Delete "${task.title}" from your schedule?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerFill,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('Xóa', 'Delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await tp.deleteTask(task.id!);
        if (mounted) {
          showValidationSnackBar(
            context,
            context.tr(
              'Đã xóa công việc "${task.title}".',
              'Deleted task "${task.title}".',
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
  }

  Future<void> _showHabitHistoryModal(TaskModel task, TaskProvider tp) async {
    if (task.id == null) return;
    await showSmoothBottomSheet(
      context: context,
      builder: (ctx) => _HabitHistorySheet(task: task, tp: tp),
    );
  }

  Future<void> _openWorkspaceSelector(TaskProvider tp) async {
    dismissKeyboard(context);
    final effectiveId = tp.selectedWorkspaceId ?? tp.resolveTargetWorkspaceId();
    await showWorkspacePickerSheet(
      context,
      allowAllOption: false,
      currentWorkspaceId: effectiveId,
      onSelected: (wsId) {
        tp.selectWorkspace(wsId);
        if (mounted) {
          setState(() => _categoryFilterId = null);
        }
        context.read<NoteProvider>().fetchNotes(workspaceId: wsId);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final baseTasks = tp.filteredTasks;

    final totalCount = baseTasks.length;
    final todoCount = baseTasks
        .where((t) => t.status != 'COMPLETED' && !_isTaskPast(t))
        .length;
    final overdueCount = baseTasks.where(_isTaskPast).length;
    final completedCount = baseTasks
        .where((t) => t.status == 'COMPLETED')
        .length;
    final habitCount = baseTasks
        .where((t) => t.isRecurring || t.streakCount >= 2)
        .length;

    final validCategoryId =
        tp.filteredCategories.any((c) => c.id == _categoryFilterId)
        ? _categoryFilterId
        : null;

    final displayed = baseTasks.where((t) {
      if (_statusFilter == 'TODO') {
        if (t.status == 'COMPLETED' || _isTaskPast(t)) return false;
      } else if (_statusFilter == 'IN_PROGRESS') {
        if (t.status != 'IN_PROGRESS' || _isTaskPast(t)) return false;
      } else if (_statusFilter == 'OVERDUE') {
        if (!_isTaskPast(t)) return false;
      } else if (_statusFilter == 'COMPLETED') {
        if (t.status != 'COMPLETED') return false;
      } else if (_statusFilter == 'HABITS') {
        if (!t.isRecurring && t.streakCount < 2) return false;
      }

      if (validCategoryId != null && t.categoryId != validCategoryId) {
        return false;
      }
      if (_priorityFilter != 'ALL' && t.priority != _priorityFilter) {
        return false;
      }
      if (_searchQuery.trim().isNotEmpty) {
        final matchTitle = DateTimeUtils.matchesSearch(t.title, _searchQuery);
        final matchNote = DateTimeUtils.matchesSearch(
          t.description ?? t.note ?? '',
          _searchQuery,
        );
        if (!matchTitle && !matchNote) return false;
      }
      return true;
    }).toList()..sort((a, b) => compareTasksByTime(a, b, descending: _sortTimeDesc));

    final displayedSignature = displayed.isEmpty
        ? 'empty'
        : '$_sortTimeDesc|${displayed.map((t) => '${t.id ?? t.title.hashCode}:${t.status}').join(',')}';

    final activeList = displayed.where((t) => t.status != 'COMPLETED').toList();
    final completedList = displayed
        .where((t) => t.status == 'COMPLETED')
        .toList();

    final keyboardOpen = KeyboardVisibilityScope.isOpen(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Scaffold already reserves viewPadding.bottom + 16dp FAB margin, so only
    // add the floating bottom nav bar height above the system bar.
    final fabBottomPadding =
        (bottomInset - MediaQuery.viewPaddingOf(context).bottom - 6.0).clamp(
          0.0,
          bottomInset,
        );
    final listBottomPadding = bottomInset + 80.0;

    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      floatingActionButton: keyboardOpen
          ? null
          : Padding(
              padding: EdgeInsets.only(bottom: fabBottomPadding),
              child: FloatingActionButton(
                tooltip: context.tr('Thêm công việc', 'Add task'),
                backgroundColor: palette.primary,
                foregroundColor: palette.onPrimary,
                onPressed: () => showTaskFormModal(context),
                child: const Icon(Icons.add_rounded, size: 28),
              ),
            ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => tp.fetchAllData(silent: false),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, 10, 16, listBottomPadding),
            children: [
              // 1. Top Bar: Chọn Không gian làm việc | Tìm kiếm công việc... | Thông báo
              Row(
                children: [
                  IconButton(
                    key: const Key('tasks_workspace_button'),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 38,
                    ),
                    tooltip: context.tr(
                      'Chọn không gian làm việc',
                      'Select workspace',
                    ),
                    onPressed: () => _openWorkspaceSelector(tp),
                    icon: Icon(
                      Icons.workspaces_outlined,
                      size: 23,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.only(left: 14, right: 4),
                      decoration: BoxDecoration(
                        color: palette.glassSurface.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _searchQuery.trim().isNotEmpty
                              ? palette.primary.withValues(alpha: 0.60)
                              : palette.glassBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: _searchQuery.trim().isNotEmpty
                                ? palette.primary
                                : palette.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _searchCtrl,
                              onChanged: (val) =>
                                  setState(() => _searchQuery = val),
                              textInputAction: TextInputAction.search,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: palette.textPrimary,
                                fontWeight: FontWeight.w500,
                              ),
                              decoration: InputDecoration(
                                hintText: context.tr(
                                  'Tìm kiếm công việc...',
                                  'Search tasks...',
                                ),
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
                          if (_searchQuery.isNotEmpty)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              icon: Icon(
                                Icons.close_rounded,
                                size: 17,
                                color: palette.textSecondary,
                              ),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                                dismissKeyboard(context);
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const NotificationBellButton(boxed: false, size: 40),
                ],
              ),
              const SizedBox(height: 12),

              // 2. 5 Compact KPI Status Filter Cards on one row
              Row(
                children: [
                  Expanded(
                    child: _kpiCard(
                      context.tr('Tất cả', 'All'),
                      totalCount,
                      palette.primary,
                      'ALL',
                      palette,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _kpiCard(
                      context.tr('Đang làm', 'Active'),
                      todoCount,
                      palette.info,
                      'TODO',
                      palette,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _kpiCard(
                      context.tr('Quá hạn', 'Overdue'),
                      overdueCount,
                      palette.danger,
                      'OVERDUE',
                      palette,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _kpiCard(
                      context.tr('Hoàn thành', 'Done'),
                      completedCount,
                      palette.success,
                      'COMPLETED',
                      palette,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _kpiCard(
                      context.tr('Thói quen', 'Habits'),
                      habitCount,
                      palette.warning,
                      'HABITS',
                      palette,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 3. 2 Outlined Floating-Label Filter Dropdowns: Độ ưu tiên | Nhóm phân loại
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: _outlinedFilterDropdown<String>(
                        palette: palette,
                        label: context.tr('Độ ưu tiên', 'Priority'),
                        value: _priorityFilter,
                        items: [
                          DropdownMenuItem(
                            value: 'ALL',
                            child: Text(
                              context.tr('Mọi ưu tiên', 'All priorities'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'URGENT',
                            child: Text(
                              context.tr('Khẩn cấp', 'Urgent'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'HIGH',
                            child: Text(
                              context.tr('Cao', 'High'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'MEDIUM',
                            child: Text(
                              context.tr('Trung bình', 'Medium'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'LOW',
                            child: Text(
                              context.tr('Thấp', 'Low'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        onChanged: (v) =>
                            setState(() => _priorityFilter = v ?? 'ALL'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _outlinedFilterDropdown<int?>(
                        palette: palette,
                        label: context.tr('Nhóm phân loại', 'Category'),
                        value: validCategoryId,
                        items: [
                          DropdownMenuItem<int?>(
                            value: null,
                            child: Text(
                              context.tr('Mọi nhóm', 'All categories'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ...tp.filteredCategories.map((cat) {
                            final dotColor = AppTheme.parseHexColor(
                              cat.colorCode,
                            );
                            return DropdownMenuItem<int?>(
                              value: cat.id,
                              child: Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: dotColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      AppStrings.of(context)
                                          .builtInCategoryName(cat.name),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                        onChanged: (v) => setState(() => _categoryFilterId = v),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Row(
                  children: [
                    Text(
                      context.tr(
                        '${displayed.length} công việc',
                        '${displayed.length} ${displayed.length == 1 ? 'task' : 'tasks'}',
                      ),
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      key: const Key('tasks_time_sort_toggle'),
                      borderRadius: BorderRadius.circular(10),
                      onTap: () =>
                          setState(() => _sortTimeDesc = !_sortTimeDesc),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: palette.bgMid.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: palette.glassBorder.withValues(alpha: 0.9),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              context.tr(
                                _sortTimeDesc
                                    ? 'Thời gian (Z → A)'
                                    : 'Thời gian (A → Z)',
                                _sortTimeDesc
                                    ? 'Time (Z → A)'
                                    : 'Time (A → Z)',
                              ),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.arrow_upward_rounded,
                              size: 14,
                              color: !_sortTimeDesc
                                  ? palette.primary
                                  : palette.textSecondary.withValues(
                                      alpha: 0.35,
                                    ),
                            ),
                            Icon(
                              Icons.arrow_downward_rounded,
                              size: 14,
                              color: _sortTimeDesc
                                  ? palette.primary
                                  : palette.textSecondary.withValues(
                                      alpha: 0.35,
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              SmoothFilterListTransition(
                child: KeyedSubtree(
                  key: ValueKey(displayedSignature),
                  child: displayed.isEmpty
                      ? Container(
                          padding: const EdgeInsets.all(32),
                          decoration: BoxDecoration(
                            color: palette.glassSurface.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: palette.glassBorder),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.task_alt_rounded,
                                size: 48,
                                color: palette.textSecondary,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                context.tr(
                                  'Chưa có công việc nào khớp bộ lọc.',
                                  'No tasks match your filters.',
                                ),
                                style: TextStyle(color: palette.textSecondary),
                              ),
                            ],
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ...activeList.map((t) => _taskCard(t, tp, palette)),
                            if (completedList.isNotEmpty) ...[
                              if (activeList.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Divider(
                                          color: palette.glassBorder,
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                        child: Text(
                                          context.tr(
                                            'Đã hoàn thành (${completedList.length})',
                                            'Completed (${completedList.length})',
                                          ),
                                          style: TextStyle(
                                            color: palette.textSecondary,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Divider(
                                          color: palette.glassBorder,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ...completedList.map(
                                (t) => _taskCard(t, tp, palette),
                              ),
                            ],
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _outlinedFilterDropdown<T>({
    required SmartTaskPalette palette,
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: palette.textSecondary,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        filled: true,
        fillColor: palette.bgMid.withValues(alpha: 0.35),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: palette.glassBorder.withValues(alpha: 0.9),
          ),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: palette.glassBorder.withValues(alpha: 0.9),
          ),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          dropdownColor: palette.glassSurface,
          borderRadius: BorderRadius.circular(14),
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 19,
            color: palette.textSecondary,
          ),
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _kpiCard(
    String label,
    int count,
    Color color,
    String targetStatus,
    SmartTaskPalette palette,
  ) {
    final selected = _statusFilter == targetStatus;
    return TapScaleEffect(
      pressedScale: 0.94,
      onTap: () => setState(() => _statusFilter = targetStatus),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.16)
              : palette.glassSurface.withValues(alpha: 0.90),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? color : palette.glassBorder,
            width: selected ? 1.3 : 1.0,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: selected ? palette.textPrimary : palette.textSecondary,
                  fontSize: 10.8,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
              decoration: BoxDecoration(
                color: color.withValues(alpha: selected ? 0.24 : 0.14),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                '$count',
                maxLines: 1,
                style: TextStyle(
                  color: color,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _taskCard(TaskModel task, TaskProvider tp, SmartTaskPalette palette) {
    final masked = task.isLocked && !tp.isTaskTemporarilyUnlocked(task.id);
    final accent = tp.resolveTaskCategoryColor(task);
    final isPast = _isTaskPast(task);
    final isDone = task.status == 'COMPLETED';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = masked
        ? palette.glassSurface.withValues(alpha: 0.92)
        : Color.alphaBlend(
            accent.withValues(alpha: isDark ? 0.14 : 0.08),
            palette.glassSurface.withValues(alpha: 0.94),
          );

    return TapScaleEffect(
      pressedScale: 0.98,
      onTap: () => _openTask(task),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isPast
                ? palette.danger.withValues(alpha: 0.55)
                : (masked
                      ? palette.glassBorder
                      : accent.withValues(alpha: isDark ? 0.42 : 0.34)),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Left: Circular tick done button (or lock icon when masked), vertically centered
            if (!masked)
              SizedBox(
                width: 34,
                height: 34,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () async {
                      final wasDone = task.status == 'COMPLETED';
                      final ok = await tp.toggleTaskCompleted(task);
                      if (!mounted) return;
                      if (ok) {
                        showValidationSnackBar(
                          context,
                          wasDone
                              ? context.tr(
                                  'Đã mở lại công việc "${task.title}".',
                                  'Reopened task "${task.title}".',
                                )
                              : context.tr(
                                  'Đã hoàn thành "${task.title}"!',
                                  'Completed "${task.title}"!',
                                ),
                          isError: false,
                        );
                      } else if (tp.errorMessage != null) {
                        showValidationSnackBar(
                          context,
                          context.errorText(tp.errorMessage!),
                        );
                      }
                    },
                    child: Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDone
                              ? palette.success.withValues(alpha: 0.14)
                              : Colors.transparent,
                          border: Border.all(
                            color: isDone
                                ? palette.success
                                : palette.textSecondary.withValues(alpha: 0.55),
                            width: isDone ? 2.0 : 1.8,
                          ),
                        ),
                        child: isDone
                            ? Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: palette.success,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                width: 34,
                height: 34,
                child: Center(
                  child: EyeLockIcon(
                    locked: true,
                    size: 21,
                    color: palette.warning,
                  ),
                ),
              ),
            const SizedBox(width: 10),

            // Center: Title, note, location, tag chips
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          masked
                              ? context.tr(
                                  '🔒 Công việc riêng tư',
                                  '🔒 Private task',
                                )
                              : task.title,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                            height: 1.25,
                          ),
                        ),
                      ),
                      if (task.isShared)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Icon(
                            Icons.group_rounded,
                            size: 15,
                            color: palette.info,
                          ),
                        ),
                    ],
                  ),
                  if (!masked &&
                      (task.description ?? task.note ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        task.description ?? task.note ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12.2,
                          height: 1.3,
                        ),
                      ),
                    ),
                  if (!masked && (task.locationName ?? '').trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 13,
                            color: palette.primary,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              task.locationName!.trim(),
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
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (task.startTime != null)
                        _tagChip(
                          '${DateTimeUtils.formatIsoToDisplayDate(task.startTime, isEnglish: context.isEn)} ${DateTimeUtils.extractHHmm(task.startTime)}',
                          isPast ? palette.danger : palette.primary,
                          palette,
                          cardBg,
                        ),
                      _tagChip(
                        _priorityLabel(task.priority),
                        _priorityColor(task.priority, palette),
                        palette,
                        cardBg,
                      ),
                      _tagChip(
                        _quadrantLabel(task.eisenhowerQuadrant),
                        palette.info,
                        palette,
                        cardBg,
                      ),
                      if (isPast)
                        _tagChip(
                          context.tr('Quá hạn', 'Overdue'),
                          palette.danger,
                          palette,
                          cardBg,
                        ),
                      if (task.subtasksCount > 0)
                        _tagChip(
                          context.tr(
                            'Việc nhỏ ${task.completedSubtasksCount}/${task.subtasksCount}',
                            'Subtasks ${task.completedSubtasksCount}/${task.subtasksCount}',
                          ),
                          palette.purple,
                          palette,
                          cardBg,
                        ),
                      if ((task.isRecurring || task.streakCount >= 2) &&
                          task.id != null)
                        GestureDetector(
                          onTap: () => _showHabitHistoryModal(task, tp),
                          child: _tagChip(
                            tp.isHabitCheckedToday(task.id!)
                                ? context.tr(
                                    '🔥 ${task.streakCount}d (Đã check-in)',
                                    '🔥 ${task.streakCount}d (Checked in)',
                                  )
                                : context.tr(
                                    '🔥 ${task.streakCount}d (Nhật ký)',
                                    '🔥 ${task.streakCount}d (Log)',
                                  ),
                            palette.warning,
                            palette,
                            cardBg,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // Right: Vertically centered stacked actions (Trash on top, 3-dot menu below)
            if (!masked && task.id != null) ...[
              const SizedBox(width: 6),
              Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (!task.isShared)
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 32,
                          height: 32,
                        ),
                        tooltip: context.tr('Xóa công việc', 'Delete task'),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: palette.danger,
                        ),
                        onPressed: () => _confirmDeleteTask(tp, task),
                      ),
                    ),
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      tooltip: context.tr('Tùy chọn công việc', 'Task options'),
                      iconSize: 20,
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 20,
                        color: palette.textSecondary,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      onSelected: (action) async {
                        if (action == 'EDIT') {
                          await showTaskFormModal(context, task: task);
                        } else if (action == 'DUPLICATE') {
                          await showDuplicateScheduleModal(context, task: task);
                        } else if (action == 'SHIFT_1H') {
                          await _quickShiftTask(
                            tp,
                            task,
                            const Duration(hours: 1),
                          );
                        } else if (action == 'SHIFT_TOMORROW') {
                          await _quickShiftTask(
                            tp,
                            task,
                            const Duration(days: 1),
                          );
                        } else if (action == 'SHARE') {
                          await showScheduleShareModal(
                            context,
                            taskId: task.id!,
                            taskTitle: task.title,
                            onUpdated: () => tp.fetchAllData(silent: true),
                          );
                        } else if (action == 'LOCK_HIDE') {
                          tp.lockTaskTemporarily(task.id!);
                          showValidationSnackBar(
                            context,
                            context.tr(
                              'Đã ẩn lại công việc riêng tư "${task.title}".',
                              'Hid private task "${task.title}" again.',
                            ),
                            isError: false,
                          );
                        } else if (action == 'LOCK_PERMANENT') {
                          if (!context.read<AuthProvider>().hasPassword) {
                            final linked = await showGoogleAccountLinkDialog(
                              context,
                            );
                            if (!mounted || !linked) return;
                          }
                          try {
                            await tp.updateTask(
                              task.id!,
                              task.copyWith(isLocked: true),
                            );
                            tp.lockTaskTemporarily(task.id!);
                            if (mounted) {
                              showValidationSnackBar(
                                context,
                                context.tr(
                                  'Đã khóa riêng tư "${task.title}".',
                                  'Locked "${task.title}" as private.',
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
                        } else if (action == 'UNLOCK_PERMANENT') {
                          try {
                            await tp.updateTask(
                              task.id!,
                              task.copyWith(isLocked: false),
                            );
                            if (mounted) {
                              showValidationSnackBar(
                                context,
                                context.tr(
                                  'Đã gỡ khóa "${task.title}".',
                                  'Unlocked "${task.title}".',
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
                      },
                      itemBuilder: (ctx) => [
                        PopupMenuItem(
                          value: 'EDIT',
                          child: Row(
                            children: [
                              const Icon(Icons.edit_outlined, size: 18),
                              const SizedBox(width: 10),
                              Text(ctx.tr('Chỉnh sửa', 'Edit')),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'DUPLICATE',
                          child: Row(
                            children: [
                              const Icon(Icons.copy_all_rounded, size: 18),
                              const SizedBox(width: 10),
                              Text(
                                ctx.tr(
                                  'Nhân bản lịch trình',
                                  'Duplicate schedule',
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (task.startTime != null) ...[
                          PopupMenuItem(
                            value: 'SHIFT_1H',
                            child: Row(
                              children: [
                                const Icon(Icons.schedule_rounded, size: 18),
                                const SizedBox(width: 10),
                                Text(ctx.tr('Dời +1 giờ', 'Shift +1 hour')),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'SHIFT_TOMORROW',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.event_repeat_rounded,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  ctx.tr(
                                    'Dời sang ngày mai',
                                    'Move to tomorrow',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (!task.isShared)
                          PopupMenuItem(
                            value: 'SHARE',
                            child: Row(
                              children: [
                                const Icon(Icons.share_outlined, size: 18),
                                const SizedBox(width: 10),
                                Text(
                                  ctx.tr(
                                    'Chia sẻ lịch trình',
                                    'Share schedule',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (task.isLocked) ...[
                          PopupMenuItem(
                            value: 'LOCK_HIDE',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.visibility_off_outlined,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Text(ctx.tr('Ẩn tạm thời', 'Hide again')),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'UNLOCK_PERMANENT',
                            child: Row(
                              children: [
                                const Icon(Icons.lock_open_rounded, size: 18),
                                const SizedBox(width: 10),
                                Text(
                                  ctx.tr(
                                    'Gỡ khóa riêng tư',
                                    'Remove privacy lock',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else if (!task.isShared)
                          PopupMenuItem(
                            value: 'LOCK_PERMANENT',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.visibility_off_outlined,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  ctx.tr('Khóa riêng tư', 'Lock as private'),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tagChip(
    String label,
    Color color,
    SmartTaskPalette palette,
    Color cardBg,
  ) {
    final pillBg = Color.alphaBlend(
      color.withValues(alpha: palette.isDark ? 0.18 : 0.13),
      cardBg,
    );
    final readable = palette.readableAccent(color, surface: pillBg);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: pillBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: readable.withValues(alpha: palette.isDark ? 0.24 : 0.20),
          width: 0.75,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: readable,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  String _quadrantLabel(String q) {
    switch (q) {
      case 'DO_FIRST':
        return 'Q1';
      case 'DELEGATE':
        return 'Q3';
      case 'DONT_DO':
        return 'Q4';
      default:
        return 'Q2';
    }
  }

  String _priorityLabel(String p) => AppStrings.of(context).priorityLabel(p);

  Color _priorityColor(String p, SmartTaskPalette palette) {
    switch (p) {
      case 'URGENT':
        return palette.danger;
      case 'HIGH':
        return palette.warning;
      case 'LOW':
        return palette.info;
      default:
        return palette.primary;
    }
  }
}

class _HabitHistorySheet extends StatefulWidget {
  final TaskModel task;
  final TaskProvider tp;
  const _HabitHistorySheet({required this.task, required this.tp});

  @override
  State<_HabitHistorySheet> createState() => _HabitHistorySheetState();
}

class _HabitHistorySheetState extends State<_HabitHistorySheet> {
  List<HabitLogModel> _logs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.tp.getTaskHabitLogs(widget.task.id!);
      if (mounted) setState(() => _logs = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final checkedToday = widget.tp.isHabitCheckedToday(widget.task.id!);
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom + media.padding.bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.68),
      decoration: BoxDecoration(
        color: palette.glassSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.local_fire_department_rounded, color: palette.warning),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr(
                    'Chuỗi thói quen: ${widget.task.title}',
                    'Habit streak: ${widget.task.title}',
                  ),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          Text(
            context.tr(
              'Chuỗi hiện tại: ${widget.task.streakCount} ngày',
              'Current streak: ${widget.task.streakCount} ${widget.task.streakCount == 1 ? 'day' : 'days'}',
            ),
            style: TextStyle(
              color: palette.warning,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    try {
                      await widget.tp.checkInHabit(
                        widget.task.id!,
                        status: 'COMPLETED',
                      );
                      await _load();
                    } catch (e) {
                      if (context.mounted) {
                        showValidationSnackBar(
                          context,
                          context.errorText(ApiErrorParser.parse(e)),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.check_rounded, size: 17),
                  label: Text(
                    checkedToday
                        ? context.tr('Đã hoàn thành hôm nay', 'Completed today')
                        : context.tr('Check-in hôm nay', 'Check in today'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () async {
                  try {
                    await widget.tp.checkInHabit(
                      widget.task.id!,
                      status: 'SKIPPED',
                    );
                    await _load();
                  } catch (e) {
                    if (context.mounted) {
                      showValidationSnackBar(
                        context,
                        context.errorText(ApiErrorParser.parse(e)),
                      );
                    }
                  }
                },
                child: Text(context.tr('Bỏ qua hôm nay', 'Skip today')),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            context.tr(
              'Lịch sử Check-in (${_logs.length})',
              'Check-in history (${_logs.length})',
            ),
            style: TextStyle(
              color: palette.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _logs.isEmpty
                ? Center(
                    child: Text(
                      context.tr(
                        'Chưa có lịch sử check-in.',
                        'No check-in history yet.',
                      ),
                      style: TextStyle(color: palette.textSecondary),
                    ),
                  )
                : ListView.separated(
                    itemCount: _logs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final log = _logs[i];
                      final done = log.status == 'COMPLETED';
                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        tileColor: palette.bgMid.withValues(alpha: 0.6),
                        leading: Icon(
                          done
                              ? Icons.check_circle_rounded
                              : Icons.fast_forward_rounded,
                          color: done ? palette.success : palette.warning,
                        ),
                        title: Text(
                          DateTimeUtils.formatIsoToDisplayDate(
                            log.checkInDate,
                            isEnglish: context.isEn,
                          ),
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing: Text(
                          done
                              ? context.tr('Hoàn thành', 'Completed')
                              : context.tr('Đã bỏ qua', 'Skipped'),
                          style: TextStyle(
                            color: done ? palette.success : palette.warning,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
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
}

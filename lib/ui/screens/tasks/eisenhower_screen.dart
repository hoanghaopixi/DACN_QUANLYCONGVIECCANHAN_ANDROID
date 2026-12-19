import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../core/utils/task_rules.dart';
import '../../../data/models/task_models.dart';
import '../../../providers/task_provider.dart';
import '../../widgets/common/app_animations.dart';
import '../../widgets/common/app_background.dart';
import '../../widgets/common/verify_password_dialog.dart';
import '../../widgets/common/workspace_category_dialogs.dart';
import '../../widgets/task/task_form_modal.dart';

class EisenhowerScreen extends StatefulWidget {
  final DateTime? initialNow;

  const EisenhowerScreen({super.key, this.initialNow});

  /// Kiểm tra công việc có nằm trong khoảng [fromDate, toDate] (tính theo ngày, bao gồm cả 2 đầu).
  static bool matchesDateRange(
    TaskModel task,
    DateTime fromDate,
    DateTime toDate,
  ) {
    final startDt = DateTimeUtils.parseIsoToLocal(task.startTime);
    final endDt = DateTimeUtils.parseIsoToLocal(task.endTime);
    if (startDt == null && endDt == null) return false;

    final effectiveStart = startDt ?? endDt!;
    final effectiveEnd = endDt ?? startDt!;
    final startDay =
        DateTime(effectiveStart.year, effectiveStart.month, effectiveStart.day);
    final endDay =
        DateTime(effectiveEnd.year, effectiveEnd.month, effectiveEnd.day);
    final fromDay = DateTime(fromDate.year, fromDate.month, fromDate.day);
    final toDay = DateTime(toDate.year, toDate.month, toDate.day);

    return !endDay.isBefore(fromDay) && !startDay.isAfter(toDay);
  }

  @override
  State<EisenhowerScreen> createState() => _EisenhowerScreenState();
}

class _EisenhowerScreenState extends State<EisenhowerScreen> {
  late DateTime _fromDate;
  late DateTime _toDate;
  bool _dateFilterEnabled = true;

  @override
  void initState() {
    super.initState();
    _resetToDefaultWeek();
  }

  void _resetToDefaultWeek() {
    final now = widget.initialNow ?? DateTime.now();
    _fromDate = DateTime(now.year, now.month, now.day);
    _toDate = _fromDate.add(const Duration(days: 6));
    _dateFilterEnabled = true;
  }

  bool get _isDefaultOneWeek {
    if (!_dateFilterEnabled) return false;
    final now = widget.initialNow ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekEnd = today.add(const Duration(days: 6));
    return _fromDate == today && _toDate == weekEnd;
  }

  Future<void> _pickFromDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fromDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: context.tr('Chọn từ ngày', 'Select start date'),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _fromDate = DateTime(picked.year, picked.month, picked.day);
      if (_toDate.isBefore(_fromDate)) {
        _toDate = _fromDate;
      }
      _dateFilterEnabled = true;
    });
  }

  Future<void> _pickToDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _toDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: context.tr('Chọn đến ngày', 'Select end date'),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _toDate = DateTime(picked.year, picked.month, picked.day);
      if (_fromDate.isAfter(_toDate)) {
        _fromDate = _toDate;
      }
      _dateFilterEnabled = true;
    });
  }

  Future<void> _openTask(BuildContext context, TaskModel task) async {
    final tp = context.read<TaskProvider>();
    if (task.isLocked && !tp.isTaskTemporarilyUnlocked(task.id)) {
      final ok = await showVerifyPasswordDialog(context);
      if (!ok || !context.mounted) return;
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
    if (context.mounted) {
      await showTaskFormModal(context, task: task);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final matrix = tp.eisenhowerMatrix;

    List<TaskModel> filterTasks(List<TaskModel> list) {
      final filtered = list.where((t) {
        final wsMatch = tp.selectedWorkspaceId == null ||
            t.workspaceId == tp.selectedWorkspaceId ||
            t.workspaceId == null ||
            t.isShared;
        if (!wsMatch) return false;
        if (_dateFilterEnabled &&
            !EisenhowerScreen.matchesDateRange(t, _fromDate, _toDate)) {
          return false;
        }
        return true;
      }).toList();
      filtered.sort(compareTasksNewestFirst);
      return filtered;
    }

    final q1Tasks = filterTasks(matrix['DO_FIRST'] ?? []);
    final q2Tasks = filterTasks(matrix['SCHEDULE'] ?? []);
    final q3Tasks = filterTasks(matrix['DELEGATE'] ?? []);
    final q4Tasks = filterTasks(matrix['DONT_DO'] ?? []);
    final totalMatched =
        q1Tasks.length + q2Tasks.length + q3Tasks.length + q4Tasks.length;

    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(context.tr('Ma trận ưu tiên', 'Priority Matrix'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        body: RefreshIndicator(
          onRefresh: () => tp.fetchAllData(silent: false),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, 8, 16, 28 + bottomInset),
            children: [
              const WorkspaceSelectorBar(),
              const SizedBox(height: 10),
              _buildDateFilterCard(context, palette, totalMatched),
              const SizedBox(height: 12),
              _quadrantBox(
                context,
                title: context.tr(
                  'Q1 • Làm ngay (Khẩn cấp & Quan trọng)',
                  'Q1 • Do First (Urgent & Important)',
                ),
                color: palette.danger,
                quadrantKey: 'DO_FIRST',
                tasks: q1Tasks,
                palette: palette,
                tp: tp,
              ),
              const SizedBox(height: 12),
              _quadrantBox(
                context,
                title: context.tr(
                  'Q2 • Lên lịch (Quan trọng, Không khẩn cấp)',
                  'Q2 • Schedule (Important, Not Urgent)',
                ),
                color: palette.primary,
                quadrantKey: 'SCHEDULE',
                tasks: q2Tasks,
                palette: palette,
                tp: tp,
              ),
              const SizedBox(height: 12),
              _quadrantBox(
                context,
                title: context.tr(
                  'Q3 • Ủy quyền (Khẩn cấp, Ít quan trọng)',
                  'Q3 • Delegate (Urgent, Less Important)',
                ),
                color: palette.warning,
                quadrantKey: 'DELEGATE',
                tasks: q3Tasks,
                palette: palette,
                tp: tp,
              ),
              const SizedBox(height: 12),
              _quadrantBox(
                context,
                title: context.tr(
                  'Q4 • Loại bỏ / Hoãn lại',
                  'Q4 • Eliminate / Defer',
                ),
                color: palette.info,
                quadrantKey: 'DONT_DO',
                tasks: q4Tasks,
                palette: palette,
                tp: tp,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateFilterCard(
    BuildContext context,
    SmartTaskPalette palette,
    int totalMatched,
  ) {
    final fromLabel = DateTimeUtils.formatDisplayDate(_fromDate, isEnglish: context.isEn);
    final toLabel = DateTimeUtils.formatDisplayDate(_toDate, isEnglish: context.isEn);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: palette.glassSurface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _dateFilterEnabled
              ? palette.primary.withValues(alpha: 0.4)
              : palette.glassBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.date_range_rounded,
                size: 17,
                color: _dateFilterEnabled
                    ? palette.primary
                    : palette.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('Lọc theo khoảng ngày', 'Date range filter'),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  context.tr('$totalMatched việc', '$totalMatched ${totalMatched == 1 ? 'task' : 'tasks'}'),
                  style: TextStyle(
                    color: palette.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _datePickerButton(
                  key: const Key('eisenhower_from_date_btn'),
                  label: context.tr('Từ ngày', 'From'),
                  value: fromLabel,
                  active: _dateFilterEnabled,
                  palette: palette,
                  onTap: _pickFromDate,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 16,
                  color: palette.textSecondary,
                ),
              ),
              Expanded(
                child: _datePickerButton(
                  key: const Key('eisenhower_to_date_btn'),
                  label: context.tr('Đến ngày', 'To'),
                  value: toLabel,
                  active: _dateFilterEnabled,
                  palette: palette,
                  onTap: _pickToDate,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _quickFilterPill(
                key: const Key('eisenhower_preset_week_btn'),
                label: context.tr('1 tuần từ hôm nay', '1 week from today'),
                selected: _isDefaultOneWeek,
                palette: palette,
                onTap: () => setState(_resetToDefaultWeek),
              ),
              const SizedBox(width: 8),
              _quickFilterPill(
                key: const Key('eisenhower_preset_all_btn'),
                label: context.tr('Tất cả ngày', 'All dates'),
                selected: !_dateFilterEnabled,
                palette: palette,
                onTap: () => setState(() => _dateFilterEnabled = false),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _datePickerButton({
    Key? key,
    required String label,
    required String value,
    required bool active,
    required SmartTaskPalette palette,
    required VoidCallback onTap,
  }) {
    return Material(
      key: key,
      color: active
          ? palette.bgMid.withValues(alpha: 0.72)
          : palette.bgMid.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: active
                  ? palette.primary.withValues(alpha: 0.45)
                  : palette.glassBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 1),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: active
                            ? palette.textPrimary
                            : palette.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 13,
                    color: active ? palette.primary : palette.textSecondary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickFilterPill({
    Key? key,
    required String label,
    required bool selected,
    required SmartTaskPalette palette,
    required VoidCallback onTap,
  }) {
    return Material(
      key: key,
      color: selected
          ? palette.primary.withValues(alpha: 0.18)
          : palette.bgMid.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? palette.primary.withValues(alpha: 0.7)
                  : palette.glassBorder,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? palette.primary : palette.textSecondary,
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _quadrantBox(
    BuildContext context, {
    required String title,
    required Color color,
    required String quadrantKey,
    required List<TaskModel> tasks,
    required SmartTaskPalette palette,
    required TaskProvider tp,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.glassSurface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${tasks.length}',
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: context.tr(
                  'Thêm công việc vào góc này',
                  'Add task to this quadrant',
                ),
                onPressed: () =>
                    showTaskFormModal(context, initialQuadrant: quadrantKey),
                icon: Icon(Icons.add_circle_outline_rounded,
                    size: 19, color: color),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (tasks.isEmpty)
            Text(context.tr('Trống', 'Empty'),
                style: TextStyle(color: palette.textSecondary, fontSize: 12.5))
          else
            ...tasks.map((t) {
              final masked = t.isLocked && !tp.isTaskTemporarilyUnlocked(t.id);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: palette.bgMid.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.glassBorder),
                ),
                child: Row(
                  children: [
                    if (!masked && !t.isReadOnlyShared)
                      Checkbox(
                        visualDensity: VisualDensity.compact,
                        value: t.status == 'COMPLETED',
                        activeColor: palette.primary,
                        checkColor: palette.onPrimary,
                        onChanged: (_) async {
                          final wasDone = t.status == 'COMPLETED';
                          final ok = await tp.toggleTaskCompleted(t);
                          if (!context.mounted) return;
                          if (!ok && tp.errorMessage != null) {
                            showValidationSnackBar(context, context.errorText(tp.errorMessage!));
                          } else if (ok) {
                            showValidationSnackBar(
                              context,
                              wasDone
                                  ? context.tr(
                                      'Đã mở lại công việc "${t.title}".',
                                      'Reopened task "${t.title}".',
                                    )
                                  : context.tr(
                                      'Đã hoàn thành "${t.title}"!',
                                      'Completed "${t.title}"!',
                                    ),
                              isError: false,
                            );
                          }
                        },
                      ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _openTask(context, t),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              masked
                                  ? context.tr(
                                      '🔒 Công việc riêng tư',
                                      '🔒 Private task',
                                    )
                                  : t.title,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                                decoration: t.status == 'COMPLETED'
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            if (!masked && t.startTime != null)
                              Text(
                                '${DateTimeUtils.formatIsoToDisplayDate(t.startTime, isEnglish: context.isEn)} ${DateTimeUtils.extractHHmm(t.startTime)}',
                                style: TextStyle(
                                    color: palette.textSecondary, fontSize: 11),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (t.id != null && !t.isReadOnlyShared)
                      PopupMenuButton<String>(
                        tooltip: context.tr(
                          'Chuyển góc phần tư',
                          'Move quadrant',
                        ),
                        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                        onSelected: (q) async {
                          try {
                            await tp.moveTaskQuadrant(t.id!, q);
                            if (context.mounted) {
                              final label = q == 'DO_FIRST'
                                  ? 'Q1'
                                  : q == 'SCHEDULE'
                                      ? 'Q2'
                                      : q == 'DELEGATE'
                                          ? 'Q3'
                                          : 'Q4';
                              showValidationSnackBar(
                                context,
                                context.tr(
                                  'Đã chuyển "${t.title}" sang $label.',
                                  'Moved "${t.title}" to $label.',
                                ),
                                isError: false,
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              showValidationSnackBar(
                                  context, context.errorText(ApiErrorParser.parse(e)));
                            }
                          }
                        },
                        itemBuilder: (ctx) => [
                          PopupMenuItem(
                              value: 'DO_FIRST',
                              child: Text(ctx.tr(
                                  'Chuyển sang Q1', 'Move to Q1'))),
                          PopupMenuItem(
                              value: 'SCHEDULE',
                              child: Text(ctx.tr(
                                  'Chuyển sang Q2', 'Move to Q2'))),
                          PopupMenuItem(
                              value: 'DELEGATE',
                              child: Text(ctx.tr(
                                  'Chuyển sang Q3', 'Move to Q3'))),
                          PopupMenuItem(
                              value: 'DONT_DO',
                              child: Text(ctx.tr(
                                  'Chuyển sang Q4', 'Move to Q4'))),
                        ]
                            .where((item) => item.value != quadrantKey)
                            .toList(),
                      ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

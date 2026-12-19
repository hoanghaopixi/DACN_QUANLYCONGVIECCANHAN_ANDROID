import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../core/utils/task_rules.dart';
import '../../../data/models/task_models.dart';
import '../../../data/models/workspace_models.dart';
import '../../../data/services/task_service.dart';
import '../../../providers/task_provider.dart';
import '../common/app_animations.dart';

/// Hộp thoại "Nhân bản lịch trình" đồng bộ 100% logic & giao diện với bản Web (`WeeklyCalendar.tsx`):
/// - Tab 1: **Theo Thứ** (chọn phân loại công việc, preset `2-4-6` / `3-5-7` / `T2-T6`, từng ngày `T2..CN`, phạm vi `Tuần tới` / `Tuần này` / `2 tuần tới`)
/// - Tab 2: **Theo tuần** (`+1 tuần`, `+2 tuần`, `+4 tuần`, hoặc tùy chỉnh 1–12 tuần)
/// - Tab 3: **Ngày mai** (`Ngày mai +1 ngày`, `Ngày mốt +2 ngày`, hoặc tùy chỉnh 1–14 ngày liên tiếp)
Future<int?> showDuplicateScheduleModal(
  BuildContext context, {
  required TaskModel task,
}) {
  return showSmoothDialog<int?>(
    context: context,
    builder: (_) => _DuplicateScheduleDialog(task: task),
  );
}

enum _DuplicateMode { days, week, day }

enum _DuplicateWeekScope { nextWeek, thisWeek, twoWeeks }

class _DuplicateScheduleDialog extends StatefulWidget {
  final TaskModel task;

  const _DuplicateScheduleDialog({required this.task});

  @override
  State<_DuplicateScheduleDialog> createState() =>
      _DuplicateScheduleDialogState();
}

class _DuplicateScheduleDialogState extends State<_DuplicateScheduleDialog> {
  final TaskService _taskService = TaskService();
  final TextEditingController _customCountCtrl = TextEditingController(
    text: '1',
  );

  _DuplicateMode _mode = _DuplicateMode.days;
  _DuplicateWeekScope _scope = _DuplicateWeekScope.nextWeek;

  // Dart weekday: 1 = T2, 2 = T3, ..., 6 = T7, 7 = CN
  late Set<int> _selectedWeekdays;
  int? _selectedCategoryId;
  late String _selectedCategoryType;
  String? _selectedColorCode;
  bool _duplicating = false;
  String Function(BuildContext)? _error;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    _selectedCategoryId = t.categoryId;
    _selectedCategoryType = t.categoryType ?? 'WORK';
    _selectedColorCode = t.colorCode;

    final start = DateTimeUtils.parseIsoToLocal(t.startTime) ?? DateTime.now();
    final dow = start.weekday; // 1..7
    if (dow == 1 || dow == 3 || dow == 5) {
      _selectedWeekdays = {1, 3, 5};
    } else if (dow == 2 || dow == 4 || dow == 6) {
      _selectedWeekdays = {2, 4, 6};
    } else {
      _selectedWeekdays = {dow};
    }
  }

  @override
  void dispose() {
    _customCountCtrl.dispose();
    super.dispose();
  }

  String _formatIsoLocalOffset(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$y-$m-${d}T$hh:$mm:$ss+07:00';
  }

  (DateTime, DateTime) _resolveBaseTimes() {
    final start =
        DateTimeUtils.parseIsoToLocal(widget.task.startTime) ?? DateTime.now();
    final parsedEnd = DateTimeUtils.parseIsoToLocal(widget.task.endTime);
    final end = (parsedEnd != null && parsedEnd.isAfter(start))
        ? parsedEnd
        : start.add(
            Duration(
              minutes: (widget.task.estimatedDurationMinutes ?? 60).clamp(
                15,
                720,
              ),
            ),
          );
    return (start, end);
  }

  bool _isAlreadyScheduled(
    List<TaskModel> existingTasks,
    DateTime targetStart,
  ) {
    final targetMs = targetStart.millisecondsSinceEpoch;
    final targetTitle = widget.task.title.trim().toLowerCase();
    for (final existing in existingTasks) {
      if (existing.startTime == null) continue;
      final parsed = DateTimeUtils.parseIsoToLocal(existing.startTime);
      if (parsed == null) continue;
      if ((parsed.millisecondsSinceEpoch - targetMs).abs() < 60000 &&
          existing.title.trim().toLowerCase() == targetTitle) {
        return true;
      }
    }
    return false;
  }

  TaskModel _buildClonePayload(DateTime newStart, DateTime newEnd) {
    final t = widget.task;
    return TaskModel(
      workspaceId: t.workspaceId,
      categoryId: _selectedCategoryId ?? t.categoryId,
      categoryType: _selectedCategoryType,
      title: t.title,
      description: t.description ?? t.note,
      note: t.note ?? t.description,
      priority: t.priority,
      status: 'TODO',
      eisenhowerQuadrant: t.eisenhowerQuadrant,
      startTime: _formatIsoLocalOffset(newStart),
      endTime: _formatIsoLocalOffset(newEnd),
      estimatedDurationMinutes: newEnd
          .difference(newStart)
          .inMinutes
          .clamp(15, 1440),
      colorCode: _selectedColorCode ?? t.colorCode,
      isLocked: t.isLocked,
      locationName: t.locationName,
      latitude: t.latitude,
      longitude: t.longitude,
      mapUrl: t.mapUrl,
      enableNearbySuggestion: t.enableNearbySuggestion,
    );
  }

  Future<void> _executeDuplicateByDays() async {
    if (_duplicating || _selectedWeekdays.isEmpty) return;
    setState(() {
      _duplicating = true;
      _error = null;
    });

    final tp = context.read<TaskProvider>();
    final (startBase, endBase) = _resolveBaseTimes();
    final duration = endBase.difference(startBase);
    final baseMonday = DateTime(
      startBase.year,
      startBase.month,
      startBase.day - (startBase.weekday - 1),
    );

    final int startWeekOffset;
    final int totalWeeks;
    switch (_scope) {
      case _DuplicateWeekScope.thisWeek:
        startWeekOffset = 0;
        totalWeeks = 1;
        break;
      case _DuplicateWeekScope.nextWeek:
        startWeekOffset = 1;
        totalWeeks = 1;
        break;
      case _DuplicateWeekScope.twoWeeks:
        startWeekOffset = 1;
        totalWeeks = 2;
        break;
    }

    final sortedDays = _selectedWeekdays.toList()..sort();
    final now = DateTime.now();
    int createdCount = 0;

    try {
      for (int w = 0; w < totalWeeks; w++) {
        final targetMonday = baseMonday.add(
          Duration(days: (startWeekOffset + w) * 7),
        );
        for (final dow in sortedDays) {
          final targetDay = targetMonday.add(Duration(days: dow - 1));
          final newStart = DateTime(
            targetDay.year,
            targetDay.month,
            targetDay.day,
            startBase.hour,
            startBase.minute,
          );
          final newEnd = newStart.add(duration);

          if (_scope == _DuplicateWeekScope.thisWeek &&
              newStart.isBefore(now.subtract(const Duration(hours: 1)))) {
            continue;
          }
          if ((newStart.millisecondsSinceEpoch -
                      startBase.millisecondsSinceEpoch)
                  .abs() <
              60000) {
            continue;
          }
          if (_isAlreadyScheduled(tp.tasks, newStart)) continue;

          await _taskService.createTask(_buildClonePayload(newStart, newEnd));
          createdCount++;
        }
      }

      await tp.fetchAllData(silent: true);
      if (!mounted) return;
      final dayLabelsMap = context.isEn
          ? const {
              1: 'Mon',
              2: 'Tue',
              3: 'Wed',
              4: 'Thu',
              5: 'Fri',
              6: 'Sat',
              7: 'Sun',
            }
          : const {
              1: 'T2',
              2: 'T3',
              3: 'T4',
              4: 'T5',
              5: 'T6',
              6: 'T7',
              7: 'CN',
            };
      final dayLabels = sortedDays.map((d) => dayLabelsMap[d]!).join(', ');
      showValidationSnackBar(
        context,
        createdCount > 0
            ? context.tr(
                'Đã nhân bản "${widget.task.title}" sang [$dayLabels] ($createdCount lịch mới).',
                'Duplicated "${widget.task.title}" to [$dayLabels] ($createdCount new ${createdCount == 1 ? 'event' : 'events'}).',
              )
            : context.tr(
                'Các khung giờ đã chọn cho "${widget.task.title}" đã có sẵn lịch hoặc đã qua.',
                'Selected slots for "${widget.task.title}" are already scheduled or in the past.',
              ),
        isError: false,
      );
      Navigator.of(context).pop(createdCount);
    } catch (e) {
      if (mounted) {
        setState(() {
          _duplicating = false;
          _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e));
        });
      }
    }
  }

  Future<void> _executeDuplicateWeekly(int weeksCount) async {
    if (_duplicating || weeksCount < 1) return;
    setState(() {
      _duplicating = true;
      _error = null;
    });

    final tp = context.read<TaskProvider>();
    final (startBase, endBase) = _resolveBaseTimes();
    final duration = endBase.difference(startBase);
    int createdCount = 0;

    try {
      for (int w = 1; w <= weeksCount; w++) {
        final newStart = startBase.add(Duration(days: w * 7));
        final newEnd = newStart.add(duration);
        if (_isAlreadyScheduled(tp.tasks, newStart)) continue;
        await _taskService.createTask(_buildClonePayload(newStart, newEnd));
        createdCount++;
      }

      await tp.fetchAllData(silent: true);
      if (!mounted) return;
      showValidationSnackBar(
        context,
        createdCount > 0
            ? context.tr(
                'Đã nhân bản "${widget.task.title}" sang $createdCount tuần tiếp theo.',
                'Duplicated "${widget.task.title}" to the next $createdCount ${createdCount == 1 ? 'week' : 'weeks'}.',
              )
            : context.tr(
                'Công việc "${widget.task.title}" đã có sẵn trong các tuần được chọn.',
                '"${widget.task.title}" already exists in the selected weeks.',
              ),
        isError: false,
      );
      Navigator.of(context).pop(createdCount);
    } catch (e) {
      if (mounted) {
        setState(() {
          _duplicating = false;
          _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e));
        });
      }
    }
  }

  Future<void> _executeDuplicateDaily(int daysCount) async {
    if (_duplicating || daysCount < 1) return;
    setState(() {
      _duplicating = true;
      _error = null;
    });

    final tp = context.read<TaskProvider>();
    final (startBase, endBase) = _resolveBaseTimes();
    final duration = endBase.difference(startBase);
    int createdCount = 0;

    try {
      for (int i = 1; i <= daysCount; i++) {
        final newStart = startBase.add(Duration(days: i));
        final newEnd = newStart.add(duration);
        if (_isAlreadyScheduled(tp.tasks, newStart)) continue;
        await _taskService.createTask(_buildClonePayload(newStart, newEnd));
        createdCount++;
      }

      await tp.fetchAllData(silent: true);
      if (!mounted) return;
      showValidationSnackBar(
        context,
        createdCount > 0
            ? context.tr(
                'Đã nhân bản "${widget.task.title}" sang $createdCount ngày tiếp theo.',
                'Duplicated "${widget.task.title}" to the next $createdCount ${createdCount == 1 ? 'day' : 'days'}.',
              )
            : context.tr(
                'Công việc "${widget.task.title}" đã có sẵn trong các ngày được chọn.',
                '"${widget.task.title}" already exists in the selected days.',
              ),
        isError: false,
      );
      Navigator.of(context).pop(createdCount);
    } catch (e) {
      if (mounted) {
        setState(() {
          _duplicating = false;
          _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final wsId = widget.task.workspaceId ?? tp.selectedWorkspaceId;
    final categories = tp.categories
        .where(
          (c) => wsId == null || c.workspaceId == null || c.workspaceId == wsId,
        )
        .toList();

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380),
        decoration: BoxDecoration(
          color: palette.glassSurface.withValues(alpha: 0.99),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.glassBorder, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: palette.isDark ? 0.5 : 0.18,
              ),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: palette.primaryBg,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.copy_rounded,
                      size: 14,
                      color: palette.primary,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      context.tr('Nhân bản lịch trình', 'Duplicate schedule'),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _duplicating
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
              Divider(height: 14, color: palette.glassBorder),

              // 3 Tabs: Theo thứ | Theo tuần | Ngày mai
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: palette.bgMid.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.glassBorder),
                ),
                child: Row(
                  children: [
                    _modeTab(
                      _DuplicateMode.days,
                      context.tr('Theo thứ', 'Weekdays'),
                      palette,
                      flex: 11,
                    ),
                    _modeTab(
                      _DuplicateMode.week,
                      context.tr('Theo tuần', 'Weekly'),
                      palette,
                      flex: 10,
                    ),
                    _modeTab(
                      _DuplicateMode.day,
                      context.tr('Ngày mai', 'Daily'),
                      palette,
                      flex: 10,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: palette.danger.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _error!(context),
                    style: TextStyle(color: palette.danger, fontSize: 12),
                  ),
                ),

              if (_mode == _DuplicateMode.days)
                _buildDaysModeBody(categories, palette)
              else if (_mode == _DuplicateMode.week)
                _buildWeeklyModeBody(palette)
              else
                _buildDailyModeBody(palette),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeTab(
    _DuplicateMode mode,
    String label,
    SmartTaskPalette palette, {
    int flex = 10,
  }) {
    final active = _mode == mode;
    return Expanded(
      flex: flex,
      child: GestureDetector(
        onTap: _duplicating
            ? null
            : () {
                setState(() {
                  _mode = mode;
                  _customCountCtrl.text = '1';
                });
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: active
                ? (palette.isDark ? palette.primaryBg : palette.glassSurface)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(7.5),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: active ? palette.textPrimary : palette.textSecondary,
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDaysModeBody(
    List<CategoryModel> categories,
    SmartTaskPalette palette,
  ) {
    final fallbackCats = categories.isNotEmpty
        ? categories
        : [
            CategoryModel(
              id: -1,
              name: context.tr('Học tập', 'Study'),
              colorCode: '#3B82F6',
            ),
            CategoryModel(
              id: -2,
              name: context.tr('Công việc', 'Work'),
              colorCode: '#7C3AED',
            ),
            CategoryModel(
              id: -3,
              name: context.tr('Sức khỏe', 'Health'),
              colorCode: '#EC4899',
            ),
            CategoryModel(
              id: -4,
              name: context.tr('Giải trí', 'Leisure'),
              colorCode: '#10B981',
            ),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.tr('Danh mục', 'Category'),
          style: TextStyle(
            color: palette.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 7),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: fallbackCats.map((cat) {
            final color = AppTheme.parseHexColor(cat.colorCode);
            final catType = normalizeCategoryType(cat.name);
            final isSelected =
                (cat.id != null &&
                    cat.id! > 0 &&
                    _selectedCategoryId == cat.id) ||
                (_selectedCategoryId == null &&
                    normalizeCategoryType(_selectedCategoryType) == catType);
            return GestureDetector(
              onTap: _duplicating
                  ? null
                  : () {
                      setState(() {
                        _selectedCategoryId = (cat.id != null && cat.id! > 0)
                            ? cat.id
                            : null;
                        _selectedCategoryType = catType;
                        _selectedColorCode = cat.colorCode;
                      });
                    },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5.5,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? color.withValues(alpha: 0.16)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isSelected
                        ? color.withValues(alpha: 0.7)
                        : palette.glassBorder,
                    width: 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6.5,
                      height: 6.5,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      AppStrings.of(context).builtInCategoryName(cat.name),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(
                context.tr('Chọn thứ', 'Weekdays'),
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _presetChip(
              context.tr('2-4-6', 'M-W-F'),
              palette,
              isActive:
                  _selectedWeekdays.length == 3 &&
                  _selectedWeekdays.containsAll(const {1, 3, 5}),
              onTap: () => setState(() => _selectedWeekdays = {1, 3, 5}),
            ),
            const SizedBox(width: 4),
            _presetChip(
              context.tr('3-5-7', 'T-T-S'),
              palette,
              isActive:
                  _selectedWeekdays.length == 3 &&
                  _selectedWeekdays.containsAll(const {2, 4, 6}),
              onTap: () => setState(() => _selectedWeekdays = {2, 4, 6}),
            ),
            const SizedBox(width: 4),
            _presetChip(
              context.tr('T2–T6', 'Mon–Fri'),
              palette,
              isActive:
                  _selectedWeekdays.length == 5 &&
                  _selectedWeekdays.containsAll(const {1, 2, 3, 4, 5}),
              onTap: () => setState(() => _selectedWeekdays = {1, 2, 3, 4, 5}),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final item
                in (context.isEn
                    ? const [
                        (1, 'Mo'),
                        (2, 'Tu'),
                        (3, 'We'),
                        (4, 'Th'),
                        (5, 'Fr'),
                        (6, 'Sa'),
                        (7, 'Su'),
                      ]
                    : const [
                        (1, 'T2'),
                        (2, 'T3'),
                        (3, 'T4'),
                        (4, 'T5'),
                        (5, 'T6'),
                        (6, 'T7'),
                        (7, 'CN'),
                      ])) ...[
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: GestureDetector(
                    onTap: _duplicating
                        ? null
                        : () {
                            setState(() {
                              if (_selectedWeekdays.contains(item.$1)) {
                                _selectedWeekdays.remove(item.$1);
                              } else {
                                _selectedWeekdays.add(item.$1);
                              }
                            });
                          },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: _selectedWeekdays.contains(item.$1)
                            ? palette.primary
                            : palette.bgMid.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(8.5),
                        border: Border.all(
                          color: _selectedWeekdays.contains(item.$1)
                              ? palette.primary
                              : palette.glassBorder,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        item.$2,
                        style: TextStyle(
                          color: _selectedWeekdays.contains(item.$1)
                              ? palette.onPrimary
                              : palette.textPrimary,
                          fontSize: 12.5,
                          fontWeight: _selectedWeekdays.contains(item.$1)
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _scopeBtn(
              _DuplicateWeekScope.nextWeek,
              context.tr('Tuần tới', 'Next week'),
              palette,
            ),
            const SizedBox(width: 6),
            _scopeBtn(
              _DuplicateWeekScope.thisWeek,
              context.tr('Tuần này', 'This week'),
              palette,
            ),
            const SizedBox(width: 6),
            _scopeBtn(
              _DuplicateWeekScope.twoWeeks,
              context.tr('2 tuần tới', 'Next 2 weeks'),
              palette,
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _selectedWeekdays.isEmpty
                ? palette.glassBorder
                : palette.primary,
            foregroundColor: palette.onPrimary,
            padding: const EdgeInsets.symmetric(vertical: 11.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: (_duplicating || _selectedWeekdays.isEmpty)
              ? null
              : _executeDuplicateByDays,
          icon: _duplicating
              ? SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: palette.onPrimary,
                  ),
                )
              : const Icon(Icons.copy_rounded, size: 16),
          label: Text(
            _duplicating
                ? context.tr('Đang nhân bản...', 'Duplicating...')
                : _selectedWeekdays.isEmpty
                ? context.tr('Chọn ít nhất 1 thứ', 'Select at least 1 weekday')
                : context.tr(
                    'Nhân bản sang ${_selectedWeekdays.length} thứ đã chọn',
                    'Duplicate to ${_selectedWeekdays.length} selected ${_selectedWeekdays.length == 1 ? 'day' : 'days'}',
                  ),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
      ],
    );
  }

  Widget _presetChip(
    String label,
    SmartTaskPalette palette, {
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: _duplicating ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3),
        decoration: BoxDecoration(
          color: isActive ? palette.primaryBg : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isActive ? palette.primary : palette.glassBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isActive ? palette.textPrimary : palette.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _scopeBtn(
    _DuplicateWeekScope scope,
    String label,
    SmartTaskPalette palette,
  ) {
    final active = _scope == scope;
    return Expanded(
      child: GestureDetector(
        onTap: _duplicating ? null : () => setState(() => _scope = scope),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? palette.primaryBg : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: active ? palette.primary : palette.glassBorder,
              width: 1.0,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: active ? palette.textPrimary : palette.textSecondary,
              fontSize: 12,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWeeklyModeBody(SmartTaskPalette palette) {
    final weeklyOpts = context.isEn
        ? const [
            (1, '+ 1 week', 'Next week (same day)'),
            (2, '+ 2 weeks', 'Next 2 weeks'),
            (4, '+ 4 weeks', 'Whole next month'),
          ]
        : const [
            (1, '+ 1 tuần', 'Tuần sau (cùng thứ)'),
            (2, '+ 2 tuần', '2 tuần tới'),
            (4, '+ 4 tuần', 'Cả tháng tới'),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final opt in weeklyOpts)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: InkWell(
              borderRadius: BorderRadius.circular(11),
              onTap: _duplicating
                  ? null
                  : () => _executeDuplicateWeekly(opt.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: palette.bgMid.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: palette.glassBorder),
                ),
                child: Row(
                  children: [
                    Text(
                      opt.$2,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      opt.$3,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Divider(height: 16, color: palette.glassBorder),
        Row(
          children: [
            SizedBox(
              width: 60,
              child: TextField(
                controller: _customCountCtrl,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.tr('tuần sau (1–12)', 'weeks ahead (1–12)'),
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: palette.onPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              onPressed: _duplicating
                  ? null
                  : () {
                      final n =
                          (int.tryParse(_customCountCtrl.text.trim()) ?? 1)
                              .clamp(1, 12);
                      _executeDuplicateWeekly(n);
                    },
              child: Text(
                _duplicating ? '...' : context.tr('Nhân bản', 'Duplicate'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDailyModeBody(SmartTaskPalette palette) {
    final dailyOpts = context.isEn
        ? const [
            (1, 'Tomorrow', '+1 day'),
            (2, 'Day after tomorrow', '+2 days'),
          ]
        : const [(1, 'Ngày mai', '+1 ngày'), (2, 'Ngày mốt', '+2 ngày')];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final opt in dailyOpts)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: InkWell(
              borderRadius: BorderRadius.circular(11),
              onTap: _duplicating ? null : () => _executeDuplicateDaily(opt.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: palette.bgMid.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: palette.glassBorder),
                ),
                child: Row(
                  children: [
                    Text(
                      opt.$2,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      opt.$3,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Divider(height: 16, color: palette.glassBorder),
        Row(
          children: [
            SizedBox(
              width: 60,
              child: TextField(
                controller: _customCountCtrl,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.tr('ngày liên tiếp (1–14)', 'consecutive days (1–14)'),
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: palette.onPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              onPressed: _duplicating
                  ? null
                  : () {
                      final n =
                          (int.tryParse(_customCountCtrl.text.trim()) ?? 1)
                              .clamp(1, 14);
                      _executeDuplicateDaily(n);
                    },
              child: Text(
                _duplicating ? '...' : context.tr('Nhân bản', 'Duplicate'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

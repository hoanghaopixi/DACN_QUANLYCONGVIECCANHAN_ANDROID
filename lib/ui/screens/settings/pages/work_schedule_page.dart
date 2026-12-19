import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/task_rules.dart';
import '../../../../data/models/preference_models.dart';
import '../../../../providers/task_provider.dart';
import '../../../widgets/ai/khung_gio_modal.dart';
import '../../../widgets/common/app_animations.dart';
import '../../../widgets/common/app_background.dart';

class WorkScheduleSettingsPage extends StatefulWidget {
  const WorkScheduleSettingsPage({super.key});

  @override
  State<WorkScheduleSettingsPage> createState() =>
      _WorkScheduleSettingsPageState();
}

class _WorkScheduleSettingsPageState extends State<WorkScheduleSettingsPage> {
  Future<void> _updateWithFeedback(
      TaskProvider tp, UserPreferenceModel nextPref) async {
    final ok = await tp.updatePreferences(nextPref);
    if (!ok && mounted) {
      showValidationSnackBar(
        context,
        tp.errorMessage == null ? context.tr(
              'Không thể lưu thiết lập lịch làm việc.',
              'Could not save work schedule preferences.',
            ) : context.errorText(tp.errorMessage!),
      );
    }
  }

  Future<void> _pickTime(String current, ValueChanged<String> onPicked) async {
    final parts = current.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts[0]) ?? 8,
        minute: int.tryParse(parts[1]) ?? 0,
      ),
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      onPicked(
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
    }
  }

  Future<void> _openTimezonePicker(
      TaskProvider tp, UserPreferenceModel pref) async {
    final currentIana = normalizeTimezoneIana(pref.timeZone);
    final pickedIana = await showSmoothBottomSheet<String>(
      context: context,
      builder: (sheetCtx) => _TimezonePickerSheet(
        selectedIana: currentIana,
      ),
    );
    if (pickedIana != null && pickedIana != currentIana && mounted) {
      await _updateWithFeedback(tp, pref.copyWith(timeZone: pickedIana));
    }
  }

  Widget _timeTile({
    required SmartTaskPalette palette,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: palette.bgMid.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.glassBorder),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      color: palette.primary,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.schedule_rounded,
                size: 16, color: palette.textSecondary),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final isEn = tp.isEnglish;
    final strings = AppStrings(isEnglish: isEn);
    final pref = tp.preferences;
    final selectedDays = DateTimeUtils.parseWorkDays(pref.workDays);
    final activeTz = findTimezoneOption(pref.timeZone);

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(isEn ? 'Schedule & Work Hours' : 'Lịch trình và giờ làm'),
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
              14, 10, 14, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            // 1. Giờ làm việc, nghỉ trưa & Khung giờ cố định
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => showKhungGioModal(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(Icons.view_timeline_outlined,
                              size: 20, color: palette.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isEn
                                      ? 'Manage Fixed Time Blocks'
                                      : 'Quản lý khung giờ cố định',
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  isEn
                                      ? 'Used for AI Auto-Scheduling'
                                      : 'Dùng cho xếp lịch tự động AI',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              color: palette.textSecondary),
                        ],
                      ),
                    ),
                  ),
                  Divider(
                    height: 16,
                    color: palette.glassBorder.withValues(alpha: 0.6),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _timeTile(
                          palette: palette,
                          label: isEn ? 'Work start' : 'Bắt đầu làm',
                          value: pref.workStartTime,
                          onTap: () => _pickTime(pref.workStartTime, (v) {
                            if (DateTimeUtils.parseTimeToMinutes(
                                    pref.workEndTime) <=
                                DateTimeUtils.parseTimeToMinutes(v)) {
                              showValidationSnackBar(
                                context,
                                isEn
                                    ? 'Start time must be earlier than work end time.'
                                    : 'Giờ bắt đầu phải sớm hơn giờ kết thúc làm việc.',
                              );
                              return;
                            }
                            _updateWithFeedback(
                                tp, pref.copyWith(workStartTime: v));
                          }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _timeTile(
                          palette: palette,
                          label: isEn ? 'Work end' : 'Kết thúc làm',
                          value: pref.workEndTime,
                          onTap: () => _pickTime(pref.workEndTime, (v) {
                            if (DateTimeUtils.parseTimeToMinutes(v) <=
                                DateTimeUtils.parseTimeToMinutes(
                                    pref.workStartTime)) {
                              showValidationSnackBar(
                                context,
                                isEn
                                    ? 'End time must be later than work start time.'
                                    : 'Giờ kết thúc làm việc phải lớn hơn giờ bắt đầu.',
                              );
                              return;
                            }
                            _updateWithFeedback(
                                tp, pref.copyWith(workEndTime: v));
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _timeTile(
                          palette: palette,
                          label: isEn ? 'Lunch start' : 'Nghỉ trưa từ',
                          value: pref.lunchBreakStart,
                          onTap: () => _pickTime(pref.lunchBreakStart, (v) {
                            if (DateTimeUtils.parseTimeToMinutes(
                                    pref.lunchBreakEnd) <=
                                DateTimeUtils.parseTimeToMinutes(v)) {
                              showValidationSnackBar(
                                context,
                                isEn
                                    ? 'Lunch start must be earlier than lunch end.'
                                    : 'Giờ bắt đầu nghỉ trưa phải sớm hơn giờ kết thúc.',
                              );
                              return;
                            }
                            _updateWithFeedback(
                                tp, pref.copyWith(lunchBreakStart: v));
                          }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _timeTile(
                          palette: palette,
                          label: isEn ? 'Lunch end' : 'Nghỉ trưa đến',
                          value: pref.lunchBreakEnd,
                          onTap: () => _pickTime(pref.lunchBreakEnd, (v) {
                            if (DateTimeUtils.parseTimeToMinutes(v) <=
                                DateTimeUtils.parseTimeToMinutes(
                                    pref.lunchBreakStart)) {
                              showValidationSnackBar(
                                context,
                                isEn
                                    ? 'Lunch end must be later than lunch start.'
                                    : 'Giờ kết thúc nghỉ trưa phải lớn hơn giờ bắt đầu.',
                              );
                              return;
                            }
                            _updateWithFeedback(
                                tp, pref.copyWith(lunchBreakEnd: v));
                          }),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // 2. Ngày làm việc, Múi giờ & Nhịp tập trung
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEn ? 'Working days' : 'Ngày làm việc trong tuần',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children:
                        ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'].map((d) {
                      final sel = selectedDays.contains(d);
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              final next = Set<String>.from(selectedDays);
                              if (sel) {
                                if (next.length > 1) next.remove(d);
                              } else {
                                next.add(d);
                              }
                              _updateWithFeedback(
                                tp,
                                pref.copyWith(
                                    workDays:
                                        DateTimeUtils.formatWorkDays(next)),
                              );
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              height: 34,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: sel
                                    ? palette.primary
                                    : palette.bgMid.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: sel
                                      ? palette.primary
                                      : palette.glassBorder,
                                ),
                              ),
                              child: Text(
                                strings.weekdayShortFromCode(d),
                                style: TextStyle(
                                  color: sel
                                      ? palette.onPrimary
                                      : palette.textSecondary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: const [0, 5, 10, 15, 30]
                                  .contains(pref.bufferMinutes)
                              ? pref.bufferMinutes
                              : 15,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: isEn ? 'Buffer time' : 'Thời gian đệm',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 10),
                          ),
                          items: const [0, 5, 10, 15, 30]
                              .map((m) => DropdownMenuItem(
                                    value: m,
                                    child: Text(isEn ? '$m min' : '$m phút'),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              _updateWithFeedback(
                                  tp, pref.copyWith(bufferMinutes: v));
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: const [
                            'MORNING',
                            'AFTERNOON',
                            'EVENING'
                          ].contains(pref.peakProductivityTime)
                              ? pref.peakProductivityTime
                              : 'MORNING',
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: isEn ? 'Peak focus' : 'Giờ tập trung',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 10),
                          ),
                          items: [
                            DropdownMenuItem(
                                value: 'MORNING',
                                child: Text(isEn ? 'Morning' : 'Buổi sáng')),
                            DropdownMenuItem(
                                value: 'AFTERNOON',
                                child: Text(isEn ? 'Afternoon' : 'Buổi chiều')),
                            DropdownMenuItem(
                                value: 'EVENING',
                                child: Text(isEn ? 'Evening' : 'Buổi tối')),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              _updateWithFeedback(
                                  tp, pref.copyWith(peakProductivityTime: v));
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Searchable Global Timezone Selector (56 IANA timezones UTC-12 to UTC+14)
                  InkWell(
                    key: const Key('timezone_selector_tile'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _openTimezonePicker(tp, pref),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: palette.bgMid.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: palette.glassBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.public_rounded,
                              size: 19, color: palette.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isEn ? 'Work timezone' : 'Múi giờ làm việc',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  activeTz.displayLabel(isEn),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.expand_more_rounded,
                              size: 20, color: palette.textSecondary),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // 3. Quy tắc xếp lịch AI
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEn ? 'AI Scheduling Rules' : 'Quy tắc AI xếp lịch',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SmoothSwitchTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isEn
                          ? 'Allow scheduling on weekends'
                          : 'Cho phép xếp việc vào cuối tuần',
                      style: const TextStyle(fontSize: 13),
                    ),
                    value: pref.allowWeekendTasks,
                    onChanged: (v) => _updateWithFeedback(
                        tp, pref.copyWith(allowWeekendTasks: v)),
                  ),
                  SmoothSwitchTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isEn
                          ? 'Auto-reschedule overdue tasks'
                          : 'Tự động dời việc quá hạn',
                      style: const TextStyle(fontSize: 13),
                    ),
                    value: pref.autoReschedule,
                    onChanged: (v) => _updateWithFeedback(
                        tp, pref.copyWith(autoReschedule: v)),
                  ),
                  SmoothSwitchTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isEn
                          ? 'Auto-find open time slots'
                          : 'Tự tìm khung giờ trống',
                      style: const TextStyle(fontSize: 13),
                    ),
                    value: pref.aiAutoFindSlot,
                    onChanged: (v) => _updateWithFeedback(
                        tp, pref.copyWith(aiAutoFindSlot: v)),
                  ),
                  SmoothSwitchTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isEn
                          ? 'Allow splitting long tasks'
                          : 'Cho phép chia nhỏ công việc dài',
                      style: const TextStyle(fontSize: 13),
                    ),
                    value: pref.aiAllowSplitLongTasks,
                    onChanged: (v) => _updateWithFeedback(
                        tp, pref.copyWith(aiAllowSplitLongTasks: v)),
                  ),
                  SmoothSwitchTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isEn
                          ? 'Auto-move fixed schedule items'
                          : 'Tự động dời cả lịch cố định',
                      style: const TextStyle(fontSize: 13),
                    ),
                    value: pref.aiAutoMoveFixedTasks,
                    onChanged: (v) => _updateWithFeedback(
                        tp, pref.copyWith(aiAutoMoveFixedTasks: v)),
                  ),
                  SmoothSwitchTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isEn
                          ? 'Ask confirmation before changing schedule'
                          : 'Hỏi xác nhận trước khi thay đổi lịch',
                      style: const TextStyle(fontSize: 13),
                    ),
                    value: pref.aiAlwaysAskBeforeChange,
                    onChanged: (v) => _updateWithFeedback(
                        tp, pref.copyWith(aiAlwaysAskBeforeChange: v)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimezonePickerSheet extends StatefulWidget {
  final String selectedIana;

  const _TimezonePickerSheet({
    required this.selectedIana,
  });

  @override
  State<_TimezonePickerSheet> createState() => _TimezonePickerSheetState();
}

class _TimezonePickerSheetState extends State<_TimezonePickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final media = MediaQuery.of(context);
    final isEn = context.isEn;
    final query = _searchCtrl.text.trim();
    final filtered = kTimezoneOptions.where((tz) {
      if (query.isEmpty) return true;
      return DateTimeUtils.matchesSearch(
        '${tz.iana} ${tz.label} ${tz.labelEn} ${tz.offset}',
        query,
      );
    }).toList();

    return Container(
      height: media.size.height * 0.78,
      decoration: BoxDecoration(
        color: palette.glassSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: palette.glassBorder),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        14 + media.viewInsets.bottom + media.padding.bottom,
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: palette.glassBorder,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.public_rounded, size: 20, color: palette.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isEn
                      ? 'Select Timezone (${kTimezoneOptions.length})'
                      : 'Chọn múi giờ (${kTimezoneOptions.length})',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  dismissKeyboard(context);
                  Navigator.of(context).pop();
                },
                icon: Icon(Icons.close_rounded, color: palette.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 40,
            padding: const EdgeInsets.only(left: 14, right: 6),
            decoration: BoxDecoration(
              color: palette.bgMid.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: palette.glassBorder),
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded,
                    size: 18, color: palette.textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(color: palette.textPrimary, fontSize: 13.5),
                    decoration: InputDecoration(
                      hintText: isEn
                          ? 'Search city, country, GMT+7, UTC...'
                          : 'Tìm thành phố, quốc gia, GMT+7, UTC...',
                      hintStyle: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 13,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                    ),
                  ),
                ),
                if (_searchCtrl.text.isNotEmpty)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 30, minHeight: 30),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() {});
                    },
                    icon: Icon(Icons.close_rounded,
                        size: 16, color: palette.textSecondary),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      isEn
                          ? 'No matching timezone found.'
                          : 'Không tìm thấy múi giờ phù hợp.',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      color: palette.glassBorder.withValues(alpha: 0.45),
                    ),
                    itemBuilder: (_, idx) {
                      final tz = filtered[idx];
                      final selected = tz.iana == widget.selectedIana;
                      return Material(
                        type: MaterialType.transparency,
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          selected: selected,
                          selectedTileColor:
                              palette.primary.withValues(alpha: 0.12),
                          title: Text(
                            tz.displayLabel(isEn),
                            style: TextStyle(
                              color: selected
                                  ? palette.primary
                                  : palette.textPrimary,
                              fontSize: 13.2,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                          subtitle: Text(
                            tz.iana,
                            style: TextStyle(
                              color: palette.textTertiary,
                              fontSize: 11,
                            ),
                          ),
                          trailing: selected
                              ? Icon(Icons.check_circle_rounded,
                                  size: 20, color: palette.primary)
                              : null,
                          onTap: () {
                            dismissKeyboard(context);
                            Navigator.of(context).pop(tz.iana);
                          },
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

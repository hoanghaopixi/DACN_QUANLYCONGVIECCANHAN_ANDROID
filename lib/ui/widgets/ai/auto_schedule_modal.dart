import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/localization/auto_schedule_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../data/models/ai_models.dart';
import '../../../data/services/ai_service.dart';
import '../../../providers/task_provider.dart';
import '../common/app_animations.dart';

Future<void> showAutoScheduleModal(
  BuildContext context, {
  DateTime? initialDate,
}) {
  return showSmoothBottomSheet(
    context: context,
    builder: (_) => _AutoScheduleSheet(initialDate: initialDate),
  );
}

class _AutoScheduleSheet extends StatefulWidget {
  final DateTime? initialDate;
  const _AutoScheduleSheet({this.initialDate});

  @override
  State<_AutoScheduleSheet> createState() => _AutoScheduleSheetState();
}

class _AutoScheduleSheetState extends State<_AutoScheduleSheet> {
  final AiService _aiService = AiService();
  late DateTime _targetDate;
  String? _breakStart;
  String? _breakEnd;
  bool _loading = false;
  bool _applying = false;
  ({String vi, String? en})? _error;
  AutoScheduleResponse? _preview;

  @override
  void initState() {
    super.initState();
    _targetDate = widget.initialDate ?? DateTime.now();
  }

  Future<void> _generatePreview() async {
    final tp = context.read<TaskProvider>();
    if (!tp.isCurrentWorkspaceAiAllowed) {
      final msg = (
        vi: 'Không gian hiện tại đang khóa quyền AI. Vui lòng mở quyền AI trong Cài đặt.',
        en: 'AI access is locked for the current workspace. Please enable it in Settings.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }
    if ((_breakStart != null) != (_breakEnd != null)) {
      final msg = (
        vi: 'Vui lòng chọn đủ cả giờ bắt đầu và kết thúc nghỉ (hoặc xóa cả hai).',
        en: 'Please select both break start and end times (or clear both).',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }
    if (_breakStart != null &&
        _breakEnd != null &&
        DateTimeUtils.parseTimeToMinutes(_breakEnd!) <=
            DateTimeUtils.parseTimeToMinutes(_breakStart!)) {
      final msg = (
        vi: 'Giờ kết thúc nghỉ phải lớn hơn giờ bắt đầu nghỉ.',
        en: 'Break end time must be after break start time.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _aiService.autoSchedule(
        targetDate: DateTimeUtils.formatDateYYYYMMDD(_targetDate),
        workspaceId: tp.selectedWorkspaceId,
        applyImmediately: false,
        breakStartTime: _breakStart,
        breakEndTime: _breakEnd,
      );
      if (mounted) {
        setState(() {
          _preview = res;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = (vi: ApiErrorParser.parse(e), en: null);
          _loading = false;
        });
      }
    }
  }

  Future<void> _applySchedule() async {
    if (_preview == null || _preview!.scheduledCount == 0) {
      final msg = (
        vi: 'Chưa có công việc nào được AI xếp lịch để áp dụng.',
        en: 'No AI-scheduled tasks to apply yet.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }
    final tp = context.read<TaskProvider>();
    setState(() {
      _applying = true;
      _error = null;
    });
    try {
      final res = await _aiService.autoSchedule(
        targetDate: DateTimeUtils.formatDateYYYYMMDD(_targetDate),
        workspaceId: tp.selectedWorkspaceId,
        taskIds: _preview!.proposals.map((p) => p.taskId).toList(),
        plannedSlots: _preview!.proposals
            .map(
              (p) => {
                'taskId': p.taskId,
                'startTime': p.startTime,
                'endTime': p.endTime,
                'slotRationale': p.slotRationale,
              },
            )
            .toList(),
        applyImmediately: true,
        breakStartTime: _breakStart,
        breakEndTime: _breakEnd,
      );
      await tp.fetchAllData(silent: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'Đã tự động xếp ${res.scheduledCount} công việc vào lịch thành công!',
                'Auto-scheduled ${res.scheduledCount} tasks successfully!',
              ),
            ),
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = (vi: ApiErrorParser.parse(e), en: null);
          _applying = false;
        });
      }
    }
  }

  Future<void> _pickBreakTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: isStart ? 12 : 13, minute: 0),
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      final formatted =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        if (isStart) {
          _breakStart = formatted;
        } else {
          _breakEnd = formatted;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final today = DateTime.now();
    final tomorrow = today.add(const Duration(days: 1));
    final isToday =
        DateTimeUtils.formatDateYYYYMMDD(_targetDate) ==
        DateTimeUtils.formatDateYYYYMMDD(today);
    final isTomorrow =
        DateTimeUtils.formatDateYYYYMMDD(_targetDate) ==
        DateTimeUtils.formatDateYYYYMMDD(tomorrow);

    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom + media.padding.bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.86),
      decoration: BoxDecoration(
        color: palette.glassSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: palette.glassBorder),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: palette.glassBorder,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(
                        'Xếp lịch hoạt động thường ngày',
                        'Auto-schedule daily routines',
                      ),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.tr(
                        'AI phân tích lịch sử 30 ngày gần nhất để xếp hoạt động thường ngày cân bằng tải',
                        'AI analyzes your past 30 days to schedule balanced daily routines',
                      ),
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 36,
                height: 36,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: palette.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text(context.tr('Hôm nay', 'Today')),
                selected: isToday,
                onSelected: (_) => setState(() {
                  _targetDate = today;
                  _preview = null;
                }),
              ),
              ChoiceChip(
                label: Text(context.tr('Ngày mai', 'Tomorrow')),
                selected: isTomorrow,
                onSelected: (_) => setState(() {
                  _targetDate = tomorrow;
                  _preview = null;
                }),
              ),
              ActionChip(
                avatar: const Icon(Icons.calendar_today_rounded, size: 15),
                label: Text(
                  (context.isEn
                      ? MaterialLocalizations.of(context)
                            .formatShortDate(_targetDate)
                      : DateTimeUtils.formatDateDDMMYYYY(_targetDate)),
                ),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _targetDate,
                    firstDate: today.subtract(const Duration(days: 7)),
                    lastDate: today.add(const Duration(days: 365)),
                  );
                  if (picked != null) {
                    setState(() {
                      _targetDate = picked;
                      _preview = null;
                    });
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () => _pickBreakTime(true),
                    icon: const Icon(Icons.free_breakfast_outlined, size: 15),
                    label: Text(
                      _breakStart != null
                          ? context.tr(
                              'Nghỉ từ $_breakStart',
                              'Break from $_breakStart',
                            )
                          : context.tr('Nghỉ từ', 'Break from'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () => _pickBreakTime(false),
                    icon: const Icon(Icons.free_breakfast_outlined, size: 15),
                    label: Text(
                      _breakEnd != null
                          ? context.tr('Đến $_breakEnd', 'To $_breakEnd')
                          : context.tr('Nghỉ đến', 'Break to'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
              ),
              SmoothExpandable(
                expanded: _breakStart != null || _breakEnd != null,
                axis: Axis.horizontal,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: context.tr('Xóa giờ nghỉ', 'Clear break time'),
                      onPressed: () => setState(() {
                        _breakStart = null;
                        _breakEnd = null;
                      }),
                      icon: const Icon(Icons.clear, size: 18),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: _loading ? null : _generatePreview,
              icon: _loading
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: palette.onPrimary,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_rounded),
              label: Text(
                _loading
                    ? context.tr(
                        'AI đang phân tích lịch sử 30 ngày...',
                        'AI is analyzing 30-day history...',
                      )
                    : context.tr(
                        'Phân tích lịch sử 30 ngày & Xếp lịch',
                        'Analyze 30-day history & Schedule',
                      ),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          SmoothExpandable(
            expanded: _error != null,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  (_error == null
                      ? ''
                      : context.tr(
                          _error!.vi,
                          _error!.en ?? context.errorText(_error!.vi),
                        )),
                  style: TextStyle(color: palette.danger, fontSize: 12.5),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: SmoothAnimatedSwitcher(
              child: _preview == null
                  ? Center(
                      key: const ValueKey('auto_sched_empty'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          context.tr(
                            'Chọn ngày mục tiêu và khoảng nghỉ (nếu có), rồi nhấn "Phân tích lịch sử 30 ngày & Xếp lịch". AI sẽ xem lại lịch sử 1 tháng gần nhất để xếp hoạt động thường ngày đúng khung giờ thói quen và giới hạn tải chống đuối việc.',
                            'Choose a target date and optional break window, then tap "Analyze 30-day history & Schedule". AI reviews your past 30 days to schedule daily routines at your usual hours with anti-burnout workload caps.',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 13,
                            height: 1.45,
                          ),
                        ),
                      ),
                    )
                  : ListView(
                      key: ValueKey(
                        'auto_sched_preview_${_preview!.proposals.length}',
                      ),
                      children: [
                        if (_preview!.aiStrategySummary.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: palette.primaryBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: palette.primary.withValues(alpha: 0.32),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.tips_and_updates_rounded,
                                  color: palette.primary,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    localizeAutoScheduleSummary(
                                      _preview!.aiStrategySummary,
                                      DateTimeUtils.formatDisplayDate(
                                        _targetDate,
                                        isEnglish: true,
                                      ),
                                      isEnglish: context.isEn,
                                    ),
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 12.5,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (_preview!.proposals.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 24,
                              horizontal: 12,
                            ),
                            child: Center(
                              child: Text(
                                context.tr(
                                  'Chưa có hoạt động thường ngày nào cần xếp thêm cho ngày này (đã có lịch, ngày đã đủ tải hoặc chưa có thói quen lặp lại).',
                                  'No daily routines to add for this day (already scheduled, daily load is full, or no recurring routines yet).',
                                ),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 13,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          )
                        else
                          ..._preview!.proposals.map((p) {
                            final startHm = DateTimeUtils.extractHHmm(
                              p.startTime,
                            );
                            final endHm = DateTimeUtils.extractHHmm(p.endTime);
                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: palette.bgMid.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: palette.glassBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: palette.primaryBg,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          '$startHm - $endHm',
                                          style: TextStyle(
                                            color: palette.primary,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          p.title,
                                          style: TextStyle(
                                            color: palette.textPrimary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (p.slotRationale.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      localizeAutoScheduleRationale(
                                        p.slotRationale,
                                        isEnglish: context.isEn,
                                      ),
                                      style: TextStyle(
                                        color: palette.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
            ),
          ),
          SmoothExpandable(
            expanded: _preview != null && _preview!.proposals.isNotEmpty,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SizedBox(
                width: double.infinity,
                height: 44,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _applying ? null : _applySchedule,
                  icon: _applying
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: palette.onPrimary,
                          ),
                        )
                      : const Icon(Icons.check_circle_rounded),
                  label: Text(
                    context.tr(
                      'Áp dụng ${_preview?.proposals.length ?? 0} đề xuất vào lịch',
                      'Apply ${_preview?.proposals.length ?? 0} proposals to calendar',
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../data/models/ai_models.dart';
import '../../../providers/task_provider.dart';
import '../common/app_animations.dart';

Future<void> showKhungGioModal(BuildContext context) {
  return showSmoothBottomSheet(
    context: context,
    builder: (_) => const _KhungGioSheet(),
  );
}

class _KhungGioSheet extends StatefulWidget {
  const _KhungGioSheet();

  @override
  State<_KhungGioSheet> createState() => _KhungGioSheetState();
}

class _KhungGioSheetState extends State<_KhungGioSheet> {
  List<KhungGioItem> _slots = [];
  bool _loading = true;
  bool _saving = false;
  ({String vi, String? en})? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tp = context.read<TaskProvider>();
      await tp.loadTimeSlots();
      if (mounted) {
        setState(() {
          _slots = List<KhungGioItem>.from(tp.timeSlots);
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

  Future<void> _save() async {
    if (_saving) return;
    if (_slots.isEmpty) {
      final msg = (
        vi: 'Cần có ít nhất 1 khung giờ trước khi lưu cấu hình.',
        en: 'At least 1 time slot is required before saving.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }
    if (_slots.length > 30) {
      final msg = (
        vi: 'Số lượng khung giờ cố định không được vượt quá 30.',
        en: 'Maximum 30 fixed time slots allowed.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }
    for (final s in _slots) {
      if (s.slotName.trim().isEmpty || s.slotName.trim().length > 100) {
        final msg = (
          vi: 'Tên khung giờ phải từ 1 đến 100 ký tự.',
          en: 'Time slot name must be 1 to 100 characters.',
        );
        setState(() => _error = msg);
        showValidationSnackBar(context, context.tr(msg.vi, msg.en));
        return;
      }
      if (s.note.trim().length > 500) {
        final msg = (
          vi: 'Ghi chú khung giờ không được vượt quá 500 ký tự.',
          en: 'Time slot note cannot exceed 500 characters.',
        );
        setState(() => _error = msg);
        showValidationSnackBar(context, context.tr(msg.vi, msg.en));
        return;
      }
      if (DateTimeUtils.parseTimeToMinutes(s.endTime) <=
          DateTimeUtils.parseTimeToMinutes(s.startTime)) {
        final msg = (
          vi: 'Khung giờ "${s.slotName}" có giờ kết thúc phải lớn hơn giờ bắt đầu.',
          en: 'Time slot "${s.slotName}" end time must be after start time.',
        );
        setState(() => _error = msg);
        showValidationSnackBar(context, context.tr(msg.vi, msg.en));
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final indexed = <KhungGioItem>[];
      for (var i = 0; i < _slots.length; i++) {
        indexed.add(_slots[i].copyWith(orderIndex: i + 1));
      }
      await context.read<TaskProvider>().saveTimeSlots(indexed);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'Đã lưu khung giờ cá nhân thành công!',
                'Personal time slots saved!',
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
          _saving = false;
        });
      }
    }
  }

  Future<void> _resetDefault() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final tp = context.read<TaskProvider>();
      await tp.resetDefaultTimeSlots();
      if (mounted) {
        setState(() {
          _slots = List<KhungGioItem>.from(tp.timeSlots);
          _saving = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = (vi: ApiErrorParser.parse(e), en: null);
          _saving = false;
        });
      }
    }
  }

  Future<void> _addOrEditSlot([int? index]) async {
    if (index == null && _slots.length >= 30) {
      final msg = (
        vi: 'Tối đa 30 khung giờ cố định.',
        en: 'Maximum 30 fixed time slots.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }
    final tp = context.read<TaskProvider>();
    final existing = index != null ? _slots[index] : null;
    final nameCtrl = TextEditingController(
      text:
          existing?.slotName ??
          context.tr('Tiết ${_slots.length + 1}', 'Slot ${_slots.length + 1}'),
    );
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    var start = existing?.startTime ?? '07:30';
    var end = existing?.endTime ?? '08:20';
    final customCategoryNames = tp.filteredCategories
        .where((category) => !category.isDefault)
        .map((category) => category.name)
        .toSet();
    final categoryOptions = <String>{
      ...tp.filteredCategories.map((c) => c.name),
      'Học tập',
      'Công việc',
      'Sức khỏe',
      'Giải trí',
      'Làm việc',
      'Nghỉ ngơi',
      'Cá nhân',
      'Khác',
    }.toList();
    var slotType =
        existing?.slotType ??
        (categoryOptions.isNotEmpty ? categoryOptions.first : 'Học tập');
    if (!categoryOptions.contains(slotType)) {
      categoryOptions.insert(0, slotType);
    }
    ({String vi, String en})? dialogError;

    final result = await showSmoothDialog<KhungGioItem>(
      context: context,
      builder: (ctx) {
        final palette = ctx.palette;
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            Future<void> pickTime(bool isStart) async {
              final parts = (isStart ? start : end).split(':');
              final initial = TimeOfDay(
                hour: int.tryParse(parts.first) ?? 8,
                minute: int.tryParse(parts.last) ?? 0,
              );
              final picked = await showTimePicker(
                context: ctx,
                initialTime: initial,
                builder: (c, child) => MediaQuery(
                  data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
                  child: child!,
                ),
              );
              if (picked != null && ctx.mounted) {
                final str =
                    '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                setDlgState(() {
                  dialogError = null;
                  if (isStart) {
                    start = str;
                  } else {
                    end = str;
                  }
                });
              }
            }

            return AlertDialog(
              backgroundColor: palette.glassSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Text(
                existing == null
                    ? ctx.tr('Thêm khung giờ', 'Add time slot')
                    : ctx.tr('Sửa khung giờ', 'Edit time slot'),
              ),
              content: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: ctx.tr(
                          'Tên khung giờ / Tiết',
                          'Slot name / Period',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => pickTime(true),
                            icon: const Icon(Icons.schedule, size: 16),
                            label: Text(ctx.tr('Từ: $start', 'From: $start')),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => pickTime(false),
                            icon: const Icon(Icons.schedule, size: 16),
                            label: Text(ctx.tr('Đến: $end', 'To: $end')),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: slotType,
                      decoration: InputDecoration(
                        labelText: ctx.tr('Loại khung giờ', 'Slot type'),
                      ),
                      items: categoryOptions
                          .map(
                            (e) => DropdownMenuItem(
                              value: e,
                              child: Text(
                                ctx.isEn && !customCategoryNames.contains(e)
                                    ? _builtInTimeSlotTypes[e] ?? e
                                    : e,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDlgState(() => slotType = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteCtrl,
                      decoration: InputDecoration(
                        labelText: ctx.tr(
                          'Ghi chú (tùy chọn)',
                          'Note (optional)',
                        ),
                      ),
                    ),
                    if (dialogError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        ctx.tr(dialogError!.vi, dialogError!.en),
                        style: TextStyle(
                          color: ctx.palette.danger,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(ctx.tr('Hủy', 'Cancel')),
                ),
                FilledButton(
                  onPressed: () {
                    final trimmedName = nameCtrl.text.trim();
                    if (trimmedName.isEmpty || trimmedName.length > 100) {
                      setDlgState(
                        () => dialogError = (
                          vi: 'Tên khung giờ phải từ 1 đến 100 ký tự.',
                          en: 'Time slot name must be 1 to 100 characters.',
                        ),
                      );
                      return;
                    }
                    if (noteCtrl.text.trim().length > 500) {
                      setDlgState(
                        () => dialogError = (
                          vi: 'Ghi chú khung giờ không được vượt quá 500 ký tự.',
                          en: 'Time slot note cannot exceed 500 characters.',
                        ),
                      );
                      return;
                    }
                    if (DateTimeUtils.parseTimeToMinutes(end) <=
                        DateTimeUtils.parseTimeToMinutes(start)) {
                      setDlgState(
                        () => dialogError = (
                          vi: 'Giờ kết thúc phải lớn hơn giờ bắt đầu.',
                          en: 'End time must be after start time.',
                        ),
                      );
                      return;
                    }
                    Navigator.pop(
                      ctx,
                      KhungGioItem(
                        id: existing?.id,
                        slotName: trimmedName,
                        orderIndex: existing?.orderIndex ?? (_slots.length + 1),
                        startTime: start,
                        endTime: end,
                        note: noteCtrl.text.trim(),
                        slotType: slotType,
                        isActive: existing?.isActive ?? true,
                      ),
                    );
                  },
                  child: Text(ctx.tr('Lưu', 'Save')),
                ),
              ],
            );
          },
        );
      },
    );

    disposeAfterDialogTransition([nameCtrl, noteCtrl]);

    if (result != null && mounted) {
      setState(() {
        if (index != null) {
          _slots[index] = result;
        } else {
          _slots.add(result);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final customCategoryNames = context
        .watch<TaskProvider>()
        .filteredCategories
        .where((category) => !category.isDefault)
        .map((category) => category.name)
        .toSet();

    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom + media.padding.bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.84),
      decoration: BoxDecoration(
        color: palette.glassSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: palette.glassBorder),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: palette.glassBorder,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('Quản lý khung giờ', 'Manage time slots'),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              SizedBox(
                width: 38,
                height: 38,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: context.tr('Khôi phục mặc định', 'Reset to default'),
                  onPressed: _saving ? null : _resetDefault,
                  icon: const Icon(Icons.restart_alt_rounded, size: 20),
                ),
              ),
              SizedBox(
                width: 38,
                height: 38,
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
          SmoothExpandable(
            expanded: _error != null,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                (_error == null
                    ? ''
                    : context.tr(
                        _error!.vi,
                        _error!.en ?? context.errorText(_error!.vi),
                      )),
                style: TextStyle(color: palette.danger, fontSize: 12),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _slots.isEmpty
                ? Center(
                    child: Text(
                      context.tr(
                        'Chưa có khung giờ nào. Bấm "Thêm khung giờ" để tạo mới.',
                        'No time slots yet. Tap "Add time slot" to create one.',
                      ),
                      style: TextStyle(color: palette.textSecondary),
                    ),
                  )
                : ListView.separated(
                    itemCount: _slots.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final slot = _slots[i];
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: palette.bgMid.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: palette.glassBorder),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: slot.isActive,
                              activeColor: palette.primary,
                              checkColor: palette.onPrimary,
                              onChanged: (v) {
                                setState(() {
                                  _slots[i] = slot.copyWith(
                                    isActive: v ?? true,
                                  );
                                });
                              },
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => _addOrEditSlot(i),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${slot.slotName} • ${slot.startTime} - ${slot.endTime}',
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    Builder(
                                      builder: (itemCtx) {
                                        final slotTypeLabel =
                                            itemCtx.isEn &&
                                                !customCategoryNames.contains(
                                                  slot.slotType,
                                                )
                                            ? (_builtInTimeSlotTypes[slot
                                                      .slotType] ??
                                                  slot.slotType)
                                            : slot.slotType;
                                        return Text(
                                          slot.note.isNotEmpty
                                              ? '$slotTypeLabel • ${slot.note}'
                                              : slotTypeLabel,
                                          style: TextStyle(
                                            color: palette.textSecondary,
                                            fontSize: 11.5,
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  setState(() => _slots.removeAt(i)),
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: palette.danger,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : () => _addOrEditSlot(),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(context.tr('Thêm khung giờ', 'Add time slot')),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: palette.onPrimary,
                            ),
                          )
                        : Text(context.tr('Lưu khung giờ', 'Save time slots')),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

const _builtInTimeSlotTypes = <String, String>{
  'Học tập': 'Study',
  'Công việc': 'Work',
  'Sức khỏe': 'Health',
  'Giải trí': 'Entertainment',
  'Làm việc': 'Work time',
  'Nghỉ ngơi': 'Rest',
  'Cá nhân': 'Personal',
  'Khác': 'Other',
};

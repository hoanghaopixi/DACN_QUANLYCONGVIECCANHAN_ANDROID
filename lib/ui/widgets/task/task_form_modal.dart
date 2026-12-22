import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/security/input_security_guard.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../core/utils/task_rules.dart';
import '../../../data/models/task_models.dart';
import '../../../data/services/ai_service.dart';
import '../../../data/services/task_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/task_provider.dart';
import '../common/app_animations.dart';
import '../common/eye_lock_icon.dart';
import '../common/google_account_link_dialog.dart';
import '../common/workspace_category_dialogs.dart';
import 'duplicate_schedule_modal.dart';
import 'nearby_places_popover.dart';
import 'schedule_share_modal.dart';

Future<TaskModel?> showTaskFormModal(
  BuildContext context, {
  TaskModel? task,
  DateTime? initialDate,
  String? initialStartHHmm,
  String? initialEndHHmm,
  String? initialQuadrant,
  String? initialTitle,
  String? initialNote,
  String? initialPriority,
  String? initialCategoryType,
}) {
  return showSmoothBottomSheet<TaskModel?>(
    context: context,
    builder: (_) => _TaskFormSheet(
      task: task,
      initialDate: initialDate,
      initialStartHHmm: initialStartHHmm,
      initialEndHHmm: initialEndHHmm,
      initialQuadrant: initialQuadrant,
      initialTitle: initialTitle,
      initialNote: initialNote,
      initialPriority: initialPriority,
      initialCategoryType: initialCategoryType,
    ),
  );
}

class _TaskFormSheet extends StatefulWidget {
  final TaskModel? task;
  final DateTime? initialDate;
  final String? initialStartHHmm;
  final String? initialEndHHmm;
  final String? initialQuadrant;
  final String? initialTitle;
  final String? initialNote;
  final String? initialPriority;
  final String? initialCategoryType;

  const _TaskFormSheet({
    this.task,
    this.initialDate,
    this.initialStartHHmm,
    this.initialEndHHmm,
    this.initialQuadrant,
    this.initialTitle,
    this.initialNote,
    this.initialPriority,
    this.initialCategoryType,
  });

  @override
  State<_TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends State<_TaskFormSheet> {
  final TaskService _taskService = TaskService();
  final AiService _aiService = AiService();

  late final TextEditingController _titleCtrl;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _locationCtrl;
  final TextEditingController _newSubtaskCtrl = TextEditingController();

  late String _priority;
  late String _status;
  late String _quadrant;
  bool _isQuadrantManual = false;
  late bool _isRecurring;
  late String _recurrenceRule;
  bool _isRecurringManual = false;
  late bool _isLocked;
  late bool _enableNearby;
  int? _workspaceId;
  int? _categoryId;
  String? _categoryType;
  String? _colorCode;
  double? _lat;
  double? _lng;
  String? _mapUrl;

  late DateTime _selectedDate;
  late String _startTime;
  late String _endTime;

  List<SubtaskModel> _subtasks = [];
  bool _loadingSubtasks = false;
  bool _addingSubtask = false;
  bool _breakingDown = false;
  bool _saving = false;
  bool _showLocationField = false;
  String Function(BuildContext)? _error;
  String Function(BuildContext)? _subtaskError;

  bool get _isEditing => widget.task?.id != null;
  bool get _isReadOnlyShared =>
      widget.task?.isShared == true && widget.task?.sharePermission == 'VIEWER';

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    final tp = context.read<TaskProvider>();

    _titleCtrl = TextEditingController(
      text: t?.title ?? widget.initialTitle ?? '',
    );
    _noteCtrl = TextEditingController(
      text: t?.description ?? t?.note ?? widget.initialNote ?? '',
    );
    _locationCtrl = TextEditingController(text: t?.locationName ?? '');

    final rawPriority = (t?.priority ?? widget.initialPriority ?? 'MEDIUM')
        .toUpperCase();
    _priority = const ['LOW', 'MEDIUM', 'HIGH', 'URGENT'].contains(rawPriority)
        ? rawPriority
        : 'MEDIUM';
    _status = t?.status ?? 'TODO';
    final rawQuadrant = t?.eisenhowerQuadrant ?? widget.initialQuadrant;
    const validQuadrants = ['DO_FIRST', 'SCHEDULE', 'DELEGATE', 'DONT_DO'];
    final hasValidQuadrant =
        rawQuadrant != null && validQuadrants.contains(rawQuadrant);
    _isQuadrantManual = hasValidQuadrant;
    _quadrant = hasValidQuadrant ? rawQuadrant : 'SCHEDULE';
    _isRecurring = t?.isRecurring ?? false;
    _recurrenceRule = t?.recurrenceRule ?? 'DAILY';
    _isRecurringManual = t?.id != null || t?.isRecurring != null;
    if (!_isRecurringManual) {
      final detected = detectHabitRecurrence(_titleCtrl.text, _noteCtrl.text);
      if (detected != null) {
        _isRecurring = true;
        _recurrenceRule = detected;
      }
    }
    _isLocked = t?.isLocked ?? false;
    _enableNearby = t?.enableNearbySuggestion ?? false;
    _workspaceId =
        t?.workspaceId ??
        tp.selectedWorkspaceId ??
        tp.resolveTargetWorkspaceId();
    _categoryId = t?.categoryId;
    _categoryType = t?.categoryType ?? widget.initialCategoryType ?? 'WORK';
    _colorCode = t?.colorCode;
    _lat = t?.latitude;
    _lng = t?.longitude;
    _mapUrl = t?.mapUrl;

    _selectedDate =
        DateTimeUtils.parseIsoToLocal(t?.startTime) ??
        widget.initialDate ??
        DateTime.now();
    _startTime = t?.startTime != null
        ? DateTimeUtils.extractHHmm(t!.startTime)
        : (widget.initialStartHHmm ?? '08:00');
    _endTime = t?.endTime != null
        ? DateTimeUtils.extractHHmm(t!.endTime)
        : (widget.initialEndHHmm ?? _addHour(_startTime));

    _showLocationField = shouldShowTaskLocationField(
      _titleCtrl.text,
      note: _noteCtrl.text,
      existingLocation: _locationCtrl.text,
    );

    if (!_isQuadrantManual) {
      _recomputeAutoQuadrant(notify: false);
    }

    _titleCtrl.addListener(_onTextInputsChanged);
    _noteCtrl.addListener(_onTextInputsChanged);

    if (_isEditing) {
      _loadSubtasks();
    }
  }

  void _onTextInputsChanged() {
    if (!mounted) return;
    final nextShowLoc = shouldShowTaskLocationField(
      _titleCtrl.text,
      note: _noteCtrl.text,
      existingLocation: _locationCtrl.text.isNotEmpty
          ? _locationCtrl.text
          : widget.task?.locationName,
    );
    var needsRebuild = false;
    if (_showLocationField != nextShowLoc) {
      _showLocationField = nextShowLoc;
      needsRebuild = true;
    }
    if (!_isRecurringManual) {
      final detected = detectHabitRecurrence(_titleCtrl.text, _noteCtrl.text);
      final nextRec = detected != null;
      final nextRule = detected ?? 'DAILY';
      if (_isRecurring != nextRec || (nextRec && _recurrenceRule != nextRule)) {
        _isRecurring = nextRec;
        if (nextRec) _recurrenceRule = nextRule;
        needsRebuild = true;
      }
    }
    if (!_isQuadrantManual) {
      final res = _computeAutoResult();
      if (_quadrant != res.quadrant) {
        _quadrant = res.quadrant;
        needsRebuild = true;
      }
    }
    if (needsRebuild) {
      setState(() {});
    }
  }

  EisenhowerResult _computeAutoResult() {
    return classifyEisenhower(
      title: _titleCtrl.text,
      note: _noteCtrl.text,
      categoryType: _categoryType,
      priority: _priority,
      date: _selectedDate,
      startHHmm: _startTime,
      isRecurring: _isRecurring,
    );
  }

  void _recomputeAutoQuadrant({bool notify = true}) {
    final res = _computeAutoResult();
    if (_quadrant != res.quadrant) {
      if (notify) {
        setState(() => _quadrant = res.quadrant);
      } else {
        _quadrant = res.quadrant;
      }
    }
  }

  String _addHour(String hhmm) {
    final parts = hhmm.split(':');
    final h = ((int.tryParse(parts[0]) ?? 8) + 1).clamp(0, 23);
    final m = int.tryParse(parts[1]) ?? 0;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _titleCtrl.removeListener(_onTextInputsChanged);
    _noteCtrl.removeListener(_onTextInputsChanged);
    _titleCtrl.dispose();
    _noteCtrl.dispose();
    _locationCtrl.dispose();
    _newSubtaskCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSubtasks() async {
    if (widget.task?.id == null) return;
    setState(() {
      _loadingSubtasks = true;
      _subtaskError = null;
    });
    try {
      final list = await _taskService.getSubtasks(widget.task!.id!);
      if (mounted) setState(() => _subtasks = list);
    } catch (e) {
      if (mounted) {
        setState(
          () => _subtaskError = (ctx) => ctx.errorText(ApiErrorParser.parse(e)),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingSubtasks = false);
    }
  }

  Future<void> _addSubtask() async {
    if (_addingSubtask) return;
    final title = _newSubtaskCtrl.text.trim();
    if (title.isEmpty) {
      setState(
        () => _subtaskError = (ctx) => ctx.tr(
          'Vui lòng nhập tên việc nhỏ trước khi nhấn thêm.',
          'Please enter a subtask title first.',
        ),
      );
      return;
    }
    if (title.length > 255) {
      setState(
        () => _subtaskError = (ctx) => ctx.tr(
          'Tên việc nhỏ không được vượt quá 255 ký tự.',
          'Subtask title cannot exceed 255 characters.',
        ),
      );
      return;
    }

    setState(() {
      _subtaskError = null;
      _addingSubtask = _isEditing;
    });
    _newSubtaskCtrl.clear();

    if (_isEditing) {
      try {
        final created = await _taskService.createSubtask(
          widget.task!.id!,
          SubtaskModel(
            title: title,
            orderIndex: _subtasks.length,
            durationMinutes: 15,
          ),
        );
        if (mounted) {
          setState(() => _subtasks.add(created));
          context.read<TaskProvider>().fetchAllData(silent: true);
        }
      } catch (e) {
        if (mounted) {
          _newSubtaskCtrl.text = title;
          setState(
            () =>
                _subtaskError = (ctx) => ctx.errorText(ApiErrorParser.parse(e)),
          );
        }
      } finally {
        if (mounted) setState(() => _addingSubtask = false);
      }
    } else {
      setState(() {
        _subtasks.add(
          SubtaskModel(
            title: title,
            orderIndex: _subtasks.length,
            durationMinutes: 15,
          ),
        );
      });
    }
  }

  Future<void> _toggleSubtask(int idx) async {
    if (idx < 0 || idx >= _subtasks.length) return;
    final sub = _subtasks[idx];
    setState(() => _subtaskError = null);

    if (sub.isPersisted) {
      final optimistic = sub.copyWith(isCompleted: !sub.isCompleted);
      setState(() => _subtasks[idx] = optimistic);
      try {
        final updated = await _taskService.toggleSubtask(sub.id!);
        if (mounted) {
          setState(() {
            if (idx < _subtasks.length && _subtasks[idx].id == sub.id) {
              _subtasks[idx] = updated;
            }
          });
          context.read<TaskProvider>().fetchAllData(silent: true);
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            if (idx < _subtasks.length && _subtasks[idx].id == sub.id) {
              _subtasks[idx] = sub;
            }
            _subtaskError = (ctx) => ctx.errorText(ApiErrorParser.parse(e));
          });
        }
      }
    } else {
      setState(() {
        _subtasks[idx] = sub.copyWith(isCompleted: !sub.isCompleted);
      });
    }
  }

  Future<void> _deleteSubtask(int idx) async {
    if (idx < 0 || idx >= _subtasks.length) return;
    final sub = _subtasks[idx];
    setState(() => _subtaskError = null);

    if (sub.isPersisted) {
      try {
        await _taskService.deleteSubtask(sub.id!);
        if (mounted) {
          setState(() {
            _subtasks.removeWhere((item) => item.id == sub.id);
          });
          context.read<TaskProvider>().fetchAllData(silent: true);
        }
      } catch (e) {
        if (mounted) {
          setState(
            () =>
                _subtaskError = (ctx) => ctx.errorText(ApiErrorParser.parse(e)),
          );
        }
      }
    } else {
      setState(() => _subtasks.removeAt(idx));
    }
  }

  Future<void> _aiBreakdown() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(
        () => _subtaskError = (ctx) => ctx.tr(
          'Hãy nhập tên công việc trước khi nhờ AI chia nhỏ.',
          'Enter a task title before running AI breakdown.',
        ),
      );
      return;
    }
    setState(() {
      _breakingDown = true;
      _subtaskError = null;
    });
    try {
      if (_isEditing) {
        final created = await _aiService.breakdownTask(widget.task!.id!);
        final refreshed = await _taskService.getSubtasks(widget.task!.id!);
        if (mounted) {
          setState(() {
            _subtasks = refreshed.isNotEmpty ? refreshed : created;
            if (_subtasks.isEmpty) {
              _subtaskError = (ctx) => ctx.tr(
                'AI chưa tạo được bước thực hiện nào cho công việc này.',
                'AI could not generate any steps for this task.',
              );
            }
          });
          context.read<TaskProvider>().fetchAllData(silent: true);
        }
      } else {
        final results = await _aiService.breakdownByPrompt(
          title: title,
          description: _noteCtrl.text.trim(),
        );
        if (mounted) {
          final startIdx = _subtasks.length;
          // Strip synthetic negative IDs returned by /api/ai/breakdown preview endpoint
          final cleanDrafts = results
              .asMap()
              .entries
              .map(
                (entry) => entry.value.copyWith(
                  clearId: true,
                  clearTaskId: true,
                  orderIndex: startIdx + entry.key,
                ),
              )
              .toList();
          setState(() {
            if (cleanDrafts.isEmpty) {
              _subtaskError = (ctx) => ctx.tr(
                'AI chưa tạo được bước thực hiện nào cho công việc này.',
                'AI could not generate any steps for this task.',
              );
            } else {
              _subtasks.addAll(cleanDrafts);
            }
          });
        }
      }
    } catch (e) {
      if (mounted)
        setState(
          () => _subtaskError = (ctx) => ctx.errorText(ApiErrorParser.parse(e)),
        );
    } finally {
      if (mounted) setState(() => _breakingDown = false);
    }
  }

  Future<void> _pickTime(bool isStart) async {
    if (_isReadOnlyShared) return;
    final parts = (isStart ? _startTime : _endTime).split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 8,
      minute: int.tryParse(parts[1]) ?? 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted) return;
    if (picked != null) {
      final str =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        if (isStart) {
          _startTime = str;
          if (DateTimeUtils.parseTimeToMinutes(_endTime) <=
              DateTimeUtils.parseTimeToMinutes(str)) {
            _endTime = _addHour(str);
          }
        } else {
          _endTime = str;
        }
      });
      if (!_isQuadrantManual) _recomputeAutoQuadrant();
    }
  }

  Future<void> _pickDate() async {
    if (_isReadOnlyShared) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
      if (!_isQuadrantManual) {
        _recomputeAutoQuadrant();
      }
    }
  }

  Future<void> _openNearbyPicker() async {
    if (_isReadOnlyShared) return;
    final place = await showNearbyPlacesModal(
      context,
      taskTitle: _titleCtrl.text.trim(),
      taskNote: _noteCtrl.text.trim(),
      locationName: _locationCtrl.text.trim(),
      initialLat: _lat,
      initialLng: _lng,
    );
    if (place != null && mounted) {
      setState(() {
        _locationCtrl.text = '${place.name} - ${place.address}';
        _lat = place.latitude;
        _lng = place.longitude;
        _mapUrl = place.googleMapsUrl;
        _enableNearby = true;
        _showLocationField = true;
      });
      if (context.mounted) {
        showValidationSnackBar(
          context,
          context.tr(
            'Đã chọn địa điểm "${place.name}".',
            'Selected location "${place.name}".',
          ),
          isError: false,
        );
      }
    }
  }

  Future<void> _save({bool bypassOffHours = false}) async {
    if (_saving) return;
    final title = _titleCtrl.text.trim();
    final titleErr = validateTaskTitleRule(title);
    if (titleErr != null) {
      String message(BuildContext ctx) =>
          validateTaskTitleRule(title, isEnglish: ctx.isEn) ?? titleErr;
      setState(() => _error = message);
      showValidationSnackBar(context, message(context));
      return;
    }
    if (_noteCtrl.text.trim().length > 5000) {
      String message(BuildContext ctx) => ctx.tr(
        'Ghi chú không được vượt quá 5.000 ký tự.',
        'Notes cannot exceed 5,000 characters.',
      );
      setState(() => _error = message);
      showValidationSnackBar(context, message(context));
      return;
    }
    if (_locationCtrl.text.trim().length > 255) {
      String message(BuildContext ctx) => ctx.tr(
        'Địa điểm không được vượt quá 255 ký tự.',
        'Location cannot exceed 255 characters.',
      );
      setState(() => _error = message);
      showValidationSnackBar(context, message(context));
      return;
    }
    final startMin = DateTimeUtils.parseTimeToMinutes(_startTime);
    final endMin = DateTimeUtils.parseTimeToMinutes(_endTime);
    if (endMin <= startMin) {
      String message(BuildContext ctx) => ctx.tr(
        'Giờ kết thúc phải lớn hơn giờ bắt đầu.',
        'End time must be after start time.',
      );
      setState(() => _error = message);
      showValidationSnackBar(context, message(context));
      return;
    }
    if (_isLocked && !context.read<AuthProvider>().hasPassword) {
      String message(BuildContext ctx) => ctx.tr(
        'Tài khoản Google chưa có mật khẩu. Vui lòng vào Cài đặt -> Hồ sơ để tạo mật khẩu trước khi khóa.',
        'Your Google account does not have a password yet. Go to Settings -> Profile to set one before locking.',
      );
      setState(() => _error = message);
      showValidationSnackBar(context, message(context));
      return;
    }

    final tp = context.read<TaskProvider>();
    if (!bypassOffHours) {
      final check = checkWorkHoursConstraint(
        preferences: tp.preferences,
        date: _selectedDate,
        startHHmm: _startTime,
        endHHmm: _endTime,
        categoryType: _categoryType,
      );
      if (check.isOutsideWorkHours) {
        final proceed = await showSmoothDialog<bool>(
          context: context,
          builder: (ctx) {
            final dlgPalette = ctx.palette;
            return AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: dlgPalette.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      ctx.tr(
                        'Cảnh báo khung giờ làm việc',
                        'Outside working hours',
                      ),
                    ),
                  ),
                ],
              ),
              content: Text(
                ctx.tr(
                  '${check.reason}\n\nBạn có muốn tiếp tục lưu vào khung giờ này không?',
                  '${check.displayReason(isEnglish: true)}\n\nDo you still want to save this time slot?',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(ctx.tr('Chỉnh lại giờ', 'Adjust time')),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: dlgPalette.warning,
                    foregroundColor: SmartTaskPalette.onColor(
                      dlgPalette.warning,
                    ),
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(ctx.tr('Đồng ý lưu ngoài giờ', 'Save anyway')),
                ),
              ],
            );
          },
        );
        if (proceed != true || !mounted) return;
      }
    }

    final dateStr = DateTimeUtils.formatDateDDMMYYYY(_selectedDate);
    final isoStart = DateTimeUtils.normalizeToIsoDateTime(dateStr, _startTime);
    final isoEnd = DateTimeUtils.normalizeToIsoDateTime(dateStr, _endTime);
    final duration = endMin - startMin;

    final trimmedLocation = _showLocationField ? _locationCtrl.text.trim() : '';
    final locationCleared =
        _isEditing &&
        trimmedLocation.isEmpty &&
        (widget.task?.locationName?.isNotEmpty ?? false);

    final pendingSubtaskTitle = _newSubtaskCtrl.text.trim();
    if (pendingSubtaskTitle.length > 255) {
      String message(BuildContext ctx) => ctx.tr(
        'Tên việc nhỏ không được vượt quá 255 ký tự.',
        'Subtask title cannot exceed 255 characters.',
      );
      setState(() => _subtaskError = message);
      showValidationSnackBar(context, message(context));
      return;
    }

    final payload = TaskModel(
      id: widget.task?.id,
      workspaceId: _workspaceId ?? tp.resolveTargetWorkspaceId(),
      categoryId: _categoryId,
      categoryType: _categoryType ?? 'WORK',
      title: title,
      description: _noteCtrl.text.trim(),
      note: _noteCtrl.text.trim(),
      priority: _priority,
      status: _status,
      eisenhowerQuadrant: _quadrant,
      startTime: isoStart,
      endTime: isoEnd,
      estimatedDurationMinutes: duration,
      actualDurationMinutes: widget.task?.actualDurationMinutes ?? 0,
      isRecurring: _isRecurring,
      recurrenceRule: _isRecurring ? _recurrenceRule : null,
      colorCode: _colorCode,
      isAutoScheduled: widget.task?.isAutoScheduled ?? false,
      isLocked: _isLocked,
      locationName: trimmedLocation.isNotEmpty
          ? trimmedLocation
          : (locationCleared ? '' : null),
      latitude: locationCleared || !_showLocationField ? null : _lat,
      longitude: locationCleared || !_showLocationField ? null : _lng,
      mapUrl: locationCleared || !_showLocationField ? '' : _mapUrl,
      enableNearbySuggestion: _showLocationField && _enableNearby,
      isShared: widget.task?.isShared ?? false,
      sharePermission: widget.task?.sharePermission,
    );

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      TaskModel? savedResult;
      if (_isEditing) {
        savedResult = await tp.updateTask(
          widget.task!.id!,
          payload,
          refreshAfter: pendingSubtaskTitle.isEmpty,
        );
        if (pendingSubtaskTitle.isNotEmpty) {
          await _taskService.createSubtask(
            widget.task!.id!,
            SubtaskModel(
              title: pendingSubtaskTitle,
              orderIndex: _subtasks.length,
              durationMinutes: 15,
            ),
          );
          unawaited(tp.refreshTasksOnly());
        }
      } else {
        final draftSubtasks = <SubtaskModel>[
          ..._subtasks,
          if (pendingSubtaskTitle.isNotEmpty)
            SubtaskModel(
              title: pendingSubtaskTitle,
              orderIndex: _subtasks.length,
              durationMinutes: 15,
            ),
        ];
        final created = await tp.createTask(
          payload,
          refreshAfter: draftSubtasks.isEmpty,
        );
        savedResult = created;
        if (created?.id != null && draftSubtasks.isNotEmpty) {
          await Future.wait([
            for (var i = 0; i < draftSubtasks.length; i++)
              _taskService.createSubtask(
                created!.id!,
                draftSubtasks[i].copyWith(
                  clearId: true,
                  clearTaskId: true,
                  orderIndex: i,
                ),
              ),
          ]);
          unawaited(tp.refreshTasksOnly());
        }
      }
      if (mounted) {
        showValidationSnackBar(
          context,
          _isEditing
              ? context.tr(
                  'Đã cập nhật công việc "$title".',
                  'Updated task "$title".',
                )
              : context.tr(
                  'Đã tạo công việc "$title".',
                  'Created task "$title".',
                ),
          isError: false,
        );
        Navigator.of(context).pop(savedResult);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e));
        });
      }
    }
  }

  Future<void> _openDuplicateDialog() async {
    if (widget.task == null) return;
    final duplicated = await showDuplicateScheduleModal(
      context,
      task: widget.task!,
    );
    if (duplicated != null && duplicated > 0 && mounted) {
      Navigator.of(context).pop(widget.task);
    }
  }

  Future<void> _confirmDelete() async {
    if (widget.task?.id == null) return;
    final ok = await showSmoothDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Xóa công việc', 'Delete task')),
        content: Text(
          ctx.tr(
            'Bạn có chắc muốn xóa "${widget.task!.title}" không?',
            'Are you sure you want to delete "${widget.task!.title}"?',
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
    if (ok == true && mounted) {
      try {
        final deletedTitle = widget.task!.title;
        await context.read<TaskProvider>().deleteTask(widget.task!.id!);
        if (mounted) {
          showValidationSnackBar(
            context,
            context.tr(
              'Đã xóa công việc "$deletedTitle".',
              'Deleted task "$deletedTitle".',
            ),
            isError: false,
          );
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (mounted)
          setState(
            () => _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e)),
          );
      }
    }
  }

  Future<void> _leaveSharedTask() async {
    if (widget.task?.id == null) return;
    final ok = await showSmoothDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Rời khỏi lịch chia sẻ', 'Leave shared schedule')),
        content: Text(
          ctx.tr(
            'Bạn muốn rời khỏi lịch trình "${widget.task!.title}" do ${widget.task!.sharedByName ?? 'người khác'} chia sẻ?',
            'Leave schedule "${widget.task!.title}" shared by ${widget.task!.sharedByName ?? 'someone'}?',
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
            child: Text(ctx.tr('Rời khỏi', 'Leave')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      try {
        final sharedTitle = widget.task!.title;
        await context.read<TaskProvider>().leaveSharedTask(widget.task!.id!);
        if (mounted) {
          showValidationSnackBar(
            context,
            context.tr(
              'Đã rời khỏi lịch trình "$sharedTitle".',
              'Left shared schedule "$sharedTitle".',
            ),
            isError: false,
          );
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (mounted)
          setState(
            () => _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e)),
          );
      }
    }
  }

  InputDecoration _compactOutlineDecoration(
    SmartTaskPalette palette, {
    String? labelText,
    String? hintText,
    Widget? prefixIcon,
    Widget? suffixIcon,
    bool alignLabelWithHint = false,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: palette.glassBorder),
    );
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      prefixIcon: prefixIcon,
      prefixIconConstraints: prefixIcon != null
          ? const BoxConstraints(minWidth: 34, minHeight: 34)
          : null,
      suffixIcon: suffixIcon,
      suffixIconConstraints: suffixIcon != null
          ? const BoxConstraints(minWidth: 32, minHeight: 32)
          : null,
      alignLabelWithHint: alignLabelWithHint,
      isDense: true,
      filled: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      labelStyle: TextStyle(
        color: palette.textSecondary,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
      ),
      floatingLabelStyle: TextStyle(
        color: palette.textSecondary,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: TextStyle(
        color: palette.textSecondary.withValues(alpha: 0.72),
        fontSize: 13.5,
      ),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: palette.primary, width: 1.4),
      ),
    );
  }

  Widget _buildOutlinedPickerTile({
    required SmartTaskPalette palette,
    required String label,
    required String value,
    IconData? icon,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          isDense: true,
          filled: false,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 10,
          ),
          labelStyle: TextStyle(
            color: palette.textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
          floatingLabelStyle: TextStyle(
            color: palette.textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: palette.glassBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: palette.glassBorder),
          ),
        ),
        child: Row(
          mainAxisAlignment: icon != null
              ? MainAxisAlignment.start
              : MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: palette.textSecondary),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final categories = tp.categories
        .where((c) => _workspaceId == null || c.workspaceId == _workspaceId)
        .toList();
    final completedSubCount = _subtasks.where((s) => s.isCompleted).length;

    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom + media.padding.bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
      decoration: BoxDecoration(
        color: palette.glassSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: palette.glassBorder),
      ),
      padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + bottomInset),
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
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  _isEditing
                      ? context.tr('Chỉnh sửa công việc', 'Edit task')
                      : context.tr('Thêm công việc mới', 'New task'),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (_isEditing && widget.task?.isShared != true)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: context.tr('Nhân bản công việc', 'Duplicate task'),
                  onPressed: _openDuplicateDialog,
                  icon: Icon(
                    Icons.content_copy_rounded,
                    size: 20,
                    color: palette.warning,
                  ),
                ),
              if (_isEditing && widget.task?.isShared != true)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: context.tr('Chia sẻ lịch trình', 'Share schedule'),
                  onPressed: () => showScheduleShareModal(
                    context,
                    taskId: widget.task!.id!,
                    taskTitle: widget.task!.title,
                    onUpdated: () => tp.fetchAllData(silent: true),
                  ),
                  icon: Icon(
                    Icons.share_outlined,
                    size: 20,
                    color: palette.primary,
                  ),
                ),
              if (_isEditing && widget.task?.isShared == true)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: context.tr(
                    'Rời khỏi lịch chia sẻ',
                    'Leave shared schedule',
                  ),
                  onPressed: _leaveSharedTask,
                  icon: Icon(
                    Icons.exit_to_app_rounded,
                    size: 20,
                    color: palette.danger,
                  ),
                ),
              if (_isEditing && widget.task?.isShared != true)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: context.tr('Xóa công việc', 'Delete task'),
                  onPressed: _confirmDelete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 21,
                    color: palette.danger,
                  ),
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: context.tr('Đóng', 'Close'),
                onPressed: () {
                  dismissKeyboard(context);
                  Navigator.of(context).pop();
                },
                icon: Icon(
                  Icons.close_rounded,
                  size: 22,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
          if (widget.task?.isShared == true)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: (_isReadOnlyShared ? palette.info : palette.primary)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.group_rounded,
                    size: 15,
                    color: _isReadOnlyShared ? palette.info : palette.primary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      context.tr(
                        'Chia sẻ bởi ${widget.task!.sharedByName ?? widget.task!.sharedByEmail ?? 'Người dùng'} · ${_isReadOnlyShared ? 'Chỉ xem' : 'Quyền chỉnh sửa'}',
                        'Shared by ${widget.task!.sharedByName ?? widget.task!.sharedByEmail ?? 'User'} · ${_isReadOnlyShared ? 'View only' : 'Editor'}',
                      ),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_error != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: palette.danger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _error!(context),
                style: TextStyle(color: palette.danger, fontSize: 12),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 6, bottom: 8),
              children: [
                // 1. Tên công việc *
                TextField(
                  controller: _titleCtrl,
                  readOnly: _isReadOnlyShared,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: _compactOutlineDecoration(
                    palette,
                    labelText: context.tr('Tên công việc *', 'Task title *'),
                    hintText: context.tr(
                      'VD: Họp sprint, Đi siêu thị, Ôn thi...',
                      'e.g. Sprint meeting, Grocery run, Study...',
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // 2. Ghi chú / Mô tả (compact 2-3 lines)
                TextField(
                  controller: _noteCtrl,
                  readOnly: _isReadOnlyShared,
                  minLines: 2,
                  maxLines: 3,
                  style: TextStyle(color: palette.textPrimary, fontSize: 13.5),
                  decoration: _compactOutlineDecoration(
                    palette,
                    labelText: context.tr(
                      'Ghi chú / Mô tả',
                      'Notes / Description',
                    ),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),

                // 3. Hàng Ngày | Từ | Đến gọn theo đúng mẫu
                Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: _buildOutlinedPickerTile(
                        palette: palette,
                        label: context.tr('Ngày', 'Date'),
                        icon: Icons.calendar_today_outlined,
                        value: DateTimeUtils.formatDisplayDate(
                          _selectedDate,
                          isEnglish: context.isEn,
                        ),
                        onTap: _isReadOnlyShared ? null : _pickDate,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: _buildOutlinedPickerTile(
                        palette: palette,
                        label: context.tr('Từ', 'From'),
                        value: _startTime,
                        onTap: _isReadOnlyShared ? null : () => _pickTime(true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: _buildOutlinedPickerTile(
                        palette: palette,
                        label: context.tr('Đến', 'To'),
                        value: _endTime,
                        onTap: _isReadOnlyShared
                            ? null
                            : () => _pickTime(false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 4. Không gian làm việc (dùng chung UI floating-label chuẩn Panel trái)
                WorkspaceSelectorBar(
                  selectedWorkspaceId: _workspaceId,
                  readOnly: _isReadOnlyShared,
                  onWorkspaceChanged: (wsId) {
                    setState(() {
                      _workspaceId = wsId;
                      _categoryId = null;
                    });
                  },
                ),
                const SizedBox(height: 10),

                // 5. Phân loại (horizontal compact chips)
                Row(
                  children: [
                    Text(
                      context.tr('Phân loại', 'Category'),
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    if (!_isReadOnlyShared) ...[
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () async {
                          final created = await showCreateOrEditCategoryDialog(
                            context,
                            workspaceId: _workspaceId,
                          );
                          if (created != null && mounted) {
                            setState(() {
                              _categoryId = created.id;
                              _categoryType = normalizeCategoryType(
                                created.name,
                              );
                              _colorCode = created.colorCode;
                            });
                            if (!_isQuadrantManual) {
                              _recomputeAutoQuadrant();
                            }
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add_rounded,
                                size: 15,
                                color: palette.primary,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                context.tr('Thêm', 'Add'),
                                style: TextStyle(
                                  color: palette.primary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (categories.isNotEmpty)
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => showCategoryPickerSheet(
                            context,
                            currentCategoryId: _categoryId,
                            workspaceId: _workspaceId,
                            allLabel: context.tr(
                              'Không gắn nhóm',
                              'No category',
                            ),
                            onSelected: (cat) {
                              setState(() {
                                _categoryId = cat?.id;
                                _categoryType = cat != null
                                    ? normalizeCategoryType(cat.name)
                                    : 'WORK';
                                _colorCode = cat?.colorCode;
                              });
                              if (!_isQuadrantManual) {
                                _recomputeAutoQuadrant();
                              }
                            },
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.tune_rounded,
                              size: 15,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                HorizontalFadeEdge(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: categories.map((cat) {
                        final color = AppTheme.parseHexColor(cat.colorCode);
                        final selected = _categoryId == cat.id;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: _isReadOnlyShared
                                ? null
                                : () {
                                    setState(() {
                                      if (selected) {
                                        _categoryId = null;
                                        _categoryType = 'WORK';
                                        _colorCode = null;
                                      } else {
                                        _categoryId = cat.id;
                                        _categoryType = normalizeCategoryType(
                                          cat.name,
                                        );
                                        _colorCode = cat.colorCode;
                                      }
                                    });
                                    if (!_isQuadrantManual) {
                                      _recomputeAutoQuadrant();
                                    }
                                  },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? color.withValues(alpha: 0.18)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected ? color : palette.glassBorder,
                                  width: selected ? 1.3 : 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: color,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    AppStrings.of(context)
                                        .builtInCategoryName(cat.name),
                                    style: TextStyle(
                                      color: selected
                                          ? palette.textPrimary
                                          : palette.textSecondary,
                                      fontSize: 12.5,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // 6. Độ ưu tiên | Trạng thái (compact 2-column outlined dropdowns)
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue:
                            const [
                              'LOW',
                              'MEDIUM',
                              'HIGH',
                              'URGENT',
                            ].contains(_priority)
                            ? _priority
                            : 'MEDIUM',
                        isExpanded: true,
                        isDense: true,
                        decoration: _compactOutlineDecoration(
                          palette,
                          labelText: context.tr('Độ ưu tiên', 'Priority'),
                        ),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'LOW',
                            child: Text(
                              context.tr('Thấp', 'Low'),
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
                            value: 'HIGH',
                            child: Text(
                              context.tr('Cao', 'High'),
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
                        ],
                        onChanged: _isReadOnlyShared
                            ? null
                            : (v) {
                                setState(() => _priority = v ?? 'MEDIUM');
                                if (!_isQuadrantManual) {
                                  _recomputeAutoQuadrant();
                                }
                              },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue:
                            const [
                              'TODO',
                              'IN_PROGRESS',
                              'OVERDUE',
                              'COMPLETED',
                              'CANCELLED',
                            ].contains(_status)
                            ? _status
                            : 'TODO',
                        isExpanded: true,
                        isDense: true,
                        decoration: _compactOutlineDecoration(
                          palette,
                          labelText: context.tr('Trạng thái', 'Status'),
                        ),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'TODO',
                            child: Text(
                              context.tr('Cần làm', 'To do'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'IN_PROGRESS',
                            child: Text(
                              context.tr('Đang làm', 'In progress'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'OVERDUE',
                            child: Text(
                              context.tr('Quá hạn', 'Overdue'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'COMPLETED',
                            child: Text(
                              context.tr('Hoàn thành', 'Completed'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'CANCELLED',
                            child: Text(
                              context.tr('Đã hủy', 'Cancelled'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        onChanged: _isReadOnlyShared
                            ? null
                            : (v) => setState(() => _status = v ?? 'TODO'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 7. Ma trận Eisenhower + Địa điểm (chỉ hiện khi công việc có đi lại / mua sắm / gặp gỡ)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue:
                            const [
                              'DO_FIRST',
                              'SCHEDULE',
                              'DELEGATE',
                              'DONT_DO',
                            ].contains(_quadrant)
                            ? _quadrant
                            : 'SCHEDULE',
                        isExpanded: true,
                        isDense: true,
                        decoration: _compactOutlineDecoration(
                          palette,
                          labelText: context.tr(
                            'Ma trận Eisenhower',
                            'Eisenhower Matrix',
                          ),
                        ),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        items: _showLocationField
                            ? [
                                DropdownMenuItem(
                                  value: 'DO_FIRST',
                                  child: Text(
                                    context.tr('Q1: Khẩn cấp', 'Q1: Urgent'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'SCHEDULE',
                                  child: Text(
                                    context.tr('Q2: Lên lịch', 'Q2: Schedule'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'DELEGATE',
                                  child: Text(
                                    context.tr('Q3: Ủy quyền', 'Q3: Delegate'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'DONT_DO',
                                  child: Text(
                                    context.tr('Q4: Loại bỏ', 'Q4: Eliminate'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ]
                            : [
                                DropdownMenuItem(
                                  value: 'DO_FIRST',
                                  child: Text(
                                    context.tr(
                                      'Q1: Khẩn cấp & Quan trọng',
                                      'Q1: Urgent & Important',
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'SCHEDULE',
                                  child: Text(
                                    context.tr(
                                      'Q2: Quan trọng, Không khẩn cấp',
                                      'Q2: Important, Not Urgent',
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'DELEGATE',
                                  child: Text(
                                    context.tr(
                                      'Q3: Khẩn cấp, Ủy quyền',
                                      'Q3: Urgent, Delegate',
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'DONT_DO',
                                  child: Text(
                                    context.tr(
                                      'Q4: Có thể loại bỏ',
                                      'Q4: Can Eliminate',
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                        onChanged: _isReadOnlyShared
                            ? null
                            : (v) => setState(() {
                                _isQuadrantManual = true;
                                _quadrant = v ?? 'SCHEDULE';
                              }),
                      ),
                    ),
                    if (_showLocationField) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const Key('task_form_location_field'),
                          controller: _locationCtrl,
                          readOnly: _isReadOnlyShared,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 13,
                          ),
                          decoration: _compactOutlineDecoration(
                            palette,
                            hintText: context.tr('Địa điểm', 'Location'),
                            prefixIcon: Icon(
                              Icons.location_on_outlined,
                              size: 17,
                              color: palette.textSecondary,
                            ),
                            suffixIcon: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 30,
                                    minHeight: 30,
                                  ),
                                  tooltip: context.tr(
                                    'Gợi ý địa điểm gần đây',
                                    'Suggest nearby places',
                                  ),
                                  onPressed: _isReadOnlyShared
                                      ? null
                                      : _openNearbyPicker,
                                  icon: Icon(
                                    Icons.explore_outlined,
                                    size: 18,
                                    color: palette.primary,
                                  ),
                                ),
                                if (_mapUrl != null && _mapUrl!.isNotEmpty)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 30,
                                      minHeight: 30,
                                    ),
                                    tooltip: context.tr(
                                      'Mở Google Maps',
                                      'Open Google Maps',
                                    ),
                                    onPressed: () async {
                                      final uri =
                                          InputSecurityGuard.parseSafeExternalUri(
                                            _mapUrl,
                                          );
                                      if (uri != null &&
                                          await canLaunchUrl(uri)) {
                                        await launchUrl(
                                          uri,
                                          mode: LaunchMode.externalApplication,
                                        );
                                      }
                                    },
                                    icon: Icon(
                                      Icons.map_outlined,
                                      size: 17,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),

                // 8. Lặp lại / Thói quen định kỳ
                SmoothSwitchTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 2),
                  secondary: Icon(
                    Icons.repeat_rounded,
                    size: 19,
                    color: _isRecurring
                        ? palette.primary
                        : palette.textSecondary,
                  ),
                  title: Text(
                    context.tr(
                      'Lặp lại / Thói quen định kỳ',
                      'Recurring / Habit',
                    ),
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: _isEditing &&
                          (widget.task!.isRecurring ||
                              widget.task!.streakCount >= 2)
                      ? Text(
                          context.tr(
                            'Chuỗi Streak: ${widget.task!.streakCount} ngày',
                            'Streak: ${widget.task!.streakCount} ${widget.task!.streakCount == 1 ? 'day' : 'days'}',
                          ),
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11.5,
                          ),
                        )
                      : null,
                  value: _isRecurring,
                  activeColor: palette.primary,
                  onChanged: _isReadOnlyShared
                      ? null
                      : (v) {
                          setState(() {
                            _isRecurringManual = true;
                            _isRecurring = v;
                          });
                          if (!_isQuadrantManual) _recomputeAutoQuadrant();
                        },
                ),
                SmoothExpandable(
                  expanded: _isRecurring,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<String>(
                          key: ValueKey<String>(_recurrenceRule),
                          initialValue:
                              const [
                                'DAILY',
                                'WEEKDAYS',
                                'WEEKLY',
                                'MONTHLY',
                              ].contains(_recurrenceRule)
                              ? _recurrenceRule
                              : 'DAILY',
                          isDense: true,
                          decoration: _compactOutlineDecoration(
                            palette,
                            labelText: context.tr(
                              'Tần suất lặp lại',
                              'Repeat cycle',
                            ),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 'DAILY',
                              child: Text(context.tr('Hàng ngày', 'Daily')),
                            ),
                            DropdownMenuItem(
                              value: 'WEEKDAYS',
                              child: Text(
                                context.tr('Thứ 2 - Thứ 6', 'Weekdays'),
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'WEEKLY',
                              child: Text(context.tr('Hàng tuần', 'Weekly')),
                            ),
                            DropdownMenuItem(
                              value: 'MONTHLY',
                              child: Text(context.tr('Hàng tháng', 'Monthly')),
                            ),
                          ],
                          onChanged: _isReadOnlyShared
                              ? null
                              : (v) => setState(() {
                                  _isRecurringManual = true;
                                  _recurrenceRule = v ?? 'DAILY';
                                }),
                        ),
                        if (_isEditing) ...[
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () async {
                                try {
                                  await tp.checkInHabit(widget.task!.id!);
                                  if (context.mounted) {
                                    showValidationSnackBar(
                                      context,
                                      context.tr(
                                        'Đã check-in thói quen hôm nay!',
                                        'Checked in habit for today!',
                                      ),
                                      isError: false,
                                    );
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    showValidationSnackBar(
                                      context,
                                      context.errorText(
                                        ApiErrorParser.parse(e),
                                      ),
                                    );
                                  }
                                }
                              },
                              icon: Icon(
                                Icons.local_fire_department_rounded,
                                size: 16,
                                color: palette.warning,
                              ),
                              label: Text(
                                tp.isHabitCheckedToday(widget.task!.id!)
                                    ? context.tr(
                                        'Đã check-in hôm nay',
                                        'Checked in today',
                                      )
                                    : context.tr(
                                        'Check-in thói quen hôm nay',
                                        'Check in today',
                                      ),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // 9. Khóa công việc riêng tư (Android Material eye icon)
                SmoothSwitchTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 2),
                  secondary: EyeLockIcon(
                    locked: _isLocked,
                    size: 19,
                    color: _isLocked ? palette.warning : palette.textSecondary,
                  ),
                  title: Text(
                    context.tr('Khóa công việc riêng tư', 'Lock private task'),
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  value: _isLocked,
                  activeColor: palette.warning,
                  onChanged: _isReadOnlyShared
                      ? null
                      : (v) async {
                          if (v && !context.read<AuthProvider>().hasPassword) {
                            final linked = await showGoogleAccountLinkDialog(
                              context,
                            );
                            if (!mounted || !linked) return;
                          }
                          setState(() => _isLocked = v);
                        },
                ),

                Divider(
                  height: 16,
                  color: palette.glassBorder.withValues(alpha: 0.7),
                ),

                // 10. Việc nhỏ (Subtasks) + AI Chia nhỏ
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _subtasks.isEmpty
                            ? context.tr('Việc nhỏ (Subtasks)', 'Subtasks')
                            : context.tr(
                                'Việc nhỏ ($completedSubCount/${_subtasks.length})',
                                'Subtasks ($completedSubCount/${_subtasks.length})',
                              ),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: (_breakingDown || _isReadOnlyShared)
                          ? null
                          : _aiBreakdown,
                      icon: _breakingDown
                          ? const SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              Icons.auto_awesome_rounded,
                              size: 15,
                              color: palette.primary,
                            ),
                      label: Text(
                        context.tr('AI Chia nhỏ', 'AI Breakdown'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_subtaskError != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: palette.danger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      _subtaskError!(context),
                      style: TextStyle(color: palette.danger, fontSize: 11.5),
                    ),
                  ),
                if (_subtasks.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: completedSubCount / _subtasks.length,
                      minHeight: 3.5,
                      backgroundColor: palette.bgMid,
                      color: palette.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                if (_loadingSubtasks)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                else
                  ..._subtasks.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final sub = entry.value;
                    return CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: palette.primary,
                      checkColor: palette.onPrimary,
                      value: sub.isCompleted,
                      title: Text(
                        sub.durationMinutes != null && sub.durationMinutes! > 0
                            ? context.tr(
                                '${sub.title} (${sub.durationMinutes}p)',
                                '${sub.title} (${sub.durationMinutes}m)',
                              )
                            : sub.title,
                        style: TextStyle(
                          fontSize: 13,
                          color: sub.isCompleted
                              ? palette.textSecondary
                              : palette.textPrimary,
                          decoration: sub.isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      secondary: _isReadOnlyShared
                          ? null
                          : IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                Icons.close_rounded,
                                size: 17,
                                color: palette.textSecondary,
                              ),
                              onPressed: () => _deleteSubtask(idx),
                            ),
                      onChanged: _isReadOnlyShared
                          ? null
                          : (_) => _toggleSubtask(idx),
                    );
                  }),
                if (!_isReadOnlyShared) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _newSubtaskCtrl,
                          onSubmitted: (_) => _addSubtask(),
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 13.5,
                          ),
                          decoration: _compactOutlineDecoration(
                            palette,
                            hintText: context.tr(
                              'Thêm bước thực hiện nhỏ...',
                              'Add a subtask step...',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: context.tr('Thêm việc nhỏ', 'Add subtask'),
                        onPressed: _addingSubtask ? null : _addSubtask,
                        icon: _addingSubtask
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                Icons.add_circle_rounded,
                                size: 26,
                                color: palette.primary,
                              ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
          if (!_isReadOnlyShared) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                if (_isEditing && widget.task?.isShared != true) ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      side: BorderSide(
                        color: palette.warning.withValues(alpha: 0.7),
                      ),
                      foregroundColor: palette.warning,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    onPressed: _saving ? null : _openDuplicateDialog,
                    icon: const Icon(Icons.content_copy_rounded, size: 17),
                    label: Text(
                      context.tr('Nhân bản', 'Duplicate'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    onPressed: _saving ? null : () => _save(),
                    child: _saving
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: palette.onPrimary,
                            ),
                          )
                        : Text(
                            _isEditing
                                ? context.tr('Lưu thay đổi', 'Save changes')
                                : context.tr('Tạo công việc', 'Create task'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../core/utils/task_rules.dart';
import '../../../data/models/task_models.dart';
import '../../../data/models/team_models.dart';
import '../../../data/services/ai_service.dart';
import '../../../data/services/task_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/team_provider.dart';
import '../common/app_animations.dart';
import '../common/smart_network_image.dart';
import '../task/schedule_share_modal.dart';

Future<void> showTeamIssueModal(
  BuildContext context, {
  required TeamWorkspaceSummary workspace,
  TeamIssueItem? issue,
  String initialStatus = 'TODO',
  String initialType = 'TASK',
  DateTime? initialDate,
}) {
  return showSmoothBottomSheet(
    context: context,
    builder: (_) => _TeamIssueSheet(
      workspace: workspace,
      issue: issue,
      initialStatus: initialStatus,
      initialType: initialType,
      initialDate: initialDate,
    ),
  );
}

class _TeamIssueSheet extends StatefulWidget {
  final TeamWorkspaceSummary workspace;
  final TeamIssueItem? issue;
  final String initialStatus;
  final String initialType;
  final DateTime? initialDate;

  const _TeamIssueSheet({
    required this.workspace,
    this.issue,
    required this.initialStatus,
    required this.initialType,
    this.initialDate,
  });

  @override
  State<_TeamIssueSheet> createState() => _TeamIssueSheetState();
}

class _TeamIssueSheetState extends State<_TeamIssueSheet> {
  final TaskService _taskService = TaskService();
  final AiService _aiService = AiService();

  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _pointsCtrl;
  final _subtaskCtrl = TextEditingController();

  late String _issueType;
  late String _boardStatus;
  late String _priority;
  int? _assigneeId;
  DateTime? _dueDate;
  DateTime? _scheduleDate;
  String _startHm = '09:00';
  String _endHm = '23:59';
  bool _hasSchedule = false;

  String _currentStartHm() {
    final now = DateTime.now();
    if (now.hour == 23 && now.minute >= 59) return '23:58';
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }

  List<SubtaskModel> _subtasks = [];
  List<SubtaskModel> _pendingSubtasks = [];
  bool _loadingSubtasks = false;
  bool _generatingSubtasks = false;

  bool _saving = false;
  ({String vi, String? en})? _error;

  bool get _isEditing => widget.issue != null;

  @override
  void initState() {
    super.initState();
    final i = widget.issue;
    _titleCtrl = TextEditingController(text: i?.title ?? '');
    _descCtrl = TextEditingController(text: i?.description ?? '');
    _pointsCtrl =
        TextEditingController(text: i?.storyPoints?.toString() ?? '');
    _issueType = i?.issueType ?? widget.initialType;
    _boardStatus = i?.boardStatus ?? widget.initialStatus;
    _priority = i?.priority ?? 'MEDIUM';
    _assigneeId = i?.assigneeId;
    _dueDate = DateTimeUtils.parseIsoToLocal(i?.dueDate);
    if (i?.startTime != null) {
      _hasSchedule = true;
      _scheduleDate = DateTimeUtils.parseIsoToLocal(i!.startTime);
      _startHm = DateTimeUtils.extractHHmm(i.startTime);
      _endHm = DateTimeUtils.extractHHmm(i.endTime, fallback: '23:59');
    } else {
      _startHm = _currentStartHm();
      _endHm = '23:59';
      if (widget.initialDate != null) {
        _hasSchedule = true;
        _scheduleDate = widget.initialDate;
      }
    }
    if (_isEditing) {
      _loadSubtasks();
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _pointsCtrl.dispose();
    _subtaskCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSubtasks() async {
    if (widget.issue == null) return;
    setState(() => _loadingSubtasks = true);
    try {
      final list = await _taskService.getSubtasks(widget.issue!.id);
      if (mounted) setState(() => _subtasks = list);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingSubtasks = false);
    }
  }

  Future<void> _addSubtask() async {
    final title = _subtaskCtrl.text.trim();
    if (title.isEmpty) {
      final msg = (
        vi: 'Vui lòng nhập nội dung việc nhỏ trước khi thêm.',
        en: 'Please enter a subtask title before adding.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }
    if (title.length > 255) {
      final msg = (
        vi: 'Nội dung việc nhỏ không được vượt quá 255 ký tự.',
        en: 'Subtask title cannot exceed 255 characters.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }
    _subtaskCtrl.clear();

    if (_isEditing) {
      try {
        final created = await _taskService.createSubtask(
          widget.issue!.id,
          SubtaskModel(
            taskId: widget.issue!.id,
            title: title,
            durationMinutes: 15,
          ),
        );
        if (mounted) setState(() => _subtasks.add(created));
        if (mounted) {
          context.read<TeamProvider>().fetchIssues(widget.workspace.id, silent: true);
        }
      } catch (e) {
        if (mounted) setState(() => _error = (vi: ApiErrorParser.parse(e), en: null));
      }
    } else {
      setState(() {
        _pendingSubtasks.add(SubtaskModel(title: title, durationMinutes: 15));
      });
    }
  }

  Future<void> _toggleSubtask(SubtaskModel st) async {
    if (!st.isPersisted) {
      final idx = _pendingSubtasks.indexOf(st);
      if (idx != -1) {
        setState(() {
          _pendingSubtasks[idx] = st.copyWith(isCompleted: !st.isCompleted);
        });
      }
      return;
    }
    try {
      final updated = await _taskService.toggleSubtask(st.id!);
      if (mounted) {
        setState(() {
          final idx = _subtasks.indexWhere((s) => s.id == st.id);
          if (idx != -1) _subtasks[idx] = updated;
        });
        context.read<TeamProvider>().fetchIssues(widget.workspace.id, silent: true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = (vi: ApiErrorParser.parse(e), en: null));
    }
  }

  Future<void> _deleteSubtask(SubtaskModel st, int index) async {
    if (!_isEditing || !st.isPersisted) {
      setState(() => _pendingSubtasks.removeAt(index));
      return;
    }
    try {
      await _taskService.deleteSubtask(st.id!);
      if (mounted) {
        setState(() => _subtasks.removeWhere((s) => s.id == st.id));
        context.read<TeamProvider>().fetchIssues(widget.workspace.id, silent: true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = (vi: ApiErrorParser.parse(e), en: null));
    }
  }

  Future<void> _aiBreakdown() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _error = (
            vi: 'Nhập tiêu đề để AI gợi ý checklist.',
            en: 'Enter a title for AI to suggest a checklist.',
          ));
      return;
    }
    setState(() {
      _generatingSubtasks = true;
      _error = null;
    });
    try {
      final generated = await _aiService.breakdownByPrompt(
        taskId: widget.issue?.id,
        title: title,
        description: _descCtrl.text.trim(),
        durationMinutes: 60,
      );
      if (!mounted) return;
      if (_isEditing) {
        await _loadSubtasks();
        if (mounted) {
          context.read<TeamProvider>().fetchIssues(widget.workspace.id, silent: true);
        }
      } else {
        final cleanDrafts = generated
            .map((s) => s.copyWith(clearId: true, clearTaskId: true))
            .toList();
        setState(() => _pendingSubtasks = [..._pendingSubtasks, ...cleanDrafts]);
      }
    } catch (e) {
      if (mounted) setState(() => _error = (vi: ApiErrorParser.parse(e), en: null));
    } finally {
      if (mounted) setState(() => _generatingSubtasks = false);
    }
  }

  List<TeamIssueItem> _findScheduleConflicts(List<TeamIssueItem> allIssues) {
    if (!_hasSchedule || _scheduleDate == null) return const [];
    final sMin = DateTimeUtils.parseTimeToMinutes(_startHm);
    final eMin = DateTimeUtils.parseTimeToMinutes(_endHm);
    if (eMin <= sMin) return const [];

    final dStr = DateTimeUtils.formatDateDDMMYYYY(_scheduleDate!);
    final startIso = DateTimeUtils.normalizeToIsoDateTime(dStr, _startHm);
    final endIso = DateTimeUtils.normalizeToIsoDateTime(dStr, _endHm);
    final startDt = DateTimeUtils.parseIsoToLocal(startIso);
    final endDt = DateTimeUtils.parseIsoToLocal(endIso);
    if (startDt == null || endDt == null) return const [];

    return allIssues.where((other) {
      if (widget.issue != null && other.id == widget.issue!.id) return false;
      if (other.startTime == null || other.startTime!.isEmpty) return false;
      final os = DateTimeUtils.parseIsoToLocal(other.startTime);
      final oe = DateTimeUtils.parseIsoToLocal(other.endTime) ??
          os?.add(const Duration(hours: 1));
      if (os == null || oe == null) return false;
      return startDt.isBefore(oe) && os.isBefore(endDt);
    }).toList();
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _titleCtrl.text.trim();
    final titleErr = validateTaskTitleRule(title);
    if (titleErr != null) {
      final en = title.isEmpty
          ? 'Enter an issue title before saving.'
          : 'Issue title cannot exceed 255 characters.';
      setState(() => _error = (vi: titleErr, en: en));
      showValidationSnackBar(context, context.tr(titleErr, en));
      return;
    }
    if (_descCtrl.text.trim().length > 5000) {
      final msg = (
        vi: 'Mô tả công việc nhóm không được vượt quá 5.000 ký tự.',
        en: 'Team issue description cannot exceed 5,000 characters.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }

    final rawPts = _pointsCtrl.text.trim();
    int? pts;
    if (rawPts.isNotEmpty) {
      pts = int.tryParse(rawPts);
      if (pts == null || pts < 0 || pts > 100) {
        final msg = (
          vi: 'Story Points phải là số nguyên từ 0 đến 100.',
          en: 'Story Points must be an integer between 0 and 100.',
        );
        setState(() => _error = msg);
        showValidationSnackBar(context, context.tr(msg.vi, msg.en));
        return;
      }
    }

    if (_hasSchedule && _scheduleDate == null) {
      final msg = (
        vi: 'Vui lòng chọn ngày thực hiện khi bật xếp lịch.',
        en: 'Please pick a date when scheduling is enabled.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }

    if (_hasSchedule &&
        DateTimeUtils.parseTimeToMinutes(_endHm) <=
            DateTimeUtils.parseTimeToMinutes(_startHm)) {
      final msg = (
        vi: 'Giờ kết thúc phải lớn hơn giờ bắt đầu.',
        en: 'End time must be after start time.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }

    String? startIso;
    String? endIso;
    if (_hasSchedule && _scheduleDate != null) {
      final d = DateTimeUtils.formatDateDDMMYYYY(_scheduleDate!);
      startIso = DateTimeUtils.normalizeToIsoDateTime(d, _startHm);
      endIso = DateTimeUtils.normalizeToIsoDateTime(d, _endHm);
    }

    String? dueIso;
    if (_dueDate != null) {
      dueIso = DateTimeUtils.normalizeToIsoDateTime(
          DateTimeUtils.formatDateDDMMYYYY(_dueDate!), '23:59');
    }

    final payload = <String, dynamic>{
      'title': title,
      'description': _descCtrl.text.trim(),
      'issueType': _issueType,
      'boardStatus': _boardStatus,
      'priority': _priority,
      if (pts != null) 'storyPoints': pts else 'clearStoryPoints': true,
      if (_assigneeId != null)
        'assigneeId': _assigneeId
      else
        'clearAssignee': true,
      if (startIso != null && endIso != null) ...{
        'startTime': startIso,
        'endTime': endIso,
      } else
        'clearSchedule': true,
      if (dueIso != null) 'dueDate': dueIso else 'clearDueDate': true,
    };

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final tp = context.read<TeamProvider>();
      if (_isEditing) {
        final updated =
            await tp.updateIssue(widget.workspace.id, widget.issue!.id, payload);
        if (mounted) {
          showValidationSnackBar(
            context,
            context.tr(
              'Đã cập nhật công việc ${updated.issueKey}.',
              'Updated issue ${updated.issueKey}.',
            ),
            isError: false,
          );
        }
      } else {
        final created = await tp.createIssue(widget.workspace.id, payload);
        for (final st in _pendingSubtasks) {
          try {
            await _taskService.createSubtask(
              created.id,
              SubtaskModel(
                taskId: created.id,
                title: st.title,
                durationMinutes: st.durationMinutes,
              ),
            );
          } catch (_) {}
        }
        if (_pendingSubtasks.isNotEmpty) {
          await tp.fetchIssues(widget.workspace.id, silent: true);
        }
        if (mounted) {
          showValidationSnackBar(
            context,
            context.tr(
              'Đã tạo công việc ${created.issueKey}!',
              'Created issue ${created.issueKey}!',
            ),
            isError: false,
          );
        }
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = (vi: ApiErrorParser.parse(e), en: null);
        });
      }
    }
  }

  Future<void> _delete() async {
    if (widget.issue == null) return;
    final ok = await showSmoothDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Xóa issue', 'Delete issue')),
        content: Text(ctx.tr(
          'Bạn có chắc muốn xóa [${widget.issue!.issueKey}] ${widget.issue!.title}?',
          'Are you sure you want to delete [${widget.issue!.issueKey}] ${widget.issue!.title}?',
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('Hủy', 'Cancel'))),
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
        final deletedKey = widget.issue!.issueKey;
        await context
            .read<TeamProvider>()
            .deleteIssue(widget.workspace.id, widget.issue!.id);
        if (mounted) {
          showValidationSnackBar(
            context,
            context.tr(
              'Đã xóa công việc $deletedKey.',
              'Deleted issue $deletedKey.',
            ),
            isError: false,
          );
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (mounted) setState(() => _error = (vi: ApiErrorParser.parse(e), en: null));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final team = context.watch<TeamProvider>();
    final auth = context.watch<AuthProvider>();
    final canManageTeam =
        widget.workspace.myRole == 'OWNER' || widget.workspace.myRole == 'ADMIN';
    final me = widget.workspace.members
        .where((m) =>
            auth.userEmail != null &&
            m.email.toLowerCase() == auth.userEmail!.toLowerCase())
        .firstOrNull;
    final canDelete = _isEditing &&
        (canManageTeam ||
            (me != null && widget.issue!.reporterId == me.userId));

    final conflicts = _findScheduleConflicts(team.issues);
    final activeChecklist = _isEditing ? _subtasks : _pendingSubtasks;
    final doneChecklist = _isEditing
        ? _subtasks.where((s) => s.isCompleted).length
        : 0;

    final media = MediaQuery.of(context);
    final bottomInset = media.padding.bottom;

    return Container(
      margin: EdgeInsets.only(bottom: media.viewInsets.bottom),
      constraints: BoxConstraints(maxHeight: media.size.height * 0.88),
      decoration: BoxDecoration(
        color: palette.glassSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: palette.glassBorder),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomInset),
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
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isEditing
                          ? context.tr(
                              '${widget.issue!.issueKey} • Chi tiết công việc nhóm',
                              '${widget.issue!.issueKey} • Team issue details',
                            )
                          : context.tr(
                              'Thêm công việc nhóm (${widget.workspace.projectKey})',
                              'Add team issue (${widget.workspace.projectKey})',
                            ),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_isEditing &&
                        (widget.issue!.reporterName ?? '').isNotEmpty)
                      Text(
                        context.tr(
                          'Người tạo: ${widget.issue!.reporterName}',
                          'Reporter: ${widget.issue!.reporterName}',
                        ),
                        style: TextStyle(
                            color: palette.textSecondary, fontSize: 11.5),
                      ),
                  ],
                ),
              ),
              if (_isEditing)
                IconButton(
                  tooltip: context.tr('Chia sẻ lịch trình', 'Share schedule'),
                  onPressed: () => showScheduleShareModal(
                    context,
                    taskId: widget.issue!.id,
                    taskTitle: widget.issue!.title,
                  ),
                  icon: Icon(Icons.share_rounded, color: palette.primary),
                ),
              if (canDelete)
                IconButton(
                  tooltip: context.tr('Xóa issue', 'Delete issue'),
                  onPressed: _delete,
                  icon: Icon(Icons.delete_outline_rounded,
                      color: palette.danger),
                ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          if (_error != null) ...[
            Text(context.tr(_error!.vi, _error!.en ?? context.errorText(_error!.vi)),
                style: TextStyle(color: palette.danger, fontSize: 12)),
            const SizedBox(height: 6),
          ],
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 12),
              children: [
                TextField(
                  controller: _titleCtrl,
                  decoration: InputDecoration(
                      labelText: context.tr('Tiêu đề *', 'Title *')),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: context.tr('Mô tả chi tiết', 'Description'),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _issueType,
                        decoration: InputDecoration(
                            labelText: context.tr('Loại', 'Type')),
                        items: [
                          const DropdownMenuItem(
                              value: 'TASK', child: Text('Task')),
                          const DropdownMenuItem(
                              value: 'STORY', child: Text('Story')),
                          const DropdownMenuItem(
                              value: 'BUG', child: Text('Bug')),
                          DropdownMenuItem(
                              value: 'MEETING',
                              child: Text(context.tr('Họp nhóm', 'Meeting'))),
                        ],
                        onChanged: (v) =>
                            setState(() => _issueType = v ?? 'TASK'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _boardStatus,
                        decoration: InputDecoration(
                            labelText:
                                context.tr('Cột Kanban', 'Kanban column')),
                        items: const [
                          DropdownMenuItem(
                              value: 'BACKLOG', child: Text('Backlog')),
                          DropdownMenuItem(value: 'TODO', child: Text('To Do')),
                          DropdownMenuItem(
                              value: 'IN_PROGRESS', child: Text('In Progress')),
                          DropdownMenuItem(
                              value: 'IN_REVIEW', child: Text('In Review')),
                          DropdownMenuItem(value: 'DONE', child: Text('Done')),
                        ],
                        onChanged: (v) =>
                            setState(() => _boardStatus = v ?? 'TODO'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _priority,
                        decoration: InputDecoration(
                            labelText: context.tr('Ưu tiên', 'Priority')),
                        items: [
                          DropdownMenuItem(
                              value: 'LOW',
                              child: Text(context.tr('Thấp', 'Low'))),
                          DropdownMenuItem(
                              value: 'MEDIUM',
                              child: Text(context.tr('Trung bình', 'Medium'))),
                          DropdownMenuItem(
                              value: 'HIGH',
                              child: Text(context.tr('Cao', 'High'))),
                          DropdownMenuItem(
                              value: 'URGENT',
                              child: Text(context.tr('Khẩn cấp', 'Urgent'))),
                        ],
                        onChanged: (v) =>
                            setState(() => _priority = v ?? 'MEDIUM'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _pointsCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Story Points (SP)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Builder(
                  builder: (ctx) {
                    final selectedMember = widget.workspace.members
                        .where((m) => m.userId == _assigneeId)
                        .firstOrNull;
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _showAssigneePickerDialog(palette),
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: ctx.tr('Người phụ trách', 'Assignee'),
                          suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
                          isDense: true,
                        ),
                        child: Row(
                          children: [
                            if (selectedMember != null) ...[
                              SmartAvatar(
                                imageUrl: selectedMember.avatarUrl,
                                name: selectedMember.fullName,
                                radius: 11,
                                backgroundColor: palette.primaryBg,
                                foregroundColor: palette.primary,
                                fontSize: 9.5,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  selectedMember.fullName,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: palette.textPrimary),
                                ),
                              ),
                            ] else ...[
                              CircleAvatar(
                                radius: 11,
                                backgroundColor: palette.textSecondary
                                    .withValues(alpha: 0.14),
                                child: Icon(Icons.person_outline_rounded,
                                    size: 13, color: palette.textSecondary),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  ctx.tr('Chưa phân công', 'Unassigned'),
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      TextStyle(color: palette.textSecondary),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                SmoothSwitchTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  title: Text(context.tr(
                    'Gắn lịch vào Thời khóa biểu nhóm',
                    'Add to team schedule',
                  )),
                  value: _hasSchedule,
                  activeColor: palette.primary,
                  onChanged: (val) => setState(() {
                    _hasSchedule = val;
                    _scheduleDate ??= DateTime.now();
                  }),
                ),
                if (_hasSchedule) ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: _scheduleDate ?? DateTime.now(),
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (d != null) setState(() => _scheduleDate = d);
                          },
                          child: Text(context.isEn
                              ? MaterialLocalizations.of(context).formatShortDate(
                                  _scheduleDate ?? DateTime.now())
                              : DateTimeUtils.formatDateDDMMYYYY(
                                  _scheduleDate ?? DateTime.now())),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        onPressed: () async {
                          final p = _startHm.split(':');
                          final t = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(
                              hour: int.tryParse(p[0]) ?? 9,
                              minute: int.tryParse(p[1]) ?? 0,
                            ),
                            builder: (c, child) => MediaQuery(
                              data: MediaQuery.of(c)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: child!,
                            ),
                          );
                          if (t != null) {
                            setState(() => _startHm =
                                '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
                          }
                        },
                        child: Text(_startHm),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        onPressed: () async {
                          final p = _endHm.split(':');
                          final t = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(
                              hour: int.tryParse(p[0]) ?? 10,
                              minute: int.tryParse(p[1]) ?? 0,
                            ),
                            builder: (c, child) => MediaQuery(
                              data: MediaQuery.of(c)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: child!,
                            ),
                          );
                          if (t != null) {
                            setState(() => _endHm =
                                '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
                          }
                        },
                        child: Text(_endHm),
                      ),
                    ],
                  ),
                  if (conflicts.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: palette.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: palette.warning.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        context.tr(
                          '⚠️ Trùng lịch với ${conflicts.length} công việc nhóm: ${conflicts.map((c) => c.issueKey).join(', ')}',
                          '⚠️ Conflicts with ${conflicts.length} team issue(s): ${conflicts.map((c) => c.issueKey).join(', ')}',
                        ),
                        style: TextStyle(
                            color: palette.warning,
                            fontSize: 12,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _dueDate ?? DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setState(() => _dueDate = d);
                        },
                        icon: const Icon(Icons.event_outlined, size: 16),
                        label: Text(_dueDate == null
                            ? context.tr(
                                'Chọn hạn chót (Due Date)', 'Set due date')
                            : context.tr(
                                'Hạn chót: ${DateTimeUtils.formatDateDDMMYYYY(_dueDate!)}',
                                'Due: ${MaterialLocalizations.of(context).formatShortDate(_dueDate!)}',
                              )),
                      ),
                    ),
                    if (_dueDate != null)
                      TextButton(
                        onPressed: () => setState(() => _dueDate = null),
                        child: Text(context.tr('Bỏ hạn', 'Clear'),
                            style: TextStyle(color: palette.danger)),
                      ),
                  ],
                ),

                // Checklist / Subtasks + AI Breakdown
                const Divider(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(
                          'Checklist bước con (${activeChecklist.isEmpty ? '0' : '$doneChecklist/${activeChecklist.length}'})',
                          'Checklist (${activeChecklist.isEmpty ? '0' : '$doneChecklist/${activeChecklist.length}'})',
                        ),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _generatingSubtasks ? null : _aiBreakdown,
                      icon: _generatingSubtasks
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: Text(context.tr('AI chia bước', 'AI Breakdown')),
                    ),
                  ],
                ),
                if (activeChecklist.isNotEmpty && _isEditing) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: activeChecklist.isEmpty
                          ? 0
                          : doneChecklist / activeChecklist.length,
                      minHeight: 5,
                      color: palette.primary,
                      backgroundColor:
                          palette.glassBorder.withValues(alpha: 0.4),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (_loadingSubtasks)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  ...activeChecklist.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final st = entry.value;
                    return Row(
                      children: [
                        if (_isEditing)
                          Checkbox(
                            value: st.isCompleted,
                            activeColor: palette.primary,
                            checkColor: palette.onPrimary,
                            onChanged: (_) => _toggleSubtask(st),
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.all(10),
                            child: Icon(Icons.circle_outlined, size: 16),
                          ),
                        Expanded(
                          child: Text(
                            st.title,
                            style: TextStyle(
                              color: st.isCompleted
                                  ? palette.textSecondary
                                  : palette.textPrimary,
                              decoration: st.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _deleteSubtask(st, idx),
                          icon: Icon(Icons.close_rounded,
                              size: 16, color: palette.danger),
                        ),
                      ],
                    );
                  }),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _subtaskCtrl,
                        decoration: InputDecoration(
                          hintText: context.tr(
                              'Thêm bước thực hiện...', 'Add a step...'),
                          isDense: true,
                        ),
                        onSubmitted: (_) => _addSubtask(),
                      ),
                    ),
                    IconButton(
                      onPressed: _addSubtask,
                      icon: Icon(Icons.add_circle_outline_rounded,
                          color: palette.primary),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _saving ? null : _save,
              child: Text(_isEditing
                  ? context.tr('Lưu thay đổi', 'Save changes')
                  : context.tr('Tạo Issue', 'Create Issue')),
            ),
          ),
        ],
      ),
    );
  }

  void _showAssigneePickerDialog(SmartTaskPalette palette) {
    final searchCtrl = TextEditingController();
    final scrollCtrl = ScrollController();

    showSmoothDialog<void>(
      context: context,
      builder: (dlgCtx) {
        return StatefulBuilder(
          builder: (ctx, setDlg) {
            final q = searchCtrl.text.trim();
            final filtered = q.isEmpty
                ? widget.workspace.members
                : widget.workspace.members
                    .where((m) => DateTimeUtils.matchesSearch(
                        '${m.fullName} ${m.email}', q))
                    .toList();

            return AlertDialog(
              backgroundColor: palette.bgTop,
              titlePadding: const EdgeInsets.fromLTRB(16, 14, 12, 6),
              contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      ctx.tr('Chọn người phụ trách', 'Select assignee'),
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(dlgCtx).pop(),
                    icon: Icon(Icons.close_rounded,
                        size: 20, color: palette.textSecondary),
                  ),
                ],
              ),
              content: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: searchCtrl,
                      autofocus: true,
                      onChanged: (_) => setDlg(() {}),
                      decoration: InputDecoration(
                        hintText: ctx.tr(
                            'Tìm tên thành viên...', 'Search member name...'),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        suffixIcon: q.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 16),
                                onPressed: () {
                                  searchCtrl.clear();
                                  setDlg(() {});
                                },
                              )
                            : null,
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Giới hạn chiều cao tối đa 5 dòng (~5 x 48px = 240px) kèm scrollbar
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 240),
                      child: Scrollbar(
                        controller: scrollCtrl,
                        thumbVisibility: true,
                        child: ListView(
                          controller: scrollCtrl,
                          shrinkWrap: true,
                          children: [
                            if (q.isEmpty)
                              ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                                selected: _assigneeId == null,
                                selectedTileColor:
                                    palette.primary.withValues(alpha: 0.14),
                                leading: CircleAvatar(
                                  radius: 13,
                                  backgroundColor: palette.textSecondary
                                      .withValues(alpha: 0.14),
                                  child: Icon(Icons.person_outline_rounded,
                                      size: 15, color: palette.textSecondary),
                                ),
                                title: Text(
                                  ctx.tr('Chưa phân công', 'Unassigned'),
                                  style: TextStyle(
                                      fontSize: 13.5,
                                      color: palette.textPrimary),
                                ),
                                trailing: _assigneeId == null
                                    ? Icon(Icons.check_rounded,
                                        size: 18, color: palette.primary)
                                    : null,
                                onTap: () {
                                  setState(() => _assigneeId = null);
                                  Navigator.of(dlgCtx).pop();
                                },
                              ),
                            if (filtered.isEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                child: Text(
                                  ctx.tr('Không tìm thấy thành viên khớp tên',
                                      'No matching members found'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      color: palette.textSecondary),
                                ),
                              )
                            else
                              ...filtered.map((m) {
                                final isSel = _assigneeId == m.userId;
                                return ListTile(
                                  dense: true,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10)),
                                  selected: isSel,
                                  selectedTileColor:
                                      palette.primary.withValues(alpha: 0.14),
                                  leading: SmartAvatar(
                                    imageUrl: m.avatarUrl,
                                    name: m.fullName,
                                    radius: 13,
                                    backgroundColor: palette.primaryBg,
                                    foregroundColor: palette.primary,
                                    fontSize: 10.5,
                                  ),
                                  title: Text(
                                    m.fullName,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: isSel
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isSel
                                          ? palette.primary
                                          : palette.textPrimary,
                                    ),
                                  ),
                                  trailing: isSel
                                      ? Icon(Icons.check_rounded,
                                          size: 18, color: palette.primary)
                                      : null,
                                  onTap: () {
                                    setState(() => _assigneeId = m.userId);
                                    Navigator.of(dlgCtx).pop();
                                  },
                                );
                              }),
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
      },
    ).whenComplete(() {
      disposeAfterDialogTransition([searchCtrl, scrollCtrl]);
    });
  }
}

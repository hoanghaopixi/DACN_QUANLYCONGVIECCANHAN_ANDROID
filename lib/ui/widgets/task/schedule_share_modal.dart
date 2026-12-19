import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../data/models/share_models.dart';
import '../../../data/services/schedule_share_service.dart';
import '../common/app_animations.dart';
import '../common/smart_network_image.dart';

Future<void> showScheduleShareModal(
  BuildContext context, {
  required int taskId,
  required String taskTitle,
  VoidCallback? onUpdated,
}) {
  return showSmoothBottomSheet(
    context: context,
    builder: (_) => _ScheduleShareSheet(
      taskId: taskId,
      taskTitle: taskTitle,
      onUpdated: onUpdated,
    ),
  );
}

class _ScheduleShareSheet extends StatefulWidget {
  final int taskId;
  final String taskTitle;
  final VoidCallback? onUpdated;

  const _ScheduleShareSheet({
    required this.taskId,
    required this.taskTitle,
    this.onUpdated,
  });

  @override
  State<_ScheduleShareSheet> createState() => _ScheduleShareSheetState();
}

class _ScheduleShareSheetState extends State<_ScheduleShareSheet> {
  final ScheduleShareService _service = ScheduleShareService();
  final _emailCtrl = TextEditingController();
  final _msgCtrl = TextEditingController();

  TaskShareDetails? _details;
  bool _loading = true;
  bool _busy = false;
  bool? _optimisticShareEnabled;
  int _shareSeq = 0;
  String Function(BuildContext)? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await _service.getTaskShareDetails(widget.taskId);
      if (mounted) {
        setState(() {
          _details = d;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e));
          _loading = false;
        });
      }
    }
  }

  Future<void> _invite() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      String message(BuildContext ctx) => ctx.tr(
        'Vui lòng nhập email người nhận trước khi gửi lời mời chia sẻ lịch.',
        'Please enter a recipient email before sending a schedule invitation.',
      );
      setState(() => _error = message);
      showValidationSnackBar(context, message(context));
      return;
    }
    if (!isValidEmailFormat(email)) {
      String message(BuildContext ctx) => ctx.tr(
        'Địa chỉ email người nhận không hợp lệ.',
        'Invalid recipient email address.',
      );
      setState(() => _error = message);
      showValidationSnackBar(context, message(context));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.inviteByEmail(
        widget.taskId,
        email: email,
        permission: 'VIEWER',
        message: _msgCtrl.text.trim(),
      );
      _emailCtrl.clear();
      _msgCtrl.clear();
      await _load();
      widget.onUpdated?.call();
    } catch (e) {
      if (mounted) setState(() => _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleShareLink(bool enabled,
      {bool regenerate = false}) async {
    final seq = ++_shareSeq;
    setState(() {
      if (!regenerate) {
        _optimisticShareEnabled = enabled;
      } else {
        _busy = true;
      }
      _error = null;
    });
    try {
      final updated = await _service.configureShareLink(
        widget.taskId,
        enabled: enabled,
        permission: 'VIEWER',
        regenerate: regenerate,
      );
      if (mounted && seq == _shareSeq) {
        setState(() {
          _details = updated;
          _optimisticShareEnabled = null;
        });
      }
      widget.onUpdated?.call();
    } catch (e) {
      if (mounted && seq == _shareSeq) {
        final msg = ApiErrorParser.parse(e);
        setState(() {
          _optimisticShareEnabled = null;
          _error = (ctx) => ctx.errorText(msg);
        });
        showValidationSnackBar(context, context.errorText(msg));
      }
    } finally {
      if (mounted && regenerate) setState(() => _busy = false);
    }
  }

  Future<void> _removeParticipant(int shareId) async {
    setState(() => _busy = true);
    try {
      await _service.removeParticipant(widget.taskId, shareId);
      await _load();
      widget.onUpdated?.call();
    } catch (e) {
      if (mounted) setState(() => _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leaveSharedTask() async {
    setState(() => _busy = true);
    try {
      await _service.leaveSharedTask(widget.taskId);
      widget.onUpdated?.call();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = (ctx) => ctx.errorText(ApiErrorParser.parse(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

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
                      context.tr('Chia sẻ lịch trình', 'Share schedule'),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.taskTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(color: palette.textSecondary, fontSize: 12),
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
                  icon: Icon(Icons.close_rounded,
                      size: 20, color: palette.textSecondary),
                ),
              ),
            ],
          ),
          SmoothExpandable(
            expanded: _error != null,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error?.call(context) ?? '',
                  style: TextStyle(color: palette.danger, fontSize: 12)),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _details == null
                    ? const SizedBox.shrink()
                    : ListView(
                        padding: const EdgeInsets.only(top: 10),
                        children: [
                          if (_details!.canManage) ...[
                            Text(
                              context.tr('Mời qua Email', 'Invite via Email'),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: InputDecoration(
                                labelText: context.tr(
                                    'Email người nhận', 'Recipient email'),
                                prefixIcon:
                                    const Icon(Icons.email_outlined, size: 18),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _msgCtrl,
                              decoration: InputDecoration(
                                labelText: context.tr(
                                    'Lời nhắn (tùy chọn)',
                                    'Message (optional)'),
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              context.tr(
                                'Người nhận chỉ có thể xem và lưu vào lịch cá nhân của họ.',
                                'Recipients can only view and save this schedule to their calendar.',
                              ),
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _busy ? null : _invite,
                                icon: const Icon(Icons.send_rounded, size: 16),
                                label: Text(context.tr(
                                    'Gửi lời mời', 'Send invitation')),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: palette.bgMid.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: palette.glassBorder),
                              ),
                              child: Builder(
                                builder: (context) {
                                  final hasShareCode =
                                      _details!.shareCode != null &&
                                          _details!.shareCode!.isNotEmpty;
                                  final shareEnabled =
                                      _optimisticShareEnabled ?? hasShareCode;
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(Icons.link_rounded,
                                              size: 18, color: palette.primary),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              context.tr('Mã chia sẻ công khai',
                                                  'Public share code'),
                                              style: TextStyle(
                                                color: palette.textPrimary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          SmoothSwitch(
                                            value: shareEnabled,
                                            activeColor: palette.primary,
                                            onChanged: (val) =>
                                                _toggleShareLink(val),
                                          ),
                                        ],
                                      ),
                                      SmoothExpandable(
                                        expanded: shareEnabled && hasShareCode,
                                        child: Padding(
                                          padding:
                                              const EdgeInsets.only(top: 8),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 10,
                                                      vertical: 8),
                                                  decoration: BoxDecoration(
                                                    color: palette.glassSurface,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                    border: Border.all(
                                                        color: palette
                                                            .glassBorder),
                                                  ),
                                                  child: Text(
                                                    _details!.shareCode ?? '',
                                                    style: TextStyle(
                                                      color:
                                                          palette.textPrimary,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      letterSpacing: 0.6,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: context.tr(
                                                    'Sao chép mã', 'Copy code'),
                                                onPressed: !hasShareCode
                                                    ? null
                                                    : () {
                                                        Clipboard.setData(
                                                            ClipboardData(
                                                                text: _details!
                                                                    .shareCode!));
                                                        ScaffoldMessenger.of(
                                                                context)
                                                            .showSnackBar(
                                                          SnackBar(
                                                            content: Text(
                                                              context.tr(
                                                                'Đã sao chép mã chia sẻ',
                                                                'Share code copied',
                                                              ),
                                                            ),
                                                          ),
                                                        );
                                                      },
                                                icon: const Icon(
                                                    Icons.copy_rounded),
                                              ),
                                              IconButton(
                                                tooltip: context.tr(
                                                    'Tạo mã mới',
                                                    'Regenerate code'),
                                                onPressed: _busy
                                                    ? null
                                                    : () => _toggleShareLink(
                                                        true,
                                                        regenerate: true),
                                                icon: const Icon(
                                                    Icons.autorenew_rounded),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (_details!.participants.isNotEmpty) ...[
                            Text(
                              context.tr(
                                'Đã chia sẻ với (${_details!.participants.length})',
                                'Shared with (${_details!.participants.length})',
                              ),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ..._details!.participants.map((p) {
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: SmartAvatar(
                                  imageUrl: p.avatarUrl,
                                  name: p.fullName,
                                  radius: 20,
                                  backgroundColor: palette.bgMid,
                                  foregroundColor: palette.textPrimary,
                                ),
                                title: Text(p.fullName,
                                    style: TextStyle(color: palette.textPrimary)),
                                subtitle: Text(
                                  '${p.email ?? ''} • ${p.status == 'ACCEPTED' ? context.tr('Đã lưu vào lịch', 'Saved to calendar') : p.status == 'PENDING' ? context.tr('Đang chờ', 'Pending') : context.tr('Từ chối', 'Declined')}',
                                  style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 11.5),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Chip(
                                      label: Text(
                                        context.tr('Chỉ xem', 'View only'),
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ),
                                    if (_details!.canManage)
                                      IconButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _removeParticipant(
                                                p.shareId),
                                        icon: Icon(Icons.close_rounded,
                                            color: palette.danger, size: 18),
                                      ),
                                  ],
                                ),
                              );
                            }),
                          ],
                          if (!_details!.canManage) ...[
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: palette.danger,
                              ),
                              onPressed: _busy ? null : _leaveSharedTask,
                              icon: const Icon(Icons.exit_to_app_rounded),
                              label: Text(context.tr(
                                'Rời khỏi lịch trình được chia sẻ',
                                'Leave shared schedule',
                              )),
                            ),
                          ],
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../data/models/share_models.dart';
import '../../../data/services/schedule_share_service.dart';
import '../../../providers/notification_provider.dart';
import '../../../providers/task_provider.dart';
import '../common/app_animations.dart';
import '../common/smart_network_image.dart';

Future<void> showScheduleInvitationsModal(BuildContext context) {
  return showSmoothBottomSheet(
    context: context,
    builder: (_) => const _ScheduleInvitationsSheet(),
  );
}

class _ScheduleInvitationsSheet extends StatefulWidget {
  const _ScheduleInvitationsSheet();

  @override
  State<_ScheduleInvitationsSheet> createState() =>
      _ScheduleInvitationsSheetState();
}

class _ScheduleInvitationsSheetState extends State<_ScheduleInvitationsSheet> {
  final ScheduleShareService _shareService = ScheduleShareService();
  final _codeCtrl = TextEditingController();
  ScheduleShareLinkPreview? _preview;
  bool _busyCode = false;
  String Function(BuildContext)? _codeError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<NotificationProvider>().fetchInvitations();
    });
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _lookupCode() async {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      String message(BuildContext ctx) => ctx.tr(
        'Vui lòng nhập mã chia sẻ hoặc dán đường dẫn lịch trước khi kiểm tra.',
        'Please enter a share code or paste a schedule link before checking.',
      );
      setState(() => _codeError = message);
      showValidationSnackBar(context, message(context));
      return;
    }
    setState(() {
      _busyCode = true;
      _codeError = null;
      _preview = null;
    });
    try {
      final p = await _shareService.previewShareLink(code);
      if (mounted) setState(() => _preview = p);
    } catch (e) {
      if (mounted) setState(() => _codeError = (ctx) => ctx.errorText(ApiErrorParser.parse(e)));
    } finally {
      if (mounted) setState(() => _busyCode = false);
    }
  }

  Future<void> _joinByCode() async {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      String message(BuildContext ctx) => ctx.tr(
        'Vui lòng nhập mã chia sẻ hoặc dán đường dẫn lịch trước khi tham gia.',
        'Please enter a share code or paste a schedule link before joining.',
      );
      setState(() => _codeError = message);
      showValidationSnackBar(context, message(context));
      return;
    }
    final tp = context.read<TaskProvider>();
    final np = context.read<NotificationProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busyCode = true;
      _codeError = null;
    });
    try {
      await _shareService.joinByShareLink(code);
      await tp.fetchAllData(silent: true);
      await np.fetchInvitations();
      if (mounted) {
        setState(() {
          _preview = null;
          _codeCtrl.clear();
        });
        messenger.showSnackBar(
          SnackBar(content: Text(context.tr(
             'Đã tham gia lịch trình thành công!',
             'Joined schedule successfully!',
           ))),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _codeError = (ctx) => ctx.errorText(ApiErrorParser.parse(e)));
    } finally {
      if (mounted) setState(() => _busyCode = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final np = context.watch<NotificationProvider>();
    final tp = context.read<TaskProvider>();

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
                child: Text(
                  context.tr('Lời mời lịch trình', 'Schedule invitations'),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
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
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: TextField(
                    controller: _codeCtrl,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      hintText: context.tr(
                        'Nhập mã chia sẻ (VD: SCH-ABC123)',
                        'Enter share code (e.g. SCH-ABC123)',
                      ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      prefixIcon: const Icon(Icons.qr_code_rounded, size: 18),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 42,
                child: FilledButton(
                  onPressed: _busyCode ? null : _lookupCode,
                  child: Text(context.tr('Kiểm tra', 'Check')),
                ),
              ),
            ],
          ),
          SmoothExpandable(
            expanded: _codeError != null,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_codeError?.call(context) ?? '',
                  style: TextStyle(color: palette.danger, fontSize: 12)),
            ),
          ),
          SmoothExpandable(
            expanded: _preview != null,
            child: _preview == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: palette.primaryBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: palette.primary.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              SmartAvatar(
                                imageUrl: _preview!.ownerAvatarUrl,
                                name: _preview!.ownerName,
                                radius: 16,
                                backgroundColor: palette.primaryBg,
                                foregroundColor: palette.primary,
                                fontSize: 12,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(_preview!.taskTitle,
                                        style: TextStyle(
                                            color: palette.textPrimary,
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 2),
                                    Text(
                                      context.tr(
                                        'Chủ sở hữu: ${_preview!.ownerName} • Quyền: ${_preview!.shareLinkPermission == 'EDITOR' ? 'Chỉnh sửa' : 'Chỉ xem'}',
                                        'Owner: ${_preview!.ownerName} • Access: ${_preview!.shareLinkPermission == 'EDITOR' ? 'Editor' : 'View only'}',
                                      ),
                                      style: TextStyle(
                                          color: palette.textSecondary,
                                          fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (_preview!.alreadyJoined || _preview!.isOwner)
                            Text(
                              context.tr(
                                'Bạn đã tham gia lịch trình này.',
                                'You have already joined this schedule.',
                              ),
                              style: TextStyle(
                                  color: palette.primary, fontSize: 12),
                            )
                          else
                            SizedBox(
                              height: 40,
                              child: FilledButton(
                                onPressed: _busyCode ? null : _joinByCode,
                                child: Text(context.tr(
                                    'Tham gia lịch trình', 'Join schedule')),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          Text(
            context.tr('Lời mời gửi đến bạn', 'Invitations for you'),
            style: TextStyle(
              color: palette.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: np.isLoadingInvitations
                ? const Center(child: CircularProgressIndicator())
                : np.invitations.isEmpty
                    ? Center(
                        child: Text(
                          context.tr(
                            'Chưa có lời mời lịch trình nào.',
                            'No schedule invitations yet.',
                          ),
                          style: TextStyle(color: palette.textSecondary),
                        ),
                      )
                    : ListView.separated(
                        itemCount: np.invitations.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final inv = np.invitations[i];
                          final isPending = inv.status == 'PENDING';
                          return Container(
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
                                    Expanded(
                                      child: Text(
                                        inv.taskTitle,
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    Chip(
                                      label: Text(
                                        inv.status == 'ACCEPTED'
                                            ? context.tr(
                                                'Đã tham gia', 'Joined')
                                            : inv.status == 'DECLINED'
                                                ? context.tr(
                                                    'Đã từ chối', 'Declined')
                                                : context.tr(
                                                    'Chờ phản hồi', 'Pending'),
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    SmartAvatar(
                                      imageUrl: inv.inviterAvatarUrl,
                                      name: inv.inviterName,
                                      radius: 13,
                                      backgroundColor: palette.primaryBg,
                                      foregroundColor: palette.primary,
                                      fontSize: 10.5,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        context.tr(
                                          'Từ: ${inv.inviterName} (${inv.inviterEmail ?? ''})',
                                          'From: ${inv.inviterName} (${inv.inviterEmail ?? ''})',
                                        ),
                                        style: TextStyle(
                                            color: palette.textSecondary,
                                            fontSize: 12),
                                      ),
                                    ),
                                  ],
                                ),
                                if (inv.startTime != null)
                                  Text(
                                    context.tr(
                                      'Thời gian: ${DateTimeUtils.formatIsoToDisplayDate(inv.startTime)} ${DateTimeUtils.extractHHmm(inv.startTime)}',
                                      'Time: ${DateTimeUtils.formatIsoToDisplayDate(inv.startTime, isEnglish: true)} ${DateTimeUtils.extractHHmm(inv.startTime)}',
                                    ),
                                    style: TextStyle(
                                        color: palette.textSecondary,
                                        fontSize: 12),
                                  ),
                                if (inv.message != null &&
                                    inv.message!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text('"${inv.message}"',
                                        style: TextStyle(
                                            color: palette.textPrimary,
                                            fontStyle: FontStyle.italic,
                                            fontSize: 12)),
                                  ),
                                if (isPending) ...[
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () async {
                                            await np.declineInvitation(
                                                inv.shareId);
                                          },
                                          child: Text(
                                              context.tr('Từ chối', 'Decline')),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: FilledButton(
                                          onPressed: () async {
                                            await np.acceptInvitation(
                                                inv.shareId);
                                            await tp.fetchAllData(silent: true);
                                          },
                                          child: Text(
                                              context.tr('Chấp nhận', 'Accept')),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/task_rules.dart';
import '../../../data/models/team_models.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/team_provider.dart';
import '../common/app_animations.dart';
import '../common/smart_network_image.dart';

Future<void> showTeamSettingsModal(
  BuildContext context, {
  required TeamWorkspaceSummary workspace,
}) {
  return showSmoothBottomSheet(
    context: context,
    builder: (_) => _TeamSettingsSheet(workspaceId: workspace.id),
  );
}

class _TeamSettingsSheet extends StatefulWidget {
  final int workspaceId;
  const _TeamSettingsSheet({required this.workspaceId});

  @override
  State<_TeamSettingsSheet> createState() => _TeamSettingsSheetState();
}

class _TeamSettingsSheetState extends State<_TeamSettingsSheet> {
  final _emailCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _keyCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _inviteRole = 'MEMBER';
  bool _busy = false;
  bool? _optimisticInviteEnabled;
  int _inviteSeq = 0;
  ({String vi, String? en})? _error;

  @override
  void initState() {
    super.initState();
    final tp = context.read<TeamProvider>();
    final ws = tp.findWorkspaceById(widget.workspaceId);
    if (ws != null) {
      _nameCtrl.text = ws.name;
      _keyCtrl.text = ws.projectKey;
      _descCtrl.text = ws.description ?? '';
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _nameCtrl.dispose();
    _keyCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TeamProvider>();
    final auth = context.watch<AuthProvider>();
    final ws = tp.findWorkspaceById(widget.workspaceId);
    if (ws == null) {
      final route = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            route?.isCurrent == true &&
            tp.findWorkspaceById(widget.workspaceId) == null) {
          Navigator.of(context).pop();
        }
      });
      return const SizedBox.shrink();
    }
    final canAdmin = ws.myRole == 'OWNER' || ws.myRole == 'ADMIN';
    final isOwner = ws.myRole == 'OWNER';
    final currentEmail = (auth.userEmail ?? '').trim().toLowerCase();
    TeamMemberInfo? myMember;
    for (final m in ws.members) {
      if (m.email.trim().toLowerCase() == currentEmail) {
        myMember = m;
        break;
      }
    }

    final media = MediaQuery.of(context);
    final bottomInset = media.padding.bottom;

    return Container(
      margin: EdgeInsets.only(bottom: media.viewInsets.bottom),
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
                  context.tr(
                    'Cài đặt nhóm (${ws.projectKey})',
                    'Team settings (${ws.projectKey})',
                  ),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          if (_error != null) ...[
            Text(
              context.tr(
                _error!.vi,
                _error!.en ?? context.errorText(_error!.vi),
              ),
              style: TextStyle(color: palette.danger, fontSize: 12),
            ),
            const SizedBox(height: 6),
          ],
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 10),
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.glassSurface.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: palette.glassBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        ws.aiAllowed
                            ? Icons.verified_user_outlined
                            : Icons.gpp_bad_outlined,
                        size: 20,
                        color: ws.aiAllowed ? palette.success : palette.danger,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr(
                                'Quyền truy cập Trợ lý AI',
                                'AI Assistant Access',
                              ),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              ws.aiAllowed
                                  ? context.tr(
                                      'AI được phép đọc công việc và hỗ trợ nhóm này.',
                                      'AI is allowed to assist with this team workspace.',
                                    )
                                  : context.tr(
                                      'AI đang bị khóa đối với không gian nhóm này.',
                                      'AI access is locked for this team workspace.',
                                    ),
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        value: ws.aiAllowed,
                        onChanged: !canAdmin
                            ? null
                            : (val) async {
                                try {
                                  await context
                                      .read<TeamProvider>()
                                      .updateAiPermission(ws.id, val);
                                } catch (e) {
                                  if (mounted) {
                                    setState(
                                      () => _error = (
                                        vi: ApiErrorParser.parse(e),
                                        en: null,
                                      ),
                                    );
                                  }
                                }
                              },
                      ),
                    ],
                  ),
                ),
                if (canAdmin) ...[
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _nameCtrl,
                          maxLength: 100,
                          decoration: InputDecoration(
                            labelText: context.tr(
                              'Tên dự án / nhóm *',
                              'Project / team name *',
                            ),
                            counterText: '',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _keyCtrl,
                          maxLength: 8,
                          textCapitalization: TextCapitalization.characters,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[A-Za-z0-9]'),
                            ),
                          ],
                          decoration: InputDecoration(
                            labelText: context.tr('Mã dự án', 'Project key'),
                            counterText: '',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _descCtrl,
                    maxLength: 500,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: context.tr(
                        'Mô tả mục tiêu dự án',
                        'Project goal description',
                      ),
                      counterText: '',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () async {
                              final nameErr =
                                  validateCategoryOrWorkspaceNameRule(
                                    _nameCtrl.text,
                                    label: 'Tên dự án / nhóm',
                                  );
                              if (nameErr != null) {
                                final msg = (
                                  vi: nameErr,
                                  en: _nameCtrl.text.trim().isEmpty
                                      ? 'Project / team name is required.'
                                      : 'Project / team name cannot exceed 100 characters.',
                                );
                                setState(() => _error = msg);
                                showValidationSnackBar(
                                  context,
                                  context.tr(msg.vi, msg.en),
                                );
                                return;
                              }
                              final rawKey = _keyCtrl.text.trim().toUpperCase();
                              if (rawKey.isNotEmpty && rawKey.length < 2) {
                                final msg = (
                                  vi: 'Mã dự án cần tối thiểu 2 ký tự chữ hoặc số.',
                                  en: 'Project key must be at least 2 alphanumeric characters.',
                                );
                                setState(() => _error = msg);
                                showValidationSnackBar(
                                  context,
                                  context.tr(msg.vi, msg.en),
                                );
                                return;
                              }
                              if (_descCtrl.text.trim().length > 500) {
                                final msg = (
                                  vi: 'Mô tả nhóm không được vượt quá 500 ký tự.',
                                  en: 'Team description cannot exceed 500 characters.',
                                );
                                setState(() => _error = msg);
                                showValidationSnackBar(
                                  context,
                                  context.tr(msg.vi, msg.en),
                                );
                                return;
                              }
                              setState(() {
                                _busy = true;
                                _error = null;
                              });
                              try {
                                await tp.updateTeamWorkspace(
                                  ws.id,
                                  name: _nameCtrl.text.trim(),
                                  projectKey: rawKey.isEmpty ? null : rawKey,
                                  description: _descCtrl.text.trim(),
                                );
                                if (context.mounted) {
                                  showValidationSnackBar(
                                    context,
                                    context.tr(
                                      'Đã lưu thông tin dự án nhóm!',
                                      'Team project info saved!',
                                    ),
                                    isError: false,
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(
                                    () => _error = (
                                      vi: ApiErrorParser.parse(e),
                                      en: null,
                                    ),
                                  );
                                }
                              } finally {
                                if (mounted) setState(() => _busy = false);
                              }
                            },
                      icon: const Icon(Icons.save_outlined, size: 16),
                      label: Text(
                        context.tr('Lưu thông tin nhóm', 'Save team info'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.bgMid.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.glassBorder),
                    ),
                    child: Builder(
                      builder: (context) {
                        final hasCode =
                            ws.inviteCode != null && ws.inviteCode!.isNotEmpty;
                        final inviteEnabled =
                            _optimisticInviteEnabled ?? hasCode;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.link_rounded,
                                  color: palette.primary,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    context.tr(
                                      'Mã mời tham gia nhóm',
                                      'Team invite code',
                                    ),
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                SmoothSwitch(
                                  value: inviteEnabled,
                                  activeColor: palette.primary,
                                  onChanged: (val) async {
                                    final seq = ++_inviteSeq;
                                    setState(() {
                                      _optimisticInviteEnabled = val;
                                      _error = null;
                                    });
                                    try {
                                      await tp.configureInviteLink(
                                        ws.id,
                                        enabled: val,
                                      );
                                      if (mounted && seq == _inviteSeq) {
                                        setState(
                                          () => _optimisticInviteEnabled = null,
                                        );
                                      }
                                    } catch (e) {
                                      if (mounted && seq == _inviteSeq) {
                                        final msg = ApiErrorParser.parse(e);
                                        setState(() {
                                          _optimisticInviteEnabled = null;
                                          _error = (vi: msg, en: null);
                                        });
                                        if (context.mounted) {
                                          showValidationSnackBar(
                                            context,
                                            context.errorText(msg),
                                          );
                                        }
                                      }
                                    }
                                  },
                                ),
                              ],
                            ),
                            SmoothExpandable(
                              expanded: inviteEnabled && hasCode,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        ws.inviteCode ?? '',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.copy_rounded),
                                      onPressed: !hasCode
                                          ? null
                                          : () {
                                              Clipboard.setData(
                                                ClipboardData(
                                                  text: ws.inviteCode!,
                                                ),
                                              );
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        context.tr(
                                                          'Đã sao chép mã mời',
                                                          'Invite code copied',
                                                        ),
                                                      ),
                                                    ),
                                                  );
                                            },
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.autorenew_rounded),
                                      onPressed: _busy
                                          ? null
                                          : () async {
                                              setState(() {
                                                _busy = true;
                                                _error = null;
                                              });
                                              try {
                                                await tp.configureInviteLink(
                                                  ws.id,
                                                  enabled: true,
                                                  regenerate: true,
                                                );
                                              } catch (e) {
                                                if (mounted) {
                                                  setState(
                                                    () => _error = (
                                                      vi: ApiErrorParser.parse(
                                                        e,
                                                      ),
                                                      en: null,
                                                    ),
                                                  );
                                                }
                                              } finally {
                                                if (mounted) {
                                                  setState(() => _busy = false);
                                                }
                                              }
                                            },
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
                  const SizedBox(height: 14),
                  Text(
                    context.tr(
                      'Mời thành viên qua Email',
                      'Invite member by email',
                    ),
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 42,
                          child: TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: InputDecoration(
                              hintText: 'email@example.com',
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        height: 42,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: palette.glassSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: palette.glassBorder),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _inviteRole,
                            isDense: true,
                            borderRadius: BorderRadius.circular(12),
                            dropdownColor: palette.glassSurface,
                            iconEnabledColor: palette.textSecondary,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                            items: [
                              DropdownMenuItem(
                                value: 'MEMBER',
                                child: Text(context.tr('Thành viên', 'Member')),
                              ),
                              DropdownMenuItem(
                                value: 'ADMIN',
                                child: Text(context.tr('Phó nhóm', 'Admin')),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _inviteRole = v);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () async {
                              final email = _emailCtrl.text.trim();
                              if (email.isEmpty) {
                                final msg = (
                                  vi: 'Vui lòng nhập email thành viên cần mời.',
                                  en: 'Please enter the member email to invite.',
                                );
                                setState(() => _error = msg);
                                showValidationSnackBar(
                                  context,
                                  context.tr(msg.vi, msg.en),
                                );
                                return;
                              }
                              if (!isValidEmailFormat(email)) {
                                final msg = (
                                  vi: 'Địa chỉ email thành viên không hợp lệ.',
                                  en: 'Invalid member email address.',
                                );
                                setState(() => _error = msg);
                                showValidationSnackBar(
                                  context,
                                  context.tr(msg.vi, msg.en),
                                );
                                return;
                              }
                              setState(() {
                                _busy = true;
                                _error = null;
                              });
                              try {
                                await tp.inviteMember(
                                  ws.id,
                                  email,
                                  _inviteRole,
                                );
                                _emailCtrl.clear();
                              } catch (e) {
                                if (mounted) {
                                  setState(() {
                                    _error = (
                                      vi: ApiErrorParser.parse(e),
                                      en: null,
                                    );
                                  });
                                }
                              } finally {
                                if (mounted) setState(() => _busy = false);
                              }
                            },
                      icon: const Icon(
                        Icons.person_add_alt_1_rounded,
                        size: 16,
                      ),
                      label: Text(
                        context.tr('Mời thành viên', 'Invite member'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Text(
                  context.tr(
                    'Thành viên (${ws.members.length})',
                    'Members (${ws.members.length})',
                  ),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                ...ws.members.map(
                  (m) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SmartAvatar(
                      imageUrl: m.avatarUrl,
                      name: m.fullName,
                      radius: 20,
                      backgroundColor: palette.primaryBg,
                      foregroundColor: palette.primary,
                    ),
                    title: Text(
                      m.fullName,
                      style: TextStyle(color: palette.textPrimary),
                    ),
                    subtitle: Text(
                      '${m.email} • ${context.isEn ? switch (m.role) {
                              'OWNER' => 'Team Leader',
                              'ADMIN' => 'Vice Leader',
                              'MEMBER' => 'Member',
                              _ => m.role,
                            } : m.role}',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: canAdmin && m.role != 'OWNER'
                        ? PopupMenuButton<String>(
                            onSelected: (action) async {
                              setState(() {
                                _busy = true;
                                _error = null;
                              });
                              try {
                                if (action == 'REMOVE') {
                                  await tp.removeMember(ws.id, m.userId);
                                } else if (action == 'TRANSFER') {
                                  await tp.transferOwnership(ws.id, m.userId);
                                } else {
                                  await tp.updateMemberRole(
                                    ws.id,
                                    m.userId,
                                    action,
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(() {
                                    _error = (
                                      vi: ApiErrorParser.parse(e),
                                      en: null,
                                    );
                                  });
                                }
                              } finally {
                                if (mounted) setState(() => _busy = false);
                              }
                            },
                            itemBuilder: (_) => [
                              if (m.role != 'ADMIN')
                                PopupMenuItem(
                                  value: 'ADMIN',
                                  child: Text(
                                    context.tr('Đặt làm Admin', 'Make Admin'),
                                  ),
                                ),
                              if (m.role != 'MEMBER')
                                PopupMenuItem(
                                  value: 'MEMBER',
                                  child: Text(
                                    context.tr('Đặt làm Member', 'Make Member'),
                                  ),
                                ),
                              if (isOwner)
                                PopupMenuItem(
                                  value: 'TRANSFER',
                                  child: Text(
                                    context.tr(
                                      'Chuyển quyền Owner',
                                      'Transfer ownership',
                                    ),
                                  ),
                                ),
                              PopupMenuItem(
                                value: 'REMOVE',
                                child: Text(
                                  context.tr(
                                    'Xóa khỏi nhóm',
                                    'Remove from team',
                                  ),
                                  style: TextStyle(color: palette.danger),
                                ),
                              ),
                            ],
                          )
                        : null,
                  ),
                ),
                if (myMember != null) ...[
                  const Divider(height: 24),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.danger,
                      side: BorderSide(
                        color: palette.danger.withValues(alpha: 0.45),
                      ),
                    ),
                    onPressed: _busy
                        ? null
                        : () async {
                            final nav = Navigator.of(context);
                            final targetId = myMember!.userId;
                            final isSoleMember =
                                isOwner && ws.members.length <= 1;
                            final ok = await showSmoothDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(
                                  ctx.tr('Rời khỏi nhóm', 'Leave team'),
                                ),
                                content: Text(
                                  isSoleMember
                                      ? ctx.tr(
                                          'Bạn là thành viên duy nhất trong "${ws.name}". Rời nhóm sẽ xóa vĩnh viễn không gian nhóm này.',
                                          'You are the only member of "${ws.name}". Leaving will delete this team workspace.',
                                        )
                                      : isOwner
                                      ? ctx.tr(
                                          'Bạn có chắc muốn rời khỏi "${ws.name}"? Quyền Trưởng nhóm sẽ tự động chuyển cho thành viên kế tiếp và công việc đang giao cho bạn sẽ về Backlog.',
                                          'Leave "${ws.name}"? Ownership transfers to the next member and your assigned unfinished tasks move to Backlog.',
                                        )
                                      : ctx.tr(
                                          'Bạn có chắc muốn rời khỏi nhóm "${ws.name}"? Toàn bộ công việc đang giao cho bạn sẽ tự động chuyển về Backlog và bỏ phân công.',
                                          'Leave "${ws.name}"? All unfinished tasks assigned to you will be unassigned and moved to Backlog.',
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
                                    child: Text(
                                      isSoleMember
                                          ? ctx.tr(
                                              'Rời & xóa nhóm',
                                              'Leave & delete',
                                            )
                                          : ctx.tr('Rời nhóm', 'Leave team'),
                                    ),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true &&
                                mounted &&
                                tp.findWorkspaceById(widget.workspaceId) !=
                                    null) {
                              try {
                                await tp.removeMember(ws.id, targetId);
                                if (context.mounted &&
                                    ModalRoute.of(context)?.isCurrent == true) {
                                  nav.pop();
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(
                                    () => _error = (
                                      vi: ApiErrorParser.parse(e),
                                      en: null,
                                    ),
                                  );
                                }
                              }
                            }
                          },
                    icon: const Icon(Icons.logout_rounded),
                    label: Text(context.tr('Rời nhóm', 'Leave team')),
                  ),
                ],
                if (isOwner) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.danger,
                      side: BorderSide(
                        color: palette.danger.withValues(alpha: 0.45),
                      ),
                    ),
                    onPressed: _busy
                        ? null
                        : () async {
                            final nav = Navigator.of(context);
                            final ok = await showSmoothDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(
                                  ctx.tr('Xóa nhóm làm việc', 'Delete team'),
                                ),
                                content: Text(
                                  ctx.tr(
                                    'Xóa nhóm "${ws.name}" sẽ xóa toàn bộ issue bên trong. Bạn chắc chắn chứ?',
                                    'Deleting team "${ws.name}" will delete all its issues. Are you sure?',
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
                            if (ok == true &&
                                mounted &&
                                tp.findWorkspaceById(widget.workspaceId) !=
                                    null) {
                              try {
                                await tp.deleteTeamWorkspace(ws.id);
                                if (context.mounted &&
                                    ModalRoute.of(context)?.isCurrent == true) {
                                  nav.pop();
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(
                                    () => _error = (
                                      vi: ApiErrorParser.parse(e),
                                      en: null,
                                    ),
                                  );
                                }
                              }
                            }
                          },
                    icon: const Icon(Icons.delete_forever_rounded),
                    label: Text(
                      context.tr('Xóa nhóm làm việc này', 'Delete this team'),
                    ),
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

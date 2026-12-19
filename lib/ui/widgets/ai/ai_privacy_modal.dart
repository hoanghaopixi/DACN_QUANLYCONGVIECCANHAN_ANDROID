import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../providers/task_provider.dart';
import '../../../providers/team_provider.dart';
import '../common/app_animations.dart';

Future<void> showAiPrivacyModal(BuildContext context) {
  return showSmoothBottomSheet(
    context: context,
    builder: (_) => const _AiPrivacySheet(),
  );
}

Future<void> showTeamAiPrivacyModal(BuildContext context) {
  return showSmoothBottomSheet(
    context: context,
    builder: (_) => const _TeamAiPrivacySheet(),
  );
}

class _AiPrivacySheet extends StatefulWidget {
  const _AiPrivacySheet();

  @override
  State<_AiPrivacySheet> createState() => _AiPrivacySheetState();
}

class _AiPrivacySheetState extends State<_AiPrivacySheet> {
  bool _batchBusy = false;
  ({String vi, String? en})? _statusMsg;
  bool _isErrorMsg = false;

  Future<void> _toggleOne(int wsId, bool allowed) async {
    if (_statusMsg != null) {
      setState(() => _statusMsg = null);
    }
    try {
      await context.read<TaskProvider>().setWorkspaceAiPermission(
        wsId,
        allowed,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isErrorMsg = true;
          _statusMsg = (vi: ApiErrorParser.parse(e), en: null);
        });
      }
    }
  }

  Future<void> _allowAll() async {
    final tp = context.read<TaskProvider>();
    final ids = tp.workspaces
        .where((w) => w.id != null)
        .map((w) => w.id!)
        .toList();
    setState(() {
      _batchBusy = true;
      _isErrorMsg = false;
      _statusMsg = null;
    });
    try {
      await tp.setWorkspaceAiPermissionsBatch(ids);
      if (mounted) {
        setState(() {
          _isErrorMsg = false;
          _statusMsg = (
            vi: 'Đã cấp quyền AI cho toàn bộ không gian.',
            en: 'Granted AI access for all workspaces.',
          );
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isErrorMsg = true;
          _statusMsg = (vi: ApiErrorParser.parse(e), en: null);
        });
      }
    } finally {
      if (mounted) setState(() => _batchBusy = false);
    }
  }

  Future<void> _lockAllExceptCurrent() async {
    final tp = context.read<TaskProvider>();
    final current = tp.selectedWorkspaceId;
    final ids = current != null ? [current] : <int>[];
    setState(() {
      _batchBusy = true;
      _isErrorMsg = false;
      _statusMsg = null;
    });
    try {
      await tp.setWorkspaceAiPermissionsBatch(ids);
      if (mounted) {
        setState(() {
          _isErrorMsg = false;
          _statusMsg = current != null
              ? (
                  vi: 'Chỉ giữ quyền AI cho không gian hiện tại.',
                  en: 'Kept AI access only for the current workspace.',
                )
              : (
                  vi: 'Đã khóa quyền AI trên toàn bộ không gian.',
                  en: 'Locked AI access across all workspaces.',
                );
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isErrorMsg = true;
          _statusMsg = (vi: ApiErrorParser.parse(e), en: null);
        });
      }
    } finally {
      if (mounted) setState(() => _batchBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final workspaces = tp.workspaces;

    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom + media.padding.bottom;

    return Container(
      decoration: BoxDecoration(
        color: palette.glassSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: palette.glassBorder),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
                  context.tr('Quyền riêng tư và AI', 'Privacy & AI Access'),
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
                  icon: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: palette.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    onPressed: _batchBusy ? null : _allowAll,
                    icon: const Icon(Icons.lock_open_rounded, size: 16),
                    label: Text(
                      context.tr('Mở tất cả', 'Allow all'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    onPressed: _batchBusy ? null : _lockAllExceptCurrent,
                    icon: const Icon(Icons.lock_outline_rounded, size: 16),
                    label: Text(
                      tp.selectedWorkspaceId != null
                          ? context.tr('Chỉ mở hiện tại', 'Current only')
                          : context.tr('Khóa tất cả', 'Lock all'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (workspaces.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  context.tr(
                    'Chưa có không gian làm việc nào.',
                    'No workspaces yet.',
                  ),
                  style: TextStyle(color: palette.textSecondary),
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: workspaces.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final ws = workspaces[i];
                  final allowed =
                      ws.id != null && tp.aiAllowedWorkspaceIds.contains(ws.id);
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: palette.bgMid.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: allowed
                            ? palette.primary.withValues(alpha: 0.45)
                            : palette.glassBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        SmoothIconSwap(
                          child: Icon(
                            allowed
                                ? Icons.auto_awesome_rounded
                                : Icons.lock_rounded,
                            key: ValueKey('ai_priv_$allowed'),
                            size: 18,
                            color: allowed
                                ? palette.primary
                                : palette.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.of(context)
                                    .builtInWorkspaceName(ws.name),
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                allowed
                                    ? context.tr(
                                        'AI được phép phân tích & xếp lịch',
                                        'AI can analyze & schedule',
                                      )
                                    : context.tr(
                                        'Đã khóa — AI không đọc được dữ liệu',
                                        'Locked — AI cannot read this data',
                                      ),
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SmoothSwitch(
                          value: allowed,
                          activeColor: palette.primary,
                          onChanged: _batchBusy || ws.id == null
                              ? null
                              : (val) => _toggleOne(ws.id!, val),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          SmoothExpandable(
            expanded: _statusMsg != null,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                (_statusMsg == null
                    ? ''
                    : context.tr(
                        _statusMsg!.vi,
                        _statusMsg!.en ?? context.errorText(_statusMsg!.vi),
                      )),
                style: TextStyle(
                  color: _isErrorMsg ? palette.danger : palette.success,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: FilledButton(
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.tr('Xong', 'Done')),
            ),
          ),
        ],
      ),
    );
  }
}

class _TeamAiPrivacySheet extends StatefulWidget {
  const _TeamAiPrivacySheet();

  @override
  State<_TeamAiPrivacySheet> createState() => _TeamAiPrivacySheetState();
}

class _TeamAiPrivacySheetState extends State<_TeamAiPrivacySheet> {
  bool _busy = false;
  ({String vi, String? en})? _statusMsg;
  bool _isErrorMsg = false;

  Future<void> _toggleTeam(int wsId, bool allowed) async {
    setState(() {
      _busy = true;
      _statusMsg = null;
    });
    try {
      await context.read<TeamProvider>().updateAiPermission(wsId, allowed);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isErrorMsg = true;
          _statusMsg = (vi: ApiErrorParser.parse(e), en: null);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final team = context.watch<TeamProvider>();
    final workspaces = team.teamWorkspaces;
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom + media.padding.bottom;

    return Container(
      decoration: BoxDecoration(
        color: palette.glassSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: palette.glassBorder),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
                  context.tr('Quyền AI Đội nhóm', 'Team AI Access'),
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
          if (workspaces.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  context.tr(
                    'Bạn chưa tham gia nhóm nào.',
                    'No team workspaces yet.',
                  ),
                  style: TextStyle(color: palette.textSecondary),
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: workspaces.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final ws = workspaces[i];
                  final allowed = ws.aiAllowed;
                  final canAdmin = ws.myRole == 'OWNER' || ws.myRole == 'ADMIN';
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: palette.bgMid.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: allowed
                            ? palette.primary.withValues(alpha: 0.45)
                            : palette.glassBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        SmoothIconSwap(
                          child: Icon(
                            allowed ? Icons.groups_rounded : Icons.lock_rounded,
                            key: ValueKey('team_ai_priv_${ws.id}_$allowed'),
                            size: 18,
                            color: allowed
                                ? palette.primary
                                : palette.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${ws.name} (${ws.projectKey})',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                allowed
                                    ? context.tr(
                                        'Cho phép AI hỗ trợ nhóm',
                                        'AI can assist this team',
                                      )
                                    : context.tr(
                                        'Đã khóa — AI không đọc dữ liệu nhóm',
                                        'Locked — AI cannot read team data',
                                      ),
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SmoothSwitch(
                          value: allowed,
                          activeColor: palette.primary,
                          onChanged: (_busy || !canAdmin)
                              ? null
                              : (val) => _toggleTeam(ws.id, val),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          SmoothExpandable(
            expanded: _statusMsg != null,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                (_statusMsg == null
                    ? ''
                    : context.tr(
                        _statusMsg!.vi,
                        _statusMsg!.en ?? context.errorText(_statusMsg!.vi),
                      )),
                style: TextStyle(
                  color: _isErrorMsg ? palette.danger : palette.success,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: FilledButton(
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.tr('Xong', 'Done')),
            ),
          ),
        ],
      ),
    );
  }
}

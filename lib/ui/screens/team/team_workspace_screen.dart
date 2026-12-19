import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../core/utils/lookup_maps.dart';
import '../../../core/utils/task_rules.dart';
import '../../../data/models/team_models.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/team_provider.dart';
import '../../widgets/common/app_animations.dart';
import '../../widgets/common/notification_bell_button.dart';
import '../../widgets/common/smart_network_image.dart';
import '../../widgets/team/team_issue_modal.dart';
import '../../widgets/team/team_settings_modal.dart';

class TeamWorkspaceScreen extends StatefulWidget {
  final VoidCallback onOpenMenu;
  final int resetWeekSignal;

  const TeamWorkspaceScreen({
    super.key,
    required this.onOpenMenu,
    this.resetWeekSignal = 0,
  });

  @override
  State<TeamWorkspaceScreen> createState() => _TeamWorkspaceScreenState();
}

class _TeamWorkspaceScreenState extends State<TeamWorkspaceScreen> {
  int _tabIndex = 0; // 0 = Kanban, 1 = Schedule, 2 = List, 3 = Members

  // Filters
  final _searchCtrl = TextEditingController();
  String _search = '';
  int? _filterAssigneeId; // null = ALL, -1 = UNASSIGNED, >0 = userId
  bool _onlyMyIssues = false;
  String _filterType = 'ALL';
  String _filterPriority = 'ALL';

  // List quick-create & sort
  final _quickTitleCtrl = TextEditingController();
  String _quickType = 'TASK';
  String _quickPriority = 'MEDIUM';
  String _sortField = 'KEY'; // KEY | PRIORITY | STATUS | DUE | SP
  bool _sortAsc = false;

  // Schedule state
  late DateTime _weekMonday;
  bool _showUnscheduledDrawer = true;
  final ScrollController _scheduleScrollController = ScrollController();
  final GlobalKey _scheduleListKey = GlobalKey();
  Timer? _scheduleAutoScrollTimer;
  double _scheduleAutoScrollDelta = 0;
  // Members tab state
  final _memberSearchCtrl = TextEditingController();
  String _memberSearch = '';
  final _inviteEmailCtrl = TextEditingController();
  String _inviteRole = 'MEMBER';
  bool _memberBusy = false;

  @override
  void initState() {
    super.initState();
    _weekMonday = _getMonday(DateTime.now());
  }

  @override
  void didUpdateWidget(covariant TeamWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetWeekSignal != widget.resetWeekSignal) {
      setState(() => _weekMonday = _getMonday(DateTime.now()));
    }
  }

  @override
  void dispose() {
    _scheduleAutoScrollTimer?.cancel();
    _scheduleScrollController.dispose();
    _quickTitleCtrl.dispose();
    _searchCtrl.dispose();
    _memberSearchCtrl.dispose();
    _inviteEmailCtrl.dispose();
    super.dispose();
  }

  void _updateScheduleAutoScroll(Offset globalPos) {
    if (!_scheduleScrollController.hasClients) return;
    final renderObj = _scheduleListKey.currentContext?.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return;

    final boxTopLeft = renderObj.localToGlobal(Offset.zero);
    final topEdge = boxTopLeft.dy;
    final bottomEdge = boxTopLeft.dy + renderObj.size.height;
    final bottomOverlayClearance = math.min(
      MediaQuery.paddingOf(context).bottom,
      renderObj.size.height * 0.35,
    );
    final visibleBottomEdge = bottomEdge - bottomOverlayClearance;

    const topHotZone = 96.0;
    const bottomHotZone = 112.0;
    const maxScrollSpeed = 16.0;

    if (globalPos.dy < topEdge + topHotZone) {
      final ratio = ((topEdge + topHotZone - globalPos.dy) / topHotZone)
          .clamp(0.25, 1.0);
      _scheduleAutoScrollDelta = -maxScrollSpeed * ratio;
      _ensureScheduleAutoScrollRunning();
    } else if (globalPos.dy > visibleBottomEdge - bottomHotZone) {
      final ratio =
          ((globalPos.dy - (visibleBottomEdge - bottomHotZone)) /
                  bottomHotZone)
              .clamp(0.25, 1.0);
      _scheduleAutoScrollDelta = maxScrollSpeed * ratio;
      _ensureScheduleAutoScrollRunning();
    } else {
      _stopScheduleAutoScroll();
    }
  }

  void _ensureScheduleAutoScrollRunning() {
    if (_scheduleAutoScrollTimer != null) return;
    _scheduleAutoScrollTimer = Timer.periodic(
      const Duration(milliseconds: 16),
      (_) {
        if (!_scheduleScrollController.hasClients ||
            _scheduleAutoScrollDelta == 0) {
          _stopScheduleAutoScroll();
          return;
        }
        final pos = _scheduleScrollController.position;
        final next = (pos.pixels + _scheduleAutoScrollDelta).clamp(
          pos.minScrollExtent,
          pos.maxScrollExtent,
        );
        if (next != pos.pixels) {
          _scheduleScrollController.jumpTo(next);
        }
      },
    );
  }

  void _stopScheduleAutoScroll() {
    _scheduleAutoScrollTimer?.cancel();
    _scheduleAutoScrollTimer = null;
    _scheduleAutoScrollDelta = 0;
  }

  DateTime _getMonday(DateTime d) {
    final clean = DateTime(d.year, d.month, d.day);
    return clean.subtract(Duration(days: clean.weekday - DateTime.monday));
  }

  String _extractJoinCode(String raw) {
    final trimmed = raw.trim();
    final match = RegExp(r'joinTeam=([^&\s]+)', caseSensitive: false)
        .firstMatch(trimmed);
    if (match != null && match.group(1) != null) {
      return Uri.decodeComponent(match.group(1)!);
    }
    return trimmed;
  }

  Future<void> _showCreateOrJoinDialog({bool initialJoin = false}) async {
    final nameCtrl = TextEditingController();
    final keyCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    var isJoin = initialJoin;
    var previewing = false;
    var busy = false;
    TeamJoinPreview? preview;
    ({String vi, String? en})? err;

    await showSmoothDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(isJoin
              ? ctx.tr('Tham gia nhóm bằng mã', 'Join team with code')
              : ctx.tr('Tạo nhóm làm việc mới', 'Create new team')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                        value: false,
                        label: Text(ctx.tr('Tạo mới', 'Create'))),
                    ButtonSegment(
                        value: true,
                        label: Text(ctx.tr('Nhập mã mời', 'Invite code'))),
                  ],
                  selected: {isJoin},
                  onSelectionChanged: (s) => setDlg(() {
                    isJoin = s.first;
                    err = null;
                  }),
                ),
                const SizedBox(height: 12),
                if (!isJoin) ...[
                  TextField(
                    controller: nameCtrl,
                    maxLength: 100,
                    decoration: InputDecoration(
                      labelText: ctx.tr('Tên nhóm *', 'Team name *'),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: keyCtrl,
                    maxLength: 8,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
                    ],
                    decoration: InputDecoration(
                      labelText: ctx.tr(
                        'Mã dự án (VD: DEV, MKT) *',
                        'Project key (e.g. DEV, MKT) *',
                      ),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLength: 500,
                    decoration: InputDecoration(
                      labelText: ctx.tr(
                        'Mô tả ngắn (tùy chọn)',
                        'Short description (optional)',
                      ),
                      counterText: '',
                    ),
                  ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: codeCtrl,
                          onChanged: (_) => setDlg(() {
                            preview = null;
                            err = null;
                          }),
                          decoration: InputDecoration(
                            labelText: ctx.tr(
                              'Mã mời hoặc link ?joinTeam=...',
                              'Invite code or ?joinTeam=... link',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        onPressed: previewing
                            ? null
                            : () async {
                                final code = _extractJoinCode(codeCtrl.text);
                                if (code.isEmpty) {
                                  setDlg(() => err = (
                                        vi: 'Vui lòng nhập mã mời hoặc dán link nhóm trước khi kiểm tra.',
                                        en: 'Please enter an invite code or paste a team link first.',
                                      ));
                                  return;
                                }
                                setDlg(() {
                                  previewing = true;
                                  err = null;
                                  preview = null;
                                });
                                try {
                                  final res = await context
                                      .read<TeamProvider>()
                                      .previewJoinByCode(code);
                                  if (ctx.mounted) {
                                    setDlg(() => preview = res);
                                  }
                                } catch (e) {
                                  if (ctx.mounted) {
                                    setDlg(
                                        () => err = (vi: ApiErrorParser.parse(e), en: null));
                                  }
                                } finally {
                                  if (ctx.mounted) {
                                    setDlg(() => previewing = false);
                                  }
                                }
                              },
                        child: previewing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(ctx.tr('Kiểm tra', 'Check')),
                      ),
                    ],
                  ),
                  if (preview != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: ctx.palette.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: ctx.palette.primary
                                .withValues(alpha: 0.45)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              ctx.tr(
                                '${preview!.ownerName ?? "Trưởng nhóm"} đã mời bạn vào không gian này. Bạn có muốn tham gia không?',
                                '${preview!.ownerName ?? "Team Owner"} invited you to this workspace. Do you want to join?',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(preview!.projectKey,
                                    style: const TextStyle(fontSize: 11)),
                              ),
                              Text(
                                preview!.name,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                          if ((preview!.description ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                preview!.description!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              ctx.tr(
                                'Nhóm hiện đang có ${preview!.memberCount} thành viên.',
                                'This team currently has ${preview!.memberCount} members.',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                          if (preview!.alreadyMember)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                ctx.tr(
                                  'Bạn đã là thành viên của nhóm này.',
                                  'You are already a member of this team.',
                                ),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: ctx.palette.warning,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11.5),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(ctx.tr(err!.vi, err!.en ?? ctx.errorText(err!.vi)),
                      style: TextStyle(
                          color: ctx.palette.danger, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(ctx.tr('Hủy', 'Cancel'))),
            FilledButton(
              onPressed: busy || (isJoin && preview?.alreadyMember == true)
                  ? null
                  : () async {
                      final tp = context.read<TeamProvider>();
                      setDlg(() {
                        busy = true;
                        err = null;
                      });
                      try {
                        if (isJoin) {
                          final code = _extractJoinCode(codeCtrl.text);
                          if (code.isEmpty) {
                            setDlg(() {
                              busy = false;
                              err = (vi: 'Vui lòng nhập mã mời nhóm.', en: 'Please enter the team invite code.');
                            });
                            return;
                          }
                          await tp.joinByInviteCode(code);
                        } else {
                          final nameErr = validateCategoryOrWorkspaceNameRule(
                            nameCtrl.text,
                            label: 'Tên nhóm',
                          );
                          if (nameErr != null) {
                            setDlg(() {
                              busy = false;
                              err = (vi: nameErr, en: nameCtrl.text.trim().isEmpty
                                  ? 'Team name is required.'
                                  : 'Team name cannot exceed 100 characters.');
                            });
                            return;
                          }
                          final rawKey = keyCtrl.text.trim().toUpperCase();
                          if (rawKey.isNotEmpty &&
                              (rawKey.length < 2 || rawKey.length > 8)) {
                            setDlg(() {
                              busy = false;
                              err = (vi: 'Mã dự án cần từ 2 đến 8 ký tự chữ hoặc số (VD: DEV, WEB).', en: 'Project key must be 2 to 8 alphanumeric characters (e.g. DEV, WEB).');
                            });
                            return;
                          }
                          if (descCtrl.text.trim().length > 500) {
                            setDlg(() {
                              busy = false;
                              err = (vi: 'Mô tả nhóm không được vượt quá 500 ký tự.', en: 'Team description cannot exceed 500 characters.');
                            });
                            return;
                          }
                          await tp.createTeamWorkspace(
                            name: nameCtrl.text.trim(),
                            projectKey: rawKey.isEmpty ? 'TEAM' : rawKey,
                            description: descCtrl.text.trim().isEmpty
                                ? null
                                : descCtrl.text.trim(),
                          );
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        if (ctx.mounted) {
                          setDlg(() {
                            busy = false;
                            err = (vi: ApiErrorParser.parse(e), en: null);
                          });
                        }
                      }
                    },
              child: Text(isJoin
                  ? ctx.tr('Tham gia ngay', 'Join now')
                  : ctx.tr('Tạo nhóm', 'Create team')),
            ),
          ],
        ),
      ),
    );
    disposeAfterDialogTransition([nameCtrl, keyCtrl, descCtrl, codeCtrl]);
  }

  Future<void> _showTeamWorkspacePickerSheet(
    TeamProvider team,
    TeamWorkspaceSummary? activeWs,
  ) async {
    await showSmoothBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final palette = ctx.palette;
        final liveTeam = ctx.watch<TeamProvider>();
        final media = MediaQuery.of(ctx);
        final bottomInset = media.viewInsets.bottom + media.padding.bottom;

        return Container(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.78),
          decoration: BoxDecoration(
            color: palette.glassSurface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: palette.glassBorder),
          ),
          padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.glassBorder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ctx.tr('Không gian nhóm', 'Team workspaces'),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 36,
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor:
                            palette.primary.withValues(alpha: 0.14),
                        foregroundColor: palette.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _showCreateOrJoinDialog(initialJoin: false);
                      },
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: Text(
                        ctx.tr('Tạo nhóm', 'Create team'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 12.5),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _showCreateOrJoinDialog(initialJoin: true);
                },
                icon: const Icon(Icons.link_rounded, size: 17),
                label: Text(
                  ctx.tr(
                      'Tham gia nhóm bằng mã mời', 'Join team via invite code'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ),
              const SizedBox(height: 12),
              if (activeWs != null)
                TextButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _showArchivedIssuesSheet(team, activeWs);
                  },
                  icon: const Icon(Icons.archive_outlined),
                  label: Text(ctx.tr('Công việc đã hoàn thành', 'Completed tasks')),
                ),
              if (liveTeam.teamWorkspaces.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    ctx.tr(
                      'Chưa có không gian nhóm nào.\nBấm "Tạo nhóm" hoặc "Tham gia nhóm bằng mã mời" để bắt đầu.',
                      'No team workspaces yet.\nTap "Create team" or "Join team via invite code" to get started.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: liveTeam.teamWorkspaces.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final w = liveTeam.teamWorkspaces[idx];
                      final selected = activeWs?.id == w.id;
                      return Material(
                        color: selected
                            ? palette.primary.withValues(alpha: 0.14)
                            : palette.bgMid.withValues(alpha: 0.55),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: selected
                                ? palette.primary.withValues(alpha: 0.7)
                                : palette.glassBorder,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            _resetFilters();
                            team.selectTeamWorkspace(w.id);
                            Navigator.of(ctx).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? palette.primary
                                        : palette.primary
                                            .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Text(
                                    w.projectKey,
                                    style: TextStyle(
                                      color: selected
                                          ? palette.onPrimary
                                          : palette.primary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        w.name,
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontWeight: selected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        ctx.tr(
                                          '${w.memberCount} thành viên · ${w.doneIssues}/${w.totalIssues} hoàn thành',
                                          '${w.memberCount} members · ${w.doneIssues}/${w.totalIssues} done',
                                        ),
                                        style: TextStyle(
                                          color: palette.textSecondary,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: ctx.tr(
                                    'Cài đặt nhóm "${w.name}"',
                                    'Settings for "${w.name}"',
                                  ),
                                  onPressed: () {
                                    Navigator.of(ctx).pop();
                                    showTeamSettingsModal(context,
                                        workspace: w);
                                  },
                                  icon: Icon(Icons.settings_outlined,
                                      size: 18, color: palette.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  List<TeamIssueItem> _applyFilters(
    List<TeamIssueItem> issues,
    TeamMemberInfo? myMember,
  ) {
    final effectiveAssignee =
        _onlyMyIssues && myMember != null ? myMember.userId : _filterAssigneeId;
    return issues.where((item) {
      if (item.boardStatus == 'ARCHIVED') return false;
      if (effectiveAssignee == -1 && item.assigneeId != null) return false;
      if (effectiveAssignee != null &&
          effectiveAssignee != -1 &&
          item.assigneeId != effectiveAssignee) {
        return false;
      }
      if (_filterType != 'ALL' && item.issueType != _filterType) return false;
      if (_filterPriority != 'ALL' && item.priority != _filterPriority) {
        return false;
      }
      if (_search.trim().isNotEmpty) {
        final hay =
            '${item.issueKey} ${item.title} ${item.description ?? ''} ${item.assigneeName ?? ''}';
        if (!DateTimeUtils.matchesSearch(hay, _search)) return false;
      }
      return true;
    }).toList();
  }

  bool get _hasActiveFilters =>
      _search.trim().isNotEmpty ||
      _filterAssigneeId != null ||
      _onlyMyIssues ||
      _filterType != 'ALL' ||
      _filterPriority != 'ALL';

  void _resetFilters() {
    setState(() {
      _searchCtrl.clear();
      _search = '';
      _filterAssigneeId = null;
      _onlyMyIssues = false;
      _filterType = 'ALL';
      _filterPriority = 'ALL';
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final team = context.watch<TeamProvider>();
    final auth = context.watch<AuthProvider>();
    final ws = team.activeWorkspace;

    TeamMemberInfo? myMember;
    if (ws != null && auth.userEmail != null) {
      myMember = ws.members
          .where((m) =>
              m.email.toLowerCase() == auth.userEmail!.toLowerCase())
          .firstOrNull;
    }

    final filteredIssues =
        ws == null ? <TeamIssueItem>[] : _applyFilters(team.issues, myMember);

    final totalCount = team.issues.length;
    final doneCount = team.issues
        .where((i) => i.boardStatus == 'DONE' || i.boardStatus == 'ARCHIVED')
        .length;
    final progressPct =
        totalCount > 0 ? ((doneCount / totalCount) * 100).round() : 0;

    final keyboardOpen = KeyboardVisibilityScope.isOpen(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Scaffold already reserves the system navigation inset and its FAB margin.
    final fabBottomPadding =
        (bottomInset - MediaQuery.viewPaddingOf(context).bottom - 6.0)
            .clamp(0.0, bottomInset);

    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      floatingActionButton: (ws == null || keyboardOpen)
          ? null
          : Padding(
              padding: EdgeInsets.only(bottom: fabBottomPadding),
              child: FloatingActionButton(
                tooltip: context.tr('Tạo Issue', 'Create Issue'),
                backgroundColor: palette.primary,
                foregroundColor: palette.onPrimary,
                onPressed: () => showTeamIssueModal(context, workspace: ws),
                child: const Icon(Icons.add_rounded, size: 28),
              ),
            ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
              child: Row(children: [
                IconButton(onPressed: widget.onOpenMenu, tooltip: context.tr('Mở bảng công cụ', 'Open tools'), icon: const Icon(Icons.menu_rounded)),
                  Expanded(
                    child: TapScaleEffect(
                      pressedScale: 0.985,
                      child: Material(
                        color: palette.glassSurface.withValues(alpha: 0.94),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                          side: BorderSide(color: palette.glassBorder),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(24),
                          onTap: () => _showTeamWorkspacePickerSheet(team, ws),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 11, vertical: 7),
                              child: Row(
                                children: [
                                  if (ws != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: palette.primary
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Text(
                                        ws.projectKey,
                                        style: TextStyle(
                                          color: palette.primary,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    )
                                  else
                                    Icon(Icons.groups_outlined,
                                        size: 18, color: palette.primary),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      ws?.name ??
                                          context.tr(
                                            'Chọn hoặc tạo không gian nhóm',
                                            'Select or create a team workspace',
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        height: 1.2,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(Icons.unfold_more_rounded,
                                      size: 18, color: palette.textSecondary),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (ws != null)
                  IconButton(onPressed: () => showTeamSettingsModal(context, workspace: ws),
                    tooltip: context.tr('Cài đặt nhóm', 'Team settings'), icon: const Icon(Icons.tune_rounded)),
                const NotificationBellButton(boxed: false, size: 40),
              ]),
            ),
            if (team.isLoading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (ws == null)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: palette.glassSurface.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: palette.glassBorder),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.groups_rounded,
                              size: 56, color: palette.primary),
                          const SizedBox(height: 10),
                          Text(
                              context.tr(
                                  'Chưa có nhóm làm việc nào', 'No teams yet'),
                              style: TextStyle(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 17)),
                          const SizedBox(height: 6),
                          Text(
                            context.tr(
                              'Tạo không gian nhóm theo chuẩn Jira/Kanban hoặc nhập mã mời để cộng tác cùng đồng đội.',
                              'Create a Kanban team workspace or enter an invite code to collaborate with teammates.',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: palette.textSecondary, fontSize: 13),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _showCreateOrJoinDialog,
                            icon: const Icon(Icons.add_rounded),
                            label: Text(context.tr('Tạo hoặc Tham gia nhóm',
                                'Create or join team')),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else ...[
              if (!keyboardOpen) Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: palette.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        context.tr(
                          '$doneCount/$totalCount việc • $progressPct%',
                          '$doneCount/$totalCount issues • $progressPct%',
                        ),
                        style: TextStyle(
                          color: palette.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: HorizontalFadeEdge(
                        fadeWidth: 18,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                          children: [
                            ...ws.members.take(5).map((m) {
                              final selected = _filterAssigneeId == m.userId &&
                                  !_onlyMyIssues;
                              return Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _onlyMyIssues = false;
                                    _filterAssigneeId =
                                        selected ? null : m.userId;
                                    if (_tabIndex == 3 && !selected) {
                                      _tabIndex = 0;
                                    }
                                  }),
                                  child: SmartAvatar(
                                    imageUrl: m.avatarUrl,
                                    name: m.fullName,
                                    radius: 14,
                                    backgroundColor: palette.primaryBg,
                                    foregroundColor: palette.primary,
                                    fontSize: 11,
                                    border: Border.all(
                                      color: selected
                                          ? palette.primary
                                          : palette.glassBorder,
                                      width: selected ? 2 : 1,
                                    ),
                                  ),
                                ),
                              );
                            }),
                            if (ws.members.length > 5)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                label: Text('+${ws.members.length - 5}',
                                    style: const TextStyle(fontSize: 11)),
                                onPressed: () => setState(() => _tabIndex = 3),
                              ),
                          ],
                        ),
                      ),
                      ),
                    ),
                    IconButton(visualDensity: VisualDensity.compact, tooltip: context.tr('Thành viên nhóm', 'Team members'), onPressed: () => setState(() => _tabIndex = 3), icon: Icon(Icons.person_add_alt_1_rounded, color: palette.primary, size: 21)),
                  ],
                ),
              ),

              if (!keyboardOpen) Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<int>(
                    expandedInsets: EdgeInsets.zero,
                    style: SegmentedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      backgroundColor: palette.glassSurface.withValues(alpha: 0.92),
                      foregroundColor: palette.textPrimary,
                      selectedBackgroundColor: palette.primary,
                      selectedForegroundColor: palette.onPrimary,
                      side: BorderSide(color: palette.glassBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    showSelectedIcon: false,
                    segments: [
                      const ButtonSegment(
                          value: 0,
                          label: Text('Kanban', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                      ButtonSegment(
                          value: 1,
                          label: Text(context.tr('Lịch', 'Schedule'),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                      ButtonSegment(
                          value: 2,
                          label: Text(context.tr('DS', 'List'),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                      ButtonSegment(
                          value: 3,
                          label: Text(context.tr('Nhóm', 'Team'),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                    ],
                    selected: {_tabIndex},
                    onSelectionChanged: (s) =>
                        setState(() => _tabIndex = s.first),
                ),
              ),

              // Filter strip (for Kanban, Schedule, List)
              if (_tabIndex != 3) ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _search = v),
                        decoration: InputDecoration(
                          hintText: context.tr(
                            'Tìm mã (${ws.projectKey}-1), tiêu đề, người làm...',
                            'Search key (${ws.projectKey}-1), title, assignee...',
                          ),
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          suffixIcon: _search.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 17),
                                  onPressed: () {
                                    setState(() {
                                      _searchCtrl.clear();
                                      _search = '';
                                    });
                                    dismissKeyboard(context);
                                  },
                                )
                              : null,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 6),
                      HorizontalFadeEdge(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                          children: [
                            if (myMember != null) ...[
                              FilterChip(
                                label: Text(
                                    context.tr('Việc của tôi', 'My issues'),
                                    style: const TextStyle(fontSize: 11.5)),
                                selected: _onlyMyIssues,
                                selectedColor:
                                    palette.primary.withValues(alpha: 0.2),
                                onSelected: (v) => setState(() {
                                  _onlyMyIssues = v;
                                  if (v) _filterAssigneeId = null;
                                }),
                              ),
                              const SizedBox(width: 6),
                            ],
                            _filterDropdownChip<String>(
                              label: _filterType == 'ALL'
                                  ? context.tr('Loại: Tất cả', 'Type: All')
                                  : context.tr('Loại: $_filterType',
                                      'Type: $_filterType'),
                              value: _filterType,
                              items: [
                                ('ALL', context.tr('Mọi loại', 'All types')),
                                ('TASK', 'Task'),
                                ('STORY', 'Story'),
                                ('BUG', 'Bug'),
                                ('MEETING', context.tr('Họp nhóm', 'Meeting')),
                              ],
                              onChanged: (v) =>
                                  setState(() => _filterType = v),
                            ),
                            const SizedBox(width: 6),
                            _filterDropdownChip<String>(
                              label: _filterPriority == 'ALL'
                                  ? context.tr(
                                      'Ưu tiên: Tất cả', 'Priority: All')
                                  : context.tr(
                                      'Ưu tiên: ${AppStrings.of(context).priorityLabel(_filterPriority)}',
                                      'Priority: ${AppStrings.of(context).priorityLabel(_filterPriority)}',
                                    ),
                              value: _filterPriority,
                              items: [
                                ('ALL',
                                    context.tr('Mọi ưu tiên', 'All priorities')),
                                ('URGENT', context.tr('Khẩn cấp', 'Urgent')),
                                ('HIGH', context.tr('Cao', 'High')),
                                ('MEDIUM', context.tr('Trung bình', 'Medium')),
                                ('LOW', context.tr('Thấp', 'Low')),
                              ],
                              onChanged: (v) =>
                                  setState(() => _filterPriority = v),
                            ),
                            const SizedBox(width: 6),
                            _filterDropdownChip<int>(
                              label: _filterAssigneeId == null
                                  ? context.tr(
                                      'Người làm: Tất cả', 'Assignee: All')
                                  : _filterAssigneeId == -1
                                      ? context.tr('Chưa giao', 'Unassigned')
                                      : ws.members
                                              .where((m) =>
                                                  m.userId ==
                                                  _filterAssigneeId)
                                              .firstOrNull
                                              ?.fullName ??
                                          context.tr('Thành viên', 'Member'),
                              value: _filterAssigneeId ?? 0,
                              items: [
                                (0, context.tr('Mọi thành viên', 'All members')),
                                (-1, context.tr('Chưa giao', 'Unassigned')),
                                ...ws.members
                                    .map((m) => (m.userId, m.fullName)),
                              ],
                              onChanged: (v) => setState(() {
                                _onlyMyIssues = false;
                                _filterAssigneeId = v == 0 ? null : v;
                              }),
                            ),
                            if (_hasActiveFilters) ...[
                              const SizedBox(width: 6),
                              ActionChip(
                                avatar: const Icon(Icons.restart_alt_rounded,
                                    size: 15),
                                label: Text(context.tr('Đặt lại', 'Reset'),
                                    style: const TextStyle(fontSize: 11.5)),
                                onPressed: _resetFilters,
                              ),
                            ],
                          ],
                        ),
                      ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),

              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    await team.fetchTeamWorkspaces(silent: true);
                    await team.fetchIssues(ws.id);
                  },
                  child: SmoothAnimatedSwitcher(
                    child: KeyedSubtree(
                      key: ValueKey('team_tab_$_tabIndex'),
                      child: _tabIndex == 0
                          ? _buildKanban(ws, team, filteredIssues, palette)
                          : _tabIndex == 1
                              ? _buildTeamSchedule(
                                  ws, team, filteredIssues, palette)
                              : _tabIndex == 2
                                  ? _buildIssueList(
                                      ws, team, filteredIssues, palette)
                                  : _buildMembersTab(
                                      ws, team, myMember, palette),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _filterDropdownChip<T>({
    required String label,
    required T value,
    required List<(T, String)> items,
    required ValueChanged<T> onChanged,
  }) {
    return PopupMenuButton<T>(
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (_) => items
          .map((e) => PopupMenuItem<T>(value: e.$1, child: Text(e.$2)))
          .toList(),
      child: Chip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: const TextStyle(fontSize: 11.5)),
            const SizedBox(width: 2),
            const Icon(Icons.arrow_drop_down_rounded, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildKanban(
    TeamWorkspaceSummary ws,
    TeamProvider team,
    List<TeamIssueItem> filteredIssues,
    SmartTaskPalette palette,
  ) {
    const columns = [
      ('BACKLOG', 'Backlog'),
      ('TODO', 'To Do'),
      ('IN_PROGRESS', 'In Progress'),
      ('IN_REVIEW', 'In Review'),
      ('DONE', 'Done'),
    ];

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final listBottomPadding = bottomInset + 6;

    return HorizontalFadeEdge(
      fadeWidth: 20,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(16, 2, 16, listBottomPadding),
      itemCount: columns.length,
      itemBuilder: (_, idx) {
        final colKey = columns[idx].$1;
        final colTitle = columns[idx].$2;
        final colIssues =
            filteredIssues.where((i) => i.boardStatus == colKey).toList();
        final colSp =
            colIssues.fold<int>(0, (sum, i) => sum + (i.storyPoints ?? 0));

        return Container(
          width: (MediaQuery.sizeOf(context).width * 0.71).clamp(210.0, 320.0),
          margin: const EdgeInsets.only(right: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.glassSurface.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$colTitle (${colIssues.length})${colSp > 0 ? ' • ${colSp}SP' : ''}',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showTeamIssueModal(
                      context,
                      workspace: ws,
                      initialStatus: colKey,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: colIssues.isEmpty
                    ? Center(
                        child: Text(
                          context.tr('Trống', 'Empty'),
                          style: TextStyle(
                              color: palette.textSecondary, fontSize: 12),
                        ),
                      )
                    : ListView.separated(
                        itemCount: colIssues.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) =>
                            _issueCard(ws, colIssues[i], team, palette),
                      ),
              ),
            ],
          ),
        );
      },
    ),
    );
  }

  Widget _buildTeamSchedule(
    TeamWorkspaceSummary ws,
    TeamProvider team,
    List<TeamIssueItem> filteredIssues,
    SmartTaskPalette palette,
  ) {
    final weekDays =
        List.generate(7, (i) => _weekMonday.add(Duration(days: i)));
    final conflictIds = detectTeamScheduleOverlaps(filteredIssues);
    final unscheduled = filteredIssues
        .where((i) =>
            i.boardStatus != 'DONE' &&
            (i.startTime == null || i.startTime!.isEmpty))
        .toList();

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final listBottomPadding = bottomInset + (KeyboardVisibilityScope.isOpen(context) ? 8 : 72);

    return ListView(
      key: _scheduleListKey,
      controller: _scheduleScrollController,
      padding: EdgeInsets.fromLTRB(16, 4, 16, listBottomPadding),
      children: [
        // Week toolbar (Chỉ hiện nút "Tuần này" khi xem tuần khác tuần hiện tại — đồng bộ Web)
        Builder(builder: (_) {
          final currentMonday = _getMonday(DateTime.now());
          final isViewingCurrentWeek =
              DateTimeUtils.formatDateYYYYMMDD(_weekMonday) ==
                  DateTimeUtils.formatDateYYYYMMDD(currentMonday);
          return Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() =>
                    _weekMonday = _weekMonday.subtract(const Duration(days: 7))),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '${weekDays.first.day}/${weekDays.first.month} - ${weekDays.last.day}/${weekDays.last.month}',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() =>
                    _weekMonday = _weekMonday.add(const Duration(days: 7))),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              if (!isViewingCurrentWeek) ...[
                const SizedBox(width: 6),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    minimumSize: const Size(0, 32),
                  ),
                  onPressed: () =>
                      setState(() => _weekMonday = currentMonday),
                  child: Text(context.tr('Tuần này', 'This week'),
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ],
            ],
          );
        }),
        if (conflictIds.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.warning.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: palette.warning.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded,
                    color: palette.warning, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr(
                      'Phát hiện ${conflictIds.length} công việc trùng khung giờ trong nhóm.',
                      'Detected ${conflictIds.length} overlapping team issue(s).',
                    ),
                    style: TextStyle(
                      color: palette.warning,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Unscheduled collapsible drawer + Drop Target to clear schedule
        const SizedBox(height: 8),
        DragTarget<TeamIssueItem>(
          onWillAcceptWithDetails: (details) =>
              details.data.startTime != null || details.data.endTime != null,
          onAcceptWithDetails: (details) async {
            final target = details.data;
            await team.updateIssue(ws.id, target.id, {'clearSchedule': true});
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(context.tr(
                    'Đã gỡ thời gian lịch trình của ${target.issueKey} và chuyển về Chưa xếp lịch.',
                    'Cleared schedule of ${target.issueKey} and moved to Unscheduled.',
                  )),
                ),
              );
            }
          },
          builder: (ctx, candidateData, _) {
            final isHovering = candidateData.isNotEmpty;
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isHovering
                    ? palette.primary.withValues(alpha: 0.14)
                    : palette.glassSurface.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isHovering ? palette.primary : palette.glassBorder,
                  width: isHovering ? 1.6 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() =>
                              _showUnscheduledDrawer = !_showUnscheduledDrawer),
                          child: Row(
                            children: [
                              Icon(
                                _showUnscheduledDrawer
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                size: 19,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                context.tr(
                                  'Chưa xếp lịch (${unscheduled.length})',
                                  'Unscheduled (${unscheduled.length})',
                                ),
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    isHovering
                        ? context.tr(
                            'Thả vào đây để gỡ thời gian lịch trình',
                            'Drop here to clear schedule time',
                          )
                        : context.tr(
                            'Nhấn giữ kéo vào ngày để xếp giờ, hoặc kéo lịch vào đây để gỡ giờ',
                            'Long-press drag to a day to schedule, or drag a scheduled task here to unschedule',
                          ),
                    style: TextStyle(
                      fontSize: 11,
                      color: isHovering
                          ? palette.primary
                          : palette.textSecondary,
                      fontWeight:
                          isHovering ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  SmoothExpandable(
                    expanded: _showUnscheduledDrawer && unscheduled.isNotEmpty,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        children: unscheduled
                            .take(8)
                            .map((u) => Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: LongPressDraggable<TeamIssueItem>(
                                    data: u,
                                    onDragUpdate: (details) =>
                                        _updateScheduleAutoScroll(
                                            details.globalPosition),
                                    onDragEnd: (_) => _stopScheduleAutoScroll(),
                                    onDraggableCanceled: (_, _) =>
                                        _stopScheduleAutoScroll(),
                                    onDragCompleted: _stopScheduleAutoScroll,
                                    feedback: Material(
                                      color: Colors.transparent,
                                      child: Container(
                                        width: 240,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: palette.bgTop,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                              color: palette.primary,
                                              width: 1.4),
                                        ),
                                        child: Text(
                                          '[${u.issueKey}] ${u.title}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: palette.textPrimary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(Icons.drag_indicator_rounded,
                                            size: 16,
                                            color: palette.textSecondary),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: InkWell(
                                            onTap: () => showTeamIssueModal(
                                                context,
                                                workspace: ws,
                                                issue: u),
                                            child: Text(
                                              '[${u.issueKey}] ${u.title}',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                  color: palette.textPrimary,
                                                  fontSize: 12.5),
                                            ),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              _promptScheduleIssueTime(
                                                  ws, team, u, DateTime.now()),
                                          child: Text(
                                              context.tr(
                                                  'Chọn giờ', 'Pick time'),
                                              style: const TextStyle(
                                                  fontSize: 11.5)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ))
                            .toList(),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 10),

        // 7 days timeline with DragTarget support
        ...weekDays.map((day) {
          final dayYmd = DateTimeUtils.formatDateYYYYMMDD(day);
          final dayIssues = filteredIssues.where((i) {
            final dt = DateTimeUtils.parseIsoToLocal(i.startTime);
            if (dt == null) return false;
            return DateTimeUtils.formatDateYYYYMMDD(dt) == dayYmd;
          }).toList()
            ..sort((a, b) => (a.startTime ?? '').compareTo(b.startTime ?? ''));

          final isToday =
              dayYmd == DateTimeUtils.formatDateYYYYMMDD(DateTime.now());

          return DragTarget<TeamIssueItem>(
            onAcceptWithDetails: (details) async {
              final dragged = details.data;
              if (dragged.startTime == null || dragged.endTime == null) {
                // Từ Chưa xếp lịch kéo vào ngày -> yêu cầu chọn thời gian
                _promptScheduleIssueTime(ws, team, dragged, day);
                return;
              }
              final oldDt = DateTimeUtils.parseIsoToLocal(dragged.startTime);
              if (oldDt != null &&
                  DateTimeUtils.formatDateYYYYMMDD(oldDt) == dayYmd) {
                return;
              }
              final startHm = DateTimeUtils.extractHHmm(dragged.startTime);
              final endHm =
                  DateTimeUtils.extractHHmm(dragged.endTime, fallback: '23:59');
              final dayDdMm = DateTimeUtils.formatDateDDMMYYYY(day);
              final finalEnd =
                  endHm.compareTo(startHm) > 0 ? endHm : '23:59';
              await team.updateIssue(ws.id, dragged.id, {
                'startTime': DateTimeUtils.normalizeToIsoDateTime(
                    dayDdMm, startHm),
                'endTime':
                    DateTimeUtils.normalizeToIsoDateTime(dayDdMm, finalEnd),
              });
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(context.tr(
                      'Đã dời lịch ${dragged.issueKey} sang ngày $dayDdMm ($startHm–$finalEnd).',
                      'Rescheduled ${dragged.issueKey} to $dayDdMm ($startHm–$finalEnd).',
                    )),
                  ),
                );
              }
            },
            builder: (ctx, candidateData, _) {
              final isDayHover = candidateData.isNotEmpty;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDayHover
                      ? palette.primary.withValues(alpha: 0.14)
                      : palette.glassSurface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDayHover
                        ? palette.primary
                        : isToday
                            ? palette.primary.withValues(alpha: 0.7)
                            : palette.glassBorder,
                    width: isDayHover ? 1.6 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${DateTimeUtils.weekdayShort(day, isEnglish: context.isEn)} • ${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}',
                          style: TextStyle(
                            color: isToday
                                ? palette.primary
                                : palette.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        if (isToday)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Text(context.tr('Hôm nay', 'Today'),
                                style: TextStyle(
                                    color: palette.primary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700)),
                          ),
                        const Spacer(),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: context.tr(
                              'Thêm lịch ngày này', 'Add issue on this day'),
                          onPressed: () => showTeamIssueModal(
                            context,
                            workspace: ws,
                            initialDate: day,
                          ),
                          icon: const Icon(Icons.add_rounded, size: 18),
                        ),
                      ],
                    ),
                    if (dayIssues.isEmpty)
                      Text(
                        isDayHover
                            ? context.tr('Thả vào đây để xếp lịch ngày này',
                                'Drop here to schedule on this day')
                            : context.tr(
                                'Chưa có lịch trình.', 'No scheduled issues.'),
                        style: TextStyle(
                            color: isDayHover
                                ? palette.primary
                                : palette.textSecondary,
                            fontSize: 12),
                      )
                    else
                      ...dayIssues.map((ev) => Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: LongPressDraggable<TeamIssueItem>(
                              data: ev,
                              onDragUpdate: (details) =>
                                  _updateScheduleAutoScroll(
                                      details.globalPosition),
                              onDragEnd: (_) => _stopScheduleAutoScroll(),
                              onDraggableCanceled: (_, _) =>
                                  _stopScheduleAutoScroll(),
                              onDragCompleted: _stopScheduleAutoScroll,
                              feedback: Material(
                                color: Colors.transparent,
                                child: Container(
                                  width: 250,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: palette.bgTop,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                        color: palette.primary, width: 1.4),
                                  ),
                                  child: Text(
                                    '[${ev.issueKey}] ${ev.title}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ),
                              child: _issueCard(
                                ws,
                                ev,
                                team,
                                palette,
                                hasConflict: conflictIds.contains(ev.id),
                              ),
                            ),
                          )),
                  ],
                ),
              );
            },
          );
        }),
      ],
    );
  }

  Widget _buildIssueList(
    TeamWorkspaceSummary ws,
    TeamProvider team,
    List<TeamIssueItem> filteredIssues,
    SmartTaskPalette palette,
  ) {
    const prioRank = {'URGENT': 4, 'HIGH': 3, 'MEDIUM': 2, 'LOW': 1};
    const statusRank = {
      'BACKLOG': 0,
      'TODO': 1,
      'IN_PROGRESS': 2,
      'IN_REVIEW': 3,
      'DONE': 4,
    };

    final sorted = List<TeamIssueItem>.from(filteredIssues)
      ..sort((a, b) {
        final dir = _sortAsc ? 1 : -1;
        switch (_sortField) {
          case 'PRIORITY':
            return ((prioRank[a.priority] ?? 2) -
                    (prioRank[b.priority] ?? 2)) *
                dir;
          case 'STATUS':
            return ((statusRank[a.boardStatus] ?? 1) -
                    (statusRank[b.boardStatus] ?? 1)) *
                dir;
          case 'SP':
            return ((a.storyPoints ?? -1) - (b.storyPoints ?? -1)) * dir;
          case 'DUE':
            return (a.dueDate ?? '9999').compareTo(b.dueDate ?? '9999') * dir;
          case 'KEY':
          default:
            return a.id.compareTo(b.id) * dir;
        }
      });

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final listBottomPadding = bottomInset + (KeyboardVisibilityScope.isOpen(context) ? 8 : 72);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 4, 16, listBottomPadding),
      children: [
        // Inline quick create bar
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: palette.glassSurface.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.glassBorder),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _quickTitleCtrl,
                      decoration: InputDecoration(
                        hintText: context.tr(
                            'Tạo nhanh issue...', 'Quick-create issue...'),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () async {
                      final title = _quickTitleCtrl.text.trim();
                      if (title.isEmpty) {
                        showValidationSnackBar(
                          context,
                          context.tr(
                            'Vui lòng nhập tiêu đề công việc nhóm trước khi bấm Thêm.',
                            'Please enter a team issue title before adding.',
                          ),
                        );
                        return;
                      }
                      _quickTitleCtrl.clear();
                      await team.createIssue(ws.id, {
                        'title': title,
                        'issueType': _quickType,
                        'boardStatus': 'TODO',
                        'priority': _quickPriority,
                      });
                    },
                    child: Text(context.tr('Thêm', 'Add')),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  DropdownButton<String>(
                    value: _quickType,
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    items: [
                      const DropdownMenuItem(value: 'TASK', child: Text('Task')),
                      const DropdownMenuItem(
                          value: 'STORY', child: Text('Story')),
                      const DropdownMenuItem(value: 'BUG', child: Text('Bug')),
                      DropdownMenuItem(
                          value: 'MEETING',
                          child: Text(context.tr('Họp nhóm', 'Meeting'))),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _quickType = v);
                    },
                  ),
                  const SizedBox(width: 12),
                  DropdownButton<String>(
                    value: _quickPriority,
                    isDense: true,
                    underline: const SizedBox.shrink(),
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
                    onChanged: (v) {
                      if (v != null) setState(() => _quickPriority = v);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Sort bar
        HorizontalFadeEdge(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
            children: [
              Text(context.tr('Sắp xếp: ', 'Sort: '),
                  style:
                      TextStyle(color: palette.textSecondary, fontSize: 12)),
              for (final s in [
                ('KEY', context.tr('Mã', 'Key')),
                ('STATUS', context.tr('Trạng thái', 'Status')),
                ('PRIORITY', context.tr('Ưu tiên', 'Priority')),
                ('DUE', context.tr('Hạn chót', 'Due')),
                ('SP', 'SP'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(
                      _sortField == s.$1
                          ? '${s.$2} ${_sortAsc ? '↑' : '↓'}'
                          : s.$2,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    selected: _sortField == s.$1,
                    onSelected: (_) => setState(() {
                      if (_sortField == s.$1) {
                        _sortAsc = !_sortAsc;
                      } else {
                        _sortField = s.$1;
                        _sortAsc = s.$1 == 'KEY' || s.$1 == 'DUE';
                      }
                    }),
                  ),
                ),
            ],
          ),
        ),
        ),
        const SizedBox(height: 8),

        ...sorted.map((issue) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _issueCard(ws, issue, team, palette, showInlineControls: true),
            )),
      ],
    );
  }

  Widget _buildMembersTab(
    TeamWorkspaceSummary ws,
    TeamProvider team,
    TeamMemberInfo? myMember,
    SmartTaskPalette palette,
  ) {
    final canAdmin = ws.myRole == 'OWNER' || ws.myRole == 'ADMIN';
    final isOwner = ws.myRole == 'OWNER';
    final filteredMembers = ws.members.where((m) {
      if (_memberSearch.trim().isEmpty) return true;
      return DateTimeUtils.matchesSearch(
          '${m.fullName} ${m.email} ${m.role}', _memberSearch);
    }).toList();
    // Nhóm issue theo assigneeId vào HashMap O(I) thay vì lọc O(M * I) cho từng thành viên
    final issuesByAssignee =
        LookupMaps.groupBy(team.issues, (i) => i.assigneeId);

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final listBottomPadding = bottomInset + (KeyboardVisibilityScope.isOpen(context) ? 8 : 72);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 4, 16, listBottomPadding),
      children: [
        if (canAdmin) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.glassSurface.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: palette.glassBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    context.tr('Mời thành viên & Liên kết nhóm',
                        'Invite members & team link'),
                    style: TextStyle(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14)),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 42,
                        child: TextField(
                          controller: _inviteEmailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 13.5,
                          ),
                          decoration: InputDecoration(
                            hintText: context.tr(
                                'Email người nhận...', 'Recipient email...'),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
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
                    const SizedBox(width: 6),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _memberBusy
                          ? null
                          : () async {
                              final email = _inviteEmailCtrl.text.trim();
                              if (email.isEmpty) {
                                showValidationSnackBar(
                                  context,
                                  context.tr(
                                    'Vui lòng nhập email thành viên cần mời.',
                                    'Please enter the member email to invite.',
                                  ),
                                );
                                return;
                              }
                              if (!isValidEmailFormat(email)) {
                                showValidationSnackBar(
                                  context,
                                  context.tr(
                                    'Địa chỉ email không hợp lệ. Vui lòng kiểm tra lại.',
                                    'Invalid email address. Please check again.',
                                  ),
                                );
                                return;
                              }
                              setState(() => _memberBusy = true);
                              try {
                                await team.inviteMember(
                                    ws.id, email, _inviteRole);
                                _inviteEmailCtrl.clear();
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(context.tr(
                                            'Đã thêm thành viên!',
                                            'Member added!'))),
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content:
                                            Text(context.errorText(ApiErrorParser.parse(e)))),
                                  );
                                }
                              } finally {
                                if (mounted) {
                                  setState(() => _memberBusy = false);
                                }
                              }
                            },
                      child: Text(
                        context.tr('Mời', 'Invite'),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 22),
                Row(
                  children: [
                    Icon(Icons.link_rounded,
                        color: palette.primary, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                          context.tr('Mã mời công khai', 'Public invite code'),
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          )),
                    ),
                    SmoothSwitch(
                      value: ws.inviteCode != null && ws.inviteCode!.isNotEmpty,
                      activeColor: palette.primary,
                      onChanged: _memberBusy
                          ? null
                          : (val) async {
                              setState(() => _memberBusy = true);
                              try {
                                await team.configureInviteLink(ws.id,
                                    enabled: val);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        val
                                            ? context.tr(
                                                'Đã bật mã mời công khai.',
                                                'Public invite code enabled.')
                                            : context.tr(
                                                'Đã tắt mã mời công khai.',
                                                'Public invite code disabled.'),
                                      ),
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content:
                                            Text(context.errorText(ApiErrorParser.parse(e)))),
                                  );
                                }
                              } finally {
                                if (mounted) {
                                  setState(() => _memberBusy = false);
                                }
                              }
                            },
                    ),
                  ],
                ),
                if (ws.inviteCode != null && ws.inviteCode!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: palette.bgMid.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.glassBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 36,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                alignment: Alignment.centerLeft,
                                decoration: BoxDecoration(
                                  color: palette.primary.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: palette.primary.withValues(alpha: 0.28),
                                  ),
                                ),
                                child: Text(
                                  ws.inviteCode!,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                    letterSpacing: 0.5,
                                    color: palette.primary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: palette.glassSurface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: palette.glassBorder),
                              ),
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                tooltip: context.tr('Sao chép mã', 'Copy code'),
                                onPressed: () {
                                  Clipboard.setData(
                                      ClipboardData(text: ws.inviteCode!));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(context.tr(
                                            'Đã sao chép mã mời nhóm',
                                            'Team invite code copied'))),
                                  );
                                },
                                icon: Icon(
                                  Icons.copy_rounded,
                                  size: 17,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: palette.glassSurface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: palette.glassBorder),
                              ),
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                tooltip: (!isOwner && ws.inviteDefaultRole == 'ADMIN')
                                    ? context.tr(
                                        'Chỉ Trưởng nhóm mới có thể đổi mã mời Phó nhóm',
                                        'Only Owner can regenerate a Vice Leader invite code',
                                      )
                                    : context.tr('Tạo mã mới', 'Regenerate code'),
                                onPressed: (!isOwner && ws.inviteDefaultRole == 'ADMIN')
                                    ? null
                                    : () async {
                                        try {
                                          await team.configureInviteLink(
                                            ws.id,
                                            enabled: true,
                                            defaultRole: isOwner
                                                ? (ws.inviteDefaultRole ?? 'MEMBER')
                                                : 'MEMBER',
                                            regenerate: true,
                                          );
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text(context.tr(
                                                  'Đã tạo mã mời mới cho nhóm.',
                                                  'Generated a new team invite code.',
                                                )),
                                              ),
                                            );
                                          }
                                        } catch (e) {
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text(context.errorText(ApiErrorParser.parse(e)))),
                                            );
                                          }
                                        }
                                      },
                                icon: Icon(
                                  Icons.autorenew_rounded,
                                  size: 17,
                                  color: (!isOwner && ws.inviteDefaultRole == 'ADMIN')
                                      ? palette.textTertiary
                                      : palette.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                context.tr(
                                  'Vai trò mặc định khi tham gia',
                                  'Default join role',
                                ),
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (isOwner)
                              Container(
                                height: 36,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                decoration: BoxDecoration(
                                  color: palette.glassSurface,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: palette.glassBorder),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: ws.inviteDefaultRole ?? 'MEMBER',
                                    isDense: true,
                                    borderRadius: BorderRadius.circular(10),
                                    dropdownColor: palette.glassSurface,
                                    iconEnabledColor: palette.textSecondary,
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    items: [
                                      DropdownMenuItem(
                                        value: 'MEMBER',
                                        child: Text(context.tr('Thành viên', 'Member')),
                                      ),
                                      DropdownMenuItem(
                                        value: 'ADMIN',
                                        child: Text(context.tr('Phó nhóm', 'Vice Leader')),
                                      ),
                                    ],
                                    onChanged: (v) async {
                                      if (v == null) return;
                                      try {
                                        await team.configureInviteLink(ws.id,
                                            enabled: true, defaultRole: v);
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text(context.tr(
                                                'Đã cập nhật vai trò mặc định cho mã mời.',
                                                'Updated default role for invite link.',
                                              )),
                                            ),
                                          );
                                        }
                                      } catch (e) {
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text(context.errorText(ApiErrorParser.parse(e)))),
                                          );
                                        }
                                      }
                                    },
                                  ),
                                ),
                              )
                            else
                              Container(
                                height: 32,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: palette.primaryBg,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Text(
                                  ws.inviteDefaultRole == 'ADMIN'
                                      ? context.tr('Phó nhóm', 'Vice Leader')
                                      : context.tr('Thành viên', 'Member'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: palette.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        TextField(
          controller: _memberSearchCtrl,
          onChanged: (v) => setState(() => _memberSearch = v),
          decoration: InputDecoration(
            hintText: context.tr(
              'Tìm thành viên theo tên, email, vai trò...',
              'Search members by name, email, role...',
            ),
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            suffixIcon: _memberSearch.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 17),
                    onPressed: () {
                      setState(() {
                        _memberSearchCtrl.clear();
                        _memberSearch = '';
                      });
                      dismissKeyboard(context);
                    },
                  )
                : null,
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),

        ...filteredMembers.map((m) {
          final assigned = issuesByAssignee[m.userId] ?? const <TeamIssueItem>[];
          final done = assigned
              .where((i) =>
                  i.boardStatus == 'DONE' || i.boardStatus == 'ARCHIVED')
              .length;
          final sp = assigned.fold<int>(0, (s, i) => s + (i.storyPoints ?? 0));
          final pct =
              assigned.isEmpty ? 0.0 : done / assigned.length;
          final isMe = myMember != null && m.userId == myMember.userId;
          final canEditRole = isOwner && !isMe && m.role != 'OWNER';
          final canRemoveMember = !isMe &&
              m.role != 'OWNER' &&
              (isOwner || (ws.myRole == 'ADMIN' && m.role == 'MEMBER'));
          final roleLabel = m.role == 'OWNER'
              ? context.tr('Trưởng nhóm', 'Owner')
              : m.role == 'ADMIN'
                  ? context.tr('Phó nhóm', 'Vice Leader')
                  : context.tr('Thành viên', 'Member');

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: palette.glassSurface.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.glassBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SmartAvatar(
                      imageUrl: m.avatarUrl,
                      name: m.fullName,
                      radius: 18,
                      backgroundColor: palette.primaryBg,
                      foregroundColor: palette.primary,
                      fontSize: 14,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  m.fullName,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              if (isMe) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: palette.primaryBg,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    context.tr('Bạn', 'You'),
                                    style: TextStyle(
                                      color: palette.primary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Text('${m.email} • $roleLabel',
                              style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 11.5)),
                        ],
                      ),
                    ),
                    if (canEditRole || canRemoveMember)
                      PopupMenuButton<String>(
                        onSelected: (act) async {
                          try {
                            if (act == 'REMOVE') {
                              final ok = await showSmoothDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: Text(ctx.tr(
                                      'Gỡ ${m.fullName} khỏi nhóm',
                                      'Remove ${m.fullName}')),
                                  content: Text(ctx.tr(
                                    'Bạn có chắc muốn gỡ ${m.fullName} khỏi "${ws.name}"? Toàn bộ công việc đang giao cho họ sẽ tự động chuyển về Backlog và bỏ phân công.',
                                    'Remove ${m.fullName} from "${ws.name}"? All unfinished tasks assigned to them will be unassigned and moved to Backlog.',
                                  )),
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
                                      child: Text(ctx.tr('Gỡ thành viên', 'Remove')),
                                    ),
                                  ],
                                ),
                              );
                              if (ok != true) return;
                              await team.removeMember(ws.id, m.userId);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(context.tr(
                                      'Đã gỡ ${m.fullName} và chuyển việc đang giao về Backlog.',
                                      'Removed ${m.fullName} and moved assigned tasks to Backlog.',
                                    )),
                                  ),
                                );
                              }
                            } else if (act == 'TRANSFER') {
                              final ok = await showSmoothDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: Text(ctx.tr(
                                      'Chuyển quyền Trưởng nhóm',
                                      'Transfer ownership')),
                                  content: Text(ctx.tr(
                                    'Chuyển quyền Trưởng nhóm "${ws.name}" cho ${m.fullName}? Sau khi chuyển, bạn sẽ trở thành Phó nhóm.',
                                    'Transfer ownership of "${ws.name}" to ${m.fullName}? You will become a Vice Leader.',
                                  )),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx, false),
                                      child: Text(ctx.tr('Hủy', 'Cancel')),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: Text(ctx.tr('Chuyển quyền', 'Transfer')),
                                    ),
                                  ],
                                ),
                              );
                              if (ok != true) return;
                              await team.transferOwnership(ws.id, m.userId);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(context.tr(
                                      'Đã chuyển quyền Trưởng nhóm cho ${m.fullName}.',
                                      'Ownership transferred to ${m.fullName}.',
                                    )),
                                  ),
                                );
                              }
                            } else {
                              await team.updateMemberRole(ws.id, m.userId, act);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(context.tr(
                                      'Đã cập nhật vai trò cho ${m.fullName}.',
                                      'Updated role for ${m.fullName}.',
                                    )),
                                  ),
                                );
                              }
                            }
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(context.errorText(ApiErrorParser.parse(e)))),
                              );
                            }
                          }
                        },
                        itemBuilder: (_) => [
                          if (canEditRole && m.role != 'ADMIN')
                            PopupMenuItem(
                                value: 'ADMIN',
                                child: Text(context.tr(
                                    'Đặt làm Phó nhóm', 'Make Vice Leader'))),
                          if (canEditRole && m.role != 'MEMBER')
                            PopupMenuItem(
                                value: 'MEMBER',
                                child: Text(context.tr(
                                    'Đặt làm Thành viên', 'Make Member'))),
                          if (canEditRole)
                            PopupMenuItem(
                                value: 'TRANSFER',
                                child: Text(context.tr(
                                    'Chuyển quyền Trưởng nhóm',
                                    'Transfer ownership'))),
                          if (canRemoveMember)
                            PopupMenuItem(
                              value: 'REMOVE',
                              child: Text(
                                  context.tr('Gỡ khỏi nhóm', 'Remove from team'),
                                  style: TextStyle(color: palette.danger)),
                            ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(
                          'Khối lượng: $done/${assigned.length} việc xong • $sp SP',
                          'Workload: $done/${assigned.length} done • $sp SP',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: palette.textSecondary, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${(pct * 100).round()}%',
                      style: TextStyle(
                        color: palette.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: pct,
                    minHeight: 6,
                    color: palette.primary,
                    backgroundColor:
                        palette.glassBorder.withValues(alpha: 0.4),
                  ),
                ),
              ],
            ),
          );
        }),

        if (myMember != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
                foregroundColor: palette.danger,
                side: BorderSide(color: palette.danger.withValues(alpha: 0.45))),
            onPressed: () async {
              final isSoleMember = isOwner && ws.members.length <= 1;
              final ok = await showSmoothDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(ctx.tr('Rời nhóm làm việc', 'Leave team')),
                  content: Text(
                    isSoleMember
                        ? ctx.tr(
                            'Bạn là thành viên duy nhất trong "${ws.name}". Rời nhóm sẽ xóa vĩnh viễn không gian nhóm này.',
                            'You are the only member of "${ws.name}". Leaving will permanently delete this team workspace.',
                          )
                        : isOwner
                            ? ctx.tr(
                                'Bạn có chắc muốn rời khỏi "${ws.name}"? Quyền Trưởng nhóm sẽ tự động chuyển cho thành viên kế tiếp và toàn bộ công việc đang giao cho bạn sẽ được chuyển về Backlog.',
                                'Leave "${ws.name}"? Ownership will automatically transfer to the next member and all your assigned unfinished tasks will move to Backlog.',
                              )
                            : ctx.tr(
                                'Bạn có chắc muốn rời khỏi "${ws.name}"? Toàn bộ công việc đang giao cho bạn sẽ tự động chuyển về Backlog và bỏ phân công.',
                                'Leave "${ws.name}"? All unfinished tasks assigned to you will be unassigned and moved to Backlog.',
                              ),
                  ),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(ctx.tr('Hủy', 'Cancel'))),
                    FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: AppColors.dangerFill,
                          foregroundColor: Colors.white),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(isSoleMember
                          ? ctx.tr('Rời & xóa nhóm', 'Leave & delete')
                          : ctx.tr('Rời nhóm', 'Leave team')),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                try {
                  await team.removeMember(ws.id, myMember.userId);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(context.tr(
                          'Bạn đã rời khỏi nhóm "${ws.name}".',
                          'You left "${ws.name}".',
                        )),
                      ),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(context.errorText(ApiErrorParser.parse(e)))),
                    );
                  }
                }
              }
            },
            icon: const Icon(Icons.exit_to_app_rounded),
            label: Text(
                context.tr('Rời khỏi nhóm này', 'Leave this team')),
          ),
        ],

        // Chú giải 3 vai trò trong nhóm (Đồng bộ Web Members Tab)
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: palette.glassSurface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _roleLegendRow(
                dotColor: palette.primary,
                role: context.tr('Trưởng nhóm', 'Owner'),
                desc: context.tr(
                  'Toàn quyền quản lý dự án, phân quyền Phó nhóm, chuyển nhượng và xóa nhóm.',
                  'Full project control, assign vice leaders, transfer ownership, and delete the team.',
                ),
                palette: palette,
              ),
              const SizedBox(height: 10),
              _roleLegendRow(
                dotColor: palette.purple,
                role: context.tr('Phó nhóm', 'Vice Leader'),
                desc: context.tr(
                  'Sửa thông tin dự án, mời/gỡ thành viên, bật liên kết mời và quản lý công việc.',
                  'Edit project details, invite/remove members, manage invite links, and manage issues.',
                ),
                palette: palette,
              ),
              const SizedBox(height: 10),
              _roleLegendRow(
                dotColor: palette.info,
                role: context.tr('Thành viên', 'Member'),
                desc: context.tr(
                  'Tạo, kéo thả trạng thái, checklist AI và bình luận công việc nhóm.',
                  'Create issues, update statuses, use AI checklists, and comment on team issues.',
                ),
                palette: palette,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _roleLegendRow({
    required Color dotColor,
    required String role,
    required String desc,
    required SmartTaskPalette palette,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Text(
              role,
              style: TextStyle(
                color: palette.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Text(
            desc,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 11.5,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }

  Widget _issueCard(
    TeamWorkspaceSummary ws,
    TeamIssueItem issue,
    TeamProvider team,
    SmartTaskPalette palette, {
    bool hasConflict = false,
    bool showInlineControls = false,
  }) {
    final isDone = issue.boardStatus == 'DONE';
    final prioColor = issue.priority == 'URGENT'
        ? palette.danger
        : issue.priority == 'HIGH'
            ? palette.warning
            : palette.primary;
    final dueDt = DateTimeUtils.parseIsoToLocal(issue.dueDate);
    final nowClean =
        DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final dueClean =
        dueDt != null ? DateTime(dueDt.year, dueDt.month, dueDt.day) : null;
    final isOverdue =
        !isDone && dueClean != null && dueClean.isBefore(nowClean);
    final isDueToday = !isDone && dueClean != null && dueClean == nowClean;

    return GestureDetector(
      onTap: () => showTeamIssueModal(context, workspace: ws, issue: issue),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: palette.bgMid.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: hasConflict ? palette.warning : palette.glassBorder,
            width: hasConflict ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  issue.issueKey,
                  style: TextStyle(
                    color: palette.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  issue.issueType,
                  style: TextStyle(color: palette.textSecondary, fontSize: 10.5),
                ),
                if (issue.storyPoints != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: palette.purple.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${issue.storyPoints} SP',
                      style: TextStyle(
                        color: palette.purple,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                if (isDone)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () async {
                      try {
                        await team.updateIssue(
                            ws.id, issue.id, {'boardStatus': 'ARCHIVED'});
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.tr(
                                'Đã lưu trữ ${issue.issueKey} vào Công việc đã hoàn thành.',
                                'Archived ${issue.issueKey} to Completed tasks.',
                              )),
                            ),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(context.errorText(ApiErrorParser.parse(e)))),
                          );
                        }
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: palette.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: palette.primary.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.archive_outlined,
                              size: 12, color: palette.primary),
                          const SizedBox(width: 4),
                          Text(
                            context.tr('Lưu trữ', 'Archive'),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: palette.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.more_horiz_rounded, size: 17),
                  onSelected: (nextStatus) async {
                    try {
                      if (nextStatus == 'DELETE') {
                        await team.deleteIssue(ws.id, issue.id);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.tr(
                                'Đã xóa công việc ${issue.issueKey}.',
                                'Deleted ${issue.issueKey}.',
                              )),
                            ),
                          );
                        }
                      } else {
                        await team.updateIssue(
                            ws.id, issue.id, {'boardStatus': nextStatus});
                        if (mounted) {
                          final statusLabel = switch (nextStatus) {
                            'BACKLOG' => 'Backlog',
                            'TODO' => context.tr('Cần làm', 'To Do'),
                            'IN_PROGRESS' =>
                              context.tr('Đang làm', 'In Progress'),
                            'IN_REVIEW' =>
                              context.tr('Chờ duyệt', 'In Review'),
                            'DONE' => context.tr('Hoàn thành', 'Done'),
                            _ => nextStatus,
                          };
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.tr(
                                'Đã chuyển ${issue.issueKey} sang cột $statusLabel.',
                                'Moved ${issue.issueKey} to $statusLabel.',
                              )),
                            ),
                          );
                        }
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(context.errorText(ApiErrorParser.parse(e)))),
                        );
                      }
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                        value: 'BACKLOG', child: Text('Backlog')),
                    const PopupMenuItem(value: 'TODO', child: Text('To Do')),
                    const PopupMenuItem(
                        value: 'IN_PROGRESS', child: Text('In Progress')),
                    const PopupMenuItem(
                        value: 'IN_REVIEW', child: Text('In Review')),
                    const PopupMenuItem(value: 'DONE', child: Text('Done')),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'DELETE',
                      child: Text(context.tr('Xóa issue', 'Delete issue'),
                          style: TextStyle(color: palette.danger)),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              issue.title,
              style: TextStyle(
                color: isDone ? palette.textSecondary : palette.textPrimary,
                decoration: isDone ? TextDecoration.lineThrough : null,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
              ),
            ),
            if (hasConflict)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  context.tr(
                    '⚠️ Trùng khung giờ với công việc khác',
                    '⚠️ Time conflict with another issue',
                  ),
                  style: TextStyle(
                      color: palette.warning,
                      fontSize: 11,
                      fontWeight: FontWeight.w600),
                ),
              ),
            if (issue.startTime != null && issue.startTime!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '🕒 ${_displayScheduleDate(context, issue.startTime)} ${DateTimeUtils.extractHHmm(issue.startTime)}-${DateTimeUtils.extractHHmm(issue.endTime)}',
                style: TextStyle(color: palette.primary, fontSize: 11),
              ),
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: prioColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    AppStrings.of(context).priorityLabel(issue.priority),
                    style: TextStyle(
                        color: prioColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w700),
                  ),
                ),
                if (dueDt != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: (isOverdue
                              ? palette.danger
                              : isDueToday
                                  ? palette.warning
                                  : palette.glassBorder)
                          .withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isOverdue
                          ? context.tr(
                              'Trễ ${dueDt.day}/${dueDt.month}',
                              'Overdue ${dueDt.day}/${dueDt.month}',
                            )
                          : isDueToday
                              ? context.tr('Hạn hôm nay', 'Due today')
                              : context.tr(
                                  'Hạn ${dueDt.day}/${dueDt.month}',
                                  'Due ${dueDt.day}/${dueDt.month}',
                                ),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isOverdue
                            ? palette.danger
                            : isDueToday
                                ? palette.warning
                                : palette.textSecondary,
                      ),
                    ),
                  ),
                if (issue.subtasksCount > 0)
                  Text(
                    '☑ ${issue.completedSubtasksCount}/${issue.subtasksCount}',
                    style:
                        TextStyle(color: palette.textSecondary, fontSize: 11),
                  ),
                if (issue.commentCount > 0)
                  Text(
                    '💬 ${issue.commentCount}',
                    style:
                        TextStyle(color: palette.textSecondary, fontSize: 11),
                  ),
                if (issue.assigneeName != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SmartAvatar(
                        imageUrl: issue.assigneeAvatarUrl,
                        name: issue.assigneeName,
                        radius: 9,
                        backgroundColor: palette.primaryBg,
                        foregroundColor: palette.primary,
                        fontSize: 8.5,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        issue.assigneeName!,
                        style: TextStyle(
                            color: palette.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
              ],
            ),
            if (showInlineControls) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  PopupMenuButton<String>(
                    onSelected: (p) async {
                      try {
                        await team.updateIssue(ws.id, issue.id, {'priority': p});
                        if (mounted) {
                          final prioLabel = switch (p) {
                            'URGENT' => context.tr('Khẩn cấp', 'Urgent'),
                            'HIGH' => context.tr('Cao', 'High'),
                            'MEDIUM' => context.tr('Trung bình', 'Medium'),
                            _ => context.tr('Thấp', 'Low'),
                          };
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.tr(
                                'Đã đổi độ ưu tiên ${issue.issueKey} thành $prioLabel.',
                                'Updated ${issue.issueKey} priority to $prioLabel.',
                              )),
                            ),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(context.errorText(ApiErrorParser.parse(e)))),
                          );
                        }
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                          value: 'URGENT',
                          child: Text(context.tr('Khẩn cấp', 'Urgent'))),
                      PopupMenuItem(
                          value: 'HIGH',
                          child: Text(context.tr('Cao', 'High'))),
                      PopupMenuItem(
                          value: 'MEDIUM',
                          child: Text(context.tr('Trung bình', 'Medium'))),
                      PopupMenuItem(
                          value: 'LOW',
                          child: Text(context.tr('Thấp', 'Low'))),
                    ],
                    child: Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(context.tr('Đổi ưu tiên', 'Priority'),
                          style: TextStyle(
                              fontSize: 10.5, color: palette.textPrimary)),
                    ),
                  ),
                  const SizedBox(width: 6),
                  PopupMenuButton<int>(
                    onSelected: (uid) async {
                      try {
                        final updated = await team.updateIssue(
                          ws.id,
                          issue.id,
                          uid == -1
                              ? {'clearAssignee': true}
                              : {'assigneeId': uid},
                        );
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                uid == -1
                                    ? context.tr(
                                        'Đã bỏ phân công ${updated.issueKey}.',
                                        'Unassigned ${updated.issueKey}.',
                                      )
                                    : context.tr(
                                        'Đã giao ${updated.issueKey} cho ${updated.assigneeName ?? "thành viên"}.',
                                        'Assigned ${updated.issueKey} to ${updated.assigneeName ?? "member"}.',
                                      ),
                              ),
                            ),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(context.errorText(ApiErrorParser.parse(e)))),
                          );
                        }
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                          value: -1,
                          child: Text(context.tr('Bỏ giao', 'Unassign'))),
                      ...ws.members.map((m) => PopupMenuItem(
                          value: m.userId, child: Text(m.fullName))),
                    ],
                    child: Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                          issue.assigneeName ??
                              context.tr('Giao việc', 'Assign'),
                          style: TextStyle(
                              fontSize: 10.5, color: palette.textPrimary)),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _promptScheduleIssueTime(
    TeamWorkspaceSummary ws,
    TeamProvider team,
    TeamIssueItem issue,
    DateTime initialDay,
  ) {
    final palette = context.palette;
    final now = DateTime.now();
    DateTime chosenDate =
        DateTime(initialDay.year, initialDay.month, initialDay.day);
    TimeOfDay startTime = (now.hour == 23 && now.minute >= 59)
        ? const TimeOfDay(hour: 23, minute: 58)
        : TimeOfDay(hour: now.hour, minute: now.minute);
    TimeOfDay endTime = const TimeOfDay(hour: 23, minute: 59);
    bool saving = false;

    String fmtTod(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    showSmoothDialog<void>(
      context: context,
      builder: (dlgCtx) {
        return StatefulBuilder(
          builder: (ctx, setDlg) {
            final startMins = startTime.hour * 60 + startTime.minute;
            final endMins = endTime.hour * 60 + endTime.minute;
            final invalid = endMins <= startMins;

            return AlertDialog(
              backgroundColor: palette.bgTop,
              title: Text(
                ctx.tr('Chọn thời gian xếp lịch', 'Select schedule time'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '[${issue.issueKey}] ${issue.title}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: chosenDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100),
                            );
                            if (picked != null && ctx.mounted) {
                              setDlg(() => chosenDate = picked);
                            }
                          },
                    icon: const Icon(Icons.calendar_today_rounded, size: 15),
                    label: Text(
                      '${ctx.tr("Ngày", "Date")}: ${(ctx.isEn ? MaterialLocalizations.of(ctx).formatShortDate(chosenDate) : DateTimeUtils.formatDateDDMMYYYY(chosenDate))}',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: saving
                              ? null
                              : () async {
                                  final picked = await showTimePicker(
                                    context: ctx,
                                    initialTime: startTime,
                                  );
                                  if (picked != null && ctx.mounted) {
                                    setDlg(() => startTime = picked);
                                  }
                                },
                          icon: const Icon(Icons.schedule_rounded, size: 15),
                          label: Text(fmtTod(startTime)),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Text('–'),
                      ),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: saving
                              ? null
                              : () async {
                                  final picked = await showTimePicker(
                                    context: ctx,
                                    initialTime: endTime,
                                  );
                                  if (picked != null && ctx.mounted) {
                                    setDlg(() => endTime = picked);
                                  }
                                },
                          icon: const Icon(Icons.schedule_rounded, size: 15),
                          label: Text(fmtTod(endTime)),
                        ),
                      ),
                    ],
                  ),
                  if (invalid)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        ctx.tr('Giờ kết thúc phải sau giờ bắt đầu.',
                            'End time must be after start time.'),
                        style: TextStyle(color: palette.danger, fontSize: 12),
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.of(dlgCtx).pop(),
                  child: Text(ctx.tr('Hủy', 'Cancel')),
                ),
                FilledButton(
                  onPressed: (saving || invalid)
                      ? null
                      : () async {
                          setDlg(() => saving = true);
                          try {
                            final dStr =
                                DateTimeUtils.formatDateDDMMYYYY(chosenDate);
                            await team.updateIssue(ws.id, issue.id, {
                              'startTime': DateTimeUtils.normalizeToIsoDateTime(
                                  dStr, fmtTod(startTime)),
                              'endTime': DateTimeUtils.normalizeToIsoDateTime(
                                  dStr, fmtTod(endTime)),
                            });
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(context.tr(
                                    'Đã xếp lịch ${issue.issueKey} vào ngày $dStr (${fmtTod(startTime)}–${fmtTod(endTime)}).',
                                    'Scheduled ${issue.issueKey} on $dStr (${fmtTod(startTime)}–${fmtTod(endTime)}).',
                                  )),
                                ),
                              );
                            }
                            if (dlgCtx.mounted) Navigator.of(dlgCtx).pop();
                          } catch (e) {
                            if (mounted) {
                              showValidationSnackBar(
                                  context, context.errorText(ApiErrorParser.parse(e)));
                            }
                          } finally {
                            if (dlgCtx.mounted) setDlg(() => saving = false);
                          }
                        },
                  child: Text(ctx.tr('Xác nhận', 'Confirm')),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showArchivedIssuesSheet(TeamProvider team, TeamWorkspaceSummary ws) {
    final palette = context.palette;
    final now = DateTime.now();
    final todayClean = DateTime(now.year, now.month, now.day);
    final defaultMonday =
        todayClean.subtract(Duration(days: todayClean.weekday - 1));
    final defaultSunday = defaultMonday.add(const Duration(days: 6));

    DateTime fromDate = defaultMonday;
    DateTime toDate = defaultSunday;
    bool sortDesc = true; // true = Z -> A (mới nhất trước), false = A -> Z

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.bgTop,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Consumer<TeamProvider>(
              builder: (c, liveTeam, _) {
                final allArchived = liveTeam.issues
                    .where((i) => i.boardStatus == 'ARCHIVED')
                    .toList();

                final fromStart =
                    DateTime(fromDate.year, fromDate.month, fromDate.day);
                final toEnd =
                    DateTime(toDate.year, toDate.month, toDate.day, 23, 59, 59);

                final archived = allArchived.where((item) {
                  final dt = DateTimeUtils.parseIsoToLocal(
                      item.updatedAt ?? item.createdAt);
                  if (dt == null) return true;
                  return !dt.isBefore(fromStart) && !dt.isAfter(toEnd);
                }).toList();

                archived.sort((a, b) {
                  final da = DateTimeUtils.parseIsoToLocal(
                          a.updatedAt ?? a.createdAt) ??
                      DateTime.fromMillisecondsSinceEpoch(0);
                  final db = DateTimeUtils.parseIsoToLocal(
                          b.updatedAt ?? b.createdAt) ??
                      DateTime.fromMillisecondsSinceEpoch(0);
                  return sortDesc ? db.compareTo(da) : da.compareTo(db);
                });

                Future<void> pickDate(bool isFrom) async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: isFrom ? fromDate : toDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked == null) return;
                  setSheetState(() {
                    if (isFrom) {
                      fromDate = picked;
                      if (toDate.isBefore(fromDate)) toDate = fromDate;
                    } else {
                      toDate = picked;
                      if (fromDate.isAfter(toDate)) fromDate = toDate;
                    }
                  });
                }

                return SafeArea(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(c).height * 0.78,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.archive_outlined,
                                  size: 20, color: palette.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  c.tr(
                                    'Công việc đã hoàn thành (${archived.length})',
                                    'Completed tasks (${archived.length})',
                                  ),
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.of(sheetCtx).pop(),
                                icon: Icon(Icons.close_rounded,
                                    color: palette.textSecondary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => pickDate(true),
                                icon: const Icon(Icons.calendar_today_rounded,
                                    size: 13),
                                label: Text(
                                  '${c.tr("Từ", "From")}: ${(c.isEn ? MaterialLocalizations.of(c).formatShortDate(fromDate) : DateTimeUtils.formatDateDDMMYYYY(fromDate))}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => pickDate(false),
                                icon: const Icon(Icons.calendar_today_rounded,
                                    size: 13),
                                label: Text(
                                  '${c.tr("Đến", "To")}: ${(c.isEn ? MaterialLocalizations.of(c).formatShortDate(toDate) : DateTimeUtils.formatDateDDMMYYYY(toDate))}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              ActionChip(
                                label: Text(
                                  c.tr('Tuần này', 'This week'),
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                onPressed: () => setSheetState(() {
                                  fromDate = defaultMonday;
                                  toDate = defaultSunday;
                                }),
                              ),
                              ActionChip(
                                avatar: const Icon(Icons.swap_vert_rounded,
                                    size: 15),
                                label: Text(
                                  sortDesc
                                      ? c.tr('Hoàn thành: Z → A', 'Completed: Z → A')
                                      : c.tr('Hoàn thành: A → Z', 'Completed: A → Z'),
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                onPressed: () =>
                                    setSheetState(() => sortDesc = !sortDesc),
                              ),
                            ],
                          ),
                          const Divider(height: 18),
                          if (archived.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 28),
                              child: Text(
                                allArchived.isEmpty
                                    ? c.tr(
                                        'Chưa có công việc nào được lưu trữ. Chuyển công việc sang cột Hoàn thành rồi bấm Lưu trữ để đưa vào đây.',
                                        'No archived tasks yet. Move a task to Done and tap Archive.',
                                      )
                                    : c.tr(
                                        'Không có công việc đã hoàn thành nào trong khoảng ngày đã chọn.',
                                        'No completed tasks in the selected date range.',
                                      ),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: palette.textSecondary,
                                ),
                              ),
                            )
                          else
                            Flexible(
                              child: ListView.separated(
                                shrinkWrap: true,
                                itemCount: archived.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (_, idx) {
                                  final item = archived[idx];
                                  final doneDt = DateTimeUtils.parseIsoToLocal(
                                      item.updatedAt ?? item.createdAt);
                                  final doneLabel = doneDt != null
                                      ? '${doneDt.hour.toString().padLeft(2, '0')}:${doneDt.minute.toString().padLeft(2, '0')} ${(c.isEn ? MaterialLocalizations.of(c).formatShortDate(doneDt) : DateTimeUtils.formatDateDDMMYYYY(doneDt))}'
                                      : '';
                                  return Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color:
                                          palette.bgMid.withValues(alpha: 0.7),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                          color: palette.glassBorder),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: GestureDetector(
                                            onTap: () {
                                              Navigator.of(sheetCtx).pop();
                                              showTeamIssueModal(context,
                                                  workspace: ws, issue: item);
                                            },
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${item.issueKey} · ${item.title}',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 13.5,
                                                    color: palette.textPrimary,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  '${item.assigneeName ?? c.tr("Chưa giao", "Unassigned")} · ${c.isEn ? AppStrings.of(c).priorityLabel(item.priority) : item.priority}${doneLabel.isNotEmpty ? " · $doneLabel" : ""}',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color:
                                                        palette.textSecondary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        TextButton.icon(
                                          onPressed: () async {
                                            try {
                                              await liveTeam.updateIssue(
                                                ws.id,
                                                item.id,
                                                {'boardStatus': 'DONE'},
                                              );
                                              if (mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                    content: Text(context.tr(
                                                      'Đã khôi phục ${item.issueKey} về cột Hoàn thành.',
                                                      'Restored ${item.issueKey} to Done.',
                                                    )),
                                                  ),
                                                );
                                              }
                                            } catch (e) {
                                              if (mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                      content: Text(
                                                          context.errorText(ApiErrorParser.parse(
                                                              e)))),
                                                );
                                              }
                                            }
                                          },
                                          icon: const Icon(
                                              Icons.restore_rounded,
                                              size: 16),
                                          label: Text(
                                              c.tr('Khôi phục', 'Restore')),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

String _displayScheduleDate(BuildContext context, String? iso) {
  final date = DateTimeUtils.parseIsoToLocal(iso);
  return context.isEn && date != null
      ? MaterialLocalizations.of(context).formatShortDate(date)
      : DateTimeUtils.formatIsoToDisplayDate(iso);
}

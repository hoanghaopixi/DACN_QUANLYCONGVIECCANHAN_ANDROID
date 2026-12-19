import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../data/models/team_models.dart';
import '../../../data/services/ai_service.dart';
import '../../../providers/team_provider.dart';
import '../common/smart_network_image.dart';

class TeamAnalyticsPanel extends StatefulWidget {
  const TeamAnalyticsPanel({super.key});

  @override
  State<TeamAnalyticsPanel> createState() => _TeamAnalyticsPanelState();
}

class _TeamAnalyticsPanelState extends State<TeamAnalyticsPanel> {
  Map<String, dynamic>? _teamAiInsight;
  int? _teamAiInsightWsId;
  bool _loadingTeamAiInsight = false;
  String? _error;

  Future<void> _loadTeamAiInsight(
    int workspaceId, {
    bool deepAssist = false,
  }) async {
    if (_loadingTeamAiInsight) return;
    final prompt = context.tr(
      'Phân tích tiến độ, hiệu suất, cân bằng tải và đề xuất cải thiện cho đội nhóm hiện tại.',
      'Analyze progress, productivity, workload balance, and improvement suggestions for the current team.',
    );
    setState(() {
      _loadingTeamAiInsight = true;
      _teamAiInsightWsId = workspaceId;
      _teamAiInsight = null;
      _error = null;
    });
    try {
      final ai = AiService();
      final result = deepAssist
          ? await ai.teamAssist(workspaceId, prompt, autoAssign: false)
          : await ai.teamInsights(workspaceId);
      if (mounted &&
          context.read<TeamProvider>().activeWorkspace?.id == workspaceId) {
        setState(() => _teamAiInsight = result);
      }
    } catch (e) {
      if (mounted &&
          context.read<TeamProvider>().activeWorkspace?.id == workspaceId) {
        setState(() => _error = ApiErrorParser.parse(e));
      }
    } finally {
      if (mounted) setState(() => _loadingTeamAiInsight = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final team = context.watch<TeamProvider>();
    final ws = team.activeWorkspace;
    if (ws == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          context.tr(
            'Chọn hoặc tạo nhóm để xem hiệu suất.',
            'Select or create a team to view performance.',
          ),
        ),
      );
    }
    final issues = team.issues;
    final total = issues.length;
    final doneCount = issues
        .where((i) => i.boardStatus == 'DONE' || i.boardStatus == 'ARCHIVED')
        .length;
    final todoCount = issues
        .where((i) => i.boardStatus == 'TODO' || i.boardStatus == 'BACKLOG')
        .length;
    final inProgressCount = issues
        .where((i) => i.boardStatus == 'IN_PROGRESS')
        .length;
    final inReviewCount = issues
        .where((i) => i.boardStatus == 'IN_REVIEW')
        .length;
    final progressPct = total > 0 ? ((doneCount / total) * 100).round() : 0;
    final totalSp = issues.fold<int>(0, (s, i) => s + (i.storyPoints ?? 0));
    final doneSp = issues
        .where((i) => i.boardStatus == 'DONE' || i.boardStatus == 'ARCHIVED')
        .fold<int>(0, (s, i) => s + (i.storyPoints ?? 0));
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    bool isOverdue(TeamIssueItem i) {
      if (i.boardStatus == 'DONE' ||
          i.boardStatus == 'ARCHIVED' ||
          i.dueDate == null) {
        return false;
      }
      final d = DateTime.tryParse(i.dueDate!);
      if (d == null) return false;
      final local = d.toLocal();
      return DateTime(local.year, local.month, local.day).isBefore(todayStart);
    }

    final overdueCount = issues.where(isOverdue).length;
    final unassignedCount = issues
        .where(
          (i) =>
              i.boardStatus != 'DONE' &&
              i.boardStatus != 'ARCHIVED' &&
              i.assigneeId == null,
        )
        .length;

    final statusRows = [
      (
        context.tr('Cần làm / Backlog', 'To Do / Backlog'),
        todoCount,
        const Color(0xFF64748B),
      ),
      (
        context.tr('Đang làm', 'In Progress'),
        inProgressCount,
        const Color(0xFF3B82F6),
      ),
      (
        context.tr('Chờ duyệt', 'In Review'),
        inReviewCount,
        const Color(0xFFD97706),
      ),
      (context.tr('Hoàn thành', 'Done'), doneCount, const Color(0xFF10B981)),
    ];

    final memberStats =
        ws.members.map((m) {
          final mine = issues.where((i) => i.assigneeId == m.userId).toList();
          final done = mine
              .where(
                (i) => i.boardStatus == 'DONE' || i.boardStatus == 'ARCHIVED',
              )
              .length;
          final active = mine
              .where(
                (i) =>
                    i.boardStatus == 'IN_PROGRESS' ||
                    i.boardStatus == 'IN_REVIEW',
              )
              .length;
          final overdue = mine.where(isOverdue).length;
          final sp = mine.fold<int>(0, (s, i) => s + (i.storyPoints ?? 0));
          final pct = mine.isEmpty ? 0.0 : done / mine.length;
          return (
            member: m,
            total: mine.length,
            done: done,
            active: active,
            overdue: overdue,
            sp: sp,
            pct: pct,
          );
        }).toList()..sort((a, b) {
          final cmpDone = b.done.compareTo(a.done);
          if (cmpDone != 0) return cmpDone;
          return b.total.compareTo(a.total);
        });

    Widget kpiCard({
      required String label,
      required String value,
      required String sub,
      required IconData icon,
      required Color accent,
    }) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.glassSurface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.glassBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
                Icon(icon, size: 16, color: accent),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: palette.textSecondary),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        12,
        4,
        12,
        MediaQuery.viewPaddingOf(context).bottom + 16,
      ),
      children: [
        if (_error != null)
          Text(
            context.errorText(_error!),
            style: TextStyle(color: palette.danger),
          ),
        // 2x2 KPI Grid
        Row(
          children: [
            Expanded(
              child: kpiCard(
                label: context.tr('Tỷ lệ hoàn thành', 'Completion'),
                value: '$progressPct%',
                sub: '$doneCount/$total ${context.tr("việc", "issues")}',
                icon: Icons.track_changes_rounded,
                accent: const Color(0xFF10B981),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: kpiCard(
                label: context.tr('Đang triển khai', 'In Flight'),
                value: '${inProgressCount + inReviewCount}',
                sub: context.tr(
                  '$inProgressCount đang làm · $inReviewCount chờ duyệt',
                  '$inProgressCount active · $inReviewCount review',
                ),
                icon: Icons.trending_up_rounded,
                accent: const Color(0xFF3B82F6),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: kpiCard(
                label: context.tr('Khối lượng SP', 'Story Points'),
                value: '$doneSp/$totalSp SP',
                sub: context.tr(
                  '${issues.where((i) => i.startTime != null && i.startTime!.isNotEmpty).length} việc đã xếp khung giờ',
                  '${issues.where((i) => i.startTime != null && i.startTime!.isNotEmpty).length} scheduled issues',
                ),
                icon: Icons.bar_chart_rounded,
                accent: palette.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: kpiCard(
                label: context.tr('Cần chú ý', 'Attention'),
                value: '$overdueCount',
                sub: context.tr(
                  '$overdueCount quá hạn · $unassignedCount chưa giao',
                  '$overdueCount overdue · $unassignedCount unassigned',
                ),
                icon: Icons.warning_amber_rounded,
                accent: overdueCount > 0
                    ? palette.danger
                    : const Color(0xFFD97706),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Đánh giá từ Trợ lý AI Đội nhóm
        Builder(
          builder: (ctx) {
            if (_teamAiInsightWsId != ws.id && !_loadingTeamAiInsight) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted &&
                    context.read<TeamProvider>().activeWorkspace?.id == ws.id) {
                  _loadTeamAiInsight(ws.id);
                }
              });
            }
            final insight = _teamAiInsightWsId == ws.id ? _teamAiInsight : null;
            final aiMsg = insight?['aiMessage']?.toString() ?? '';
            final risks =
                (insight?['riskAlerts'] as List?)
                    ?.map((e) => e.toString())
                    .where((e) => e.trim().isNotEmpty)
                    .toList() ??
                const <String>[];
            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: palette.primary.withValues(alpha: 0.32),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 16,
                        color: palette.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        ctx.tr('Đánh giá từ Trợ lý AI', 'AI Assistant Review'),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _loadingTeamAiInsight
                            ? null
                            : () => _loadTeamAiInsight(ws.id, deepAssist: true),
                        icon: _loadingTeamAiInsight
                            ? const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded, size: 15),
                        label: Text(
                          ctx.tr('Phân tích AI', 'Analyze'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_loadingTeamAiInsight && aiMsg.isEmpty)
                    Text(
                      ctx.tr(
                        'Đang phân tích hiệu suất đội nhóm...',
                        'Analyzing team performance...',
                      ),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: palette.textSecondary,
                      ),
                    )
                  else if (aiMsg.isNotEmpty) ...[
                    Text(
                      aiMsg,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (risks.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ...risks.map(
                        (r) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 14,
                                color: palette.warning,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  r,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ] else
                    Text(
                      ctx.tr(
                        'Bấm Phân tích AI để xem đánh giá tiến độ và gợi ý cân bằng tải.',
                        'Tap Analyze to get AI progress review and workload tips.',
                      ),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: palette.textSecondary,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 14),

        // Status distribution card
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      context.tr('Phân bổ công việc nhóm', 'Work Distribution'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '$total ${context.tr("việc", "issues")}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...statusRows.map((row) {
                final pct = total > 0 ? row.$2 / total : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: row.$3,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Flexible(
                                  child: Text(
                                    row.$1,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '${row.$2} (${(pct * 100).round()}%)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 7,
                          color: row.$3,
                          backgroundColor: palette.glassBorder.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const Divider(height: 22),
              Text(
                context.tr('THEO ĐỘ ƯU TIÊN', 'BY PRIORITY'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final item in [
                    ('URGENT', context.tr('Khẩn cấp', 'Urgent')),
                    ('HIGH', context.tr('Cao', 'High')),
                    ('MEDIUM', context.tr('Trung bình', 'Medium')),
                    ('LOW', context.tr('Thấp', 'Low')),
                  ])
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        '${item.$2}  ${issues.where((i) => i.priority == item.$1).length}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                context.tr('THEO LOẠI CÔNG VIỆC', 'BY ISSUE TYPE'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final item in [
                    ('TASK', 'Task'),
                    ('STORY', 'Story'),
                    ('BUG', 'Bug'),
                    ('MEETING', context.tr('Họp nhóm', 'Meeting')),
                  ])
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        '${item.$2}  ${issues.where((i) => i.issueType == item.$1).length}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Member performance leaderboard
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      context.tr(
                        'Hiệu suất theo thành viên',
                        'Member Performance',
                      ),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '${ws.members.length} ${context.tr("người", "members")}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...memberStats.map((entry) {
                final m = entry.member;
                final roleLabel = m.role == 'OWNER'
                    ? context.tr('Trưởng nhóm', 'Owner')
                    : m.role == 'ADMIN'
                    ? context.tr('Phó nhóm', 'Vice Leader')
                    : context.tr('Thành viên', 'Member');
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        SmartAvatar(
                          imageUrl: m.avatarUrl,
                          name: m.fullName,
                          radius: 17,
                          backgroundColor: palette.primaryBg,
                          foregroundColor: palette.primary,
                          fontSize: 13,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      m.fullName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${(entry.pct * 100).round()}%',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: palette.primary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: entry.pct,
                                  minHeight: 5,
                                  color: entry.pct >= 1.0 && entry.total > 0
                                      ? const Color(0xFF10B981)
                                      : palette.primary,
                                  backgroundColor: palette.glassBorder
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$roleLabel · ${entry.done}/${entry.total} ${context.tr("xong", "done")}'
                                '${entry.active > 0 ? " · ${entry.active} ${context.tr("đang xử lý", "active")}" : ""}'
                                '${entry.sp > 0 ? " · ${entry.sp} SP" : ""}'
                                '${entry.overdue > 0 ? " · ${entry.overdue} ${context.tr("quá hạn", "overdue")}" : ""}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: entry.overdue > 0
                                      ? palette.danger
                                      : palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }
}

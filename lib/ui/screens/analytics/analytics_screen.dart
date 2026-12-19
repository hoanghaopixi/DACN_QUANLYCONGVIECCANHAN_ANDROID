import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/localization/productivity_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../data/models/productivity_models.dart';
import '../../../providers/task_provider.dart';
import '../../widgets/common/app_background.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  DateTime _selectedDate = DateTime.now();
  int _taskTabIndex = 0; // 0 = completed, 1 = pending

  bool get _isToday =>
      DateTimeUtils.formatDateYYYYMMDD(_selectedDate) ==
      DateTimeUtils.formatDateYYYYMMDD(DateTime.now());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
    });
  }

  void _load() {
    if (!mounted) return;
    context.read<TaskProvider>().loadProductivityReport(
      date: DateTimeUtils.formatDateYYYYMMDD(_selectedDate),
    );
  }

  void _changeDate(DateTime next) {
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final nextOnly = DateTime(next.year, next.month, next.day);
    if (nextOnly.isAfter(todayOnly)) return;
    setState(() => _selectedDate = nextOnly);
    _load();
  }

  String _formatDuration(int minutes, bool isEn) {
    final mUnit = isEn ? 'm' : 'p';
    if (minutes >= 60) {
      final h = minutes ~/ 60;
      final m = minutes % 60;
      return m > 0 ? '${h}h $m$mUnit' : '${h}h';
    }
    return '$minutes$mUnit';
  }

  String _formatOnTime(double rate) {
    final normalized = rate.clamp(0.0, 100.0);
    return normalized % 1 == 0
        ? '${normalized.round()}%'
        : '${normalized.toStringAsFixed(1)}%';
  }

  Color _categoryColor(String name) {
    switch (name) {
      case 'Công việc':
        return const Color(0xFF74678D);
      case 'Học tập':
        return const Color(0xFF527CA0);
      case 'Sức khỏe':
        return const Color(0xFF4F806B);
      case 'Giải trí':
        return const Color(0xFFA47743);
      default:
        return AppColors.emeraldPrimary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final report = tp.productivityReport;
    final selectedYmd = DateTimeUtils.formatDateYYYYMMDD(_selectedDate);
    final todayYmd = DateTimeUtils.formatDateYYYYMMDD(DateTime.now());

    final isEn = context.isEn;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            context.tr('Báo cáo năng suất', 'Productivity Report'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          actions: [
            if (!_isToday)
              TextButton(
                onPressed: () => _changeDate(DateTime.now()),
                child: Text(
                  context.tr('Hôm nay', 'Today'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
        body: tp.isLoadingProductivity && report == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: () =>
                    context.read<TaskProvider>().loadProductivityReport(
                      date: DateTimeUtils.formatDateYYYYMMDD(_selectedDate),
                      refresh: true,
                    ),
                child: report == null
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          16,
                          80,
                          16,
                          28 + bottomInset,
                        ),
                        children: [
                          Center(
                            child: OutlinedButton(
                              onPressed: _load,
                              child: Text(
                                context.tr('Tải báo cáo', 'Load report'),
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          16,
                          8,
                          16,
                          28 + bottomInset,
                        ),
                        children: [
                          // Date Stepper Header
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: palette.glassSurface.withValues(
                                alpha: 0.92,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: palette.glassBorder),
                            ),
                            child: Row(
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _changeDate(
                                    _selectedDate.subtract(
                                      const Duration(days: 1),
                                    ),
                                  ),
                                  tooltip: context.tr(
                                    'Ngày trước',
                                    'Previous day',
                                  ),
                                  icon: const Icon(Icons.chevron_left_rounded),
                                ),
                                Expanded(
                                  child: InkWell(
                                    onTap: () async {
                                      final picked = await showDatePicker(
                                        context: context,
                                        initialDate: _selectedDate,
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime.now(),
                                      );
                                      if (mounted && picked != null)
                                        _changeDate(picked);
                                    },
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.calendar_today_rounded,
                                          size: 15,
                                          color: palette.primary,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '${DateTimeUtils.weekdayShort(_selectedDate, isEnglish: isEn)}, ${DateTimeUtils.formatDisplayDate(_selectedDate, isEnglish: isEn)}',
                                          style: TextStyle(
                                            color: palette.textPrimary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        if (_isToday) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: palette.primaryBg,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              context.tr('Hôm nay', 'Today'),
                                              style: TextStyle(
                                                color: palette.primary,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: _isToday
                                      ? null
                                      : () => _changeDate(
                                          _selectedDate.add(
                                            const Duration(days: 1),
                                          ),
                                        ),
                                  tooltip: context.tr('Ngày sau', 'Next day'),
                                  icon: const Icon(Icons.chevron_right_rounded),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Score Banner (Nordic Sage Gradient đồng bộ Web)
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [palette.primary, palette.primaryDark],
                              ),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _isToday
                                            ? context.tr(
                                                'Điểm Năng Suất Hôm Nay',
                                                "Today's Productivity Score",
                                              )
                                            : context.tr(
                                                'Điểm Năng Suất Ngày ${DateTimeUtils.formatDisplayDate(_selectedDate, isEnglish: isEn)}',
                                                'Productivity Score on ${DateTimeUtils.formatDisplayDate(_selectedDate, isEnglish: isEn)}',
                                              ),
                                        style: TextStyle(
                                          color: palette.onPrimary.withValues(
                                            alpha: 0.78,
                                          ),
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${report.productivityScore}/100',
                                        style: TextStyle(
                                          color: palette.onPrimary,
                                          fontSize: 32,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        report.totalCompletedTasks +
                                                    report.overdueTaskCount >
                                                0
                                            ? context.tr(
                                                '🔥 Chuỗi duy trì: ${report.currentStreakDays} ngày · Đúng hạn ${_formatOnTime(report.onTimeRate)}',
                                                '🔥 Streak: ${report.currentStreakDays} ${report.currentStreakDays == 1 ? 'day' : 'days'} · On-time ${_formatOnTime(report.onTimeRate)}',
                                              )
                                            : context.tr(
                                                '🔥 Chuỗi duy trì: ${report.currentStreakDays} ngày · Chưa phát sinh hạn',
                                                '🔥 Streak: ${report.currentStreakDays} ${report.currentStreakDays == 1 ? 'day' : 'days'} · No deadlines yet',
                                              ),
                                        style: TextStyle(
                                          color: palette.onPrimary,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.insights_rounded,
                                  color: palette.onPrimary,
                                  size: 52,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _kpiCard(
                                context.tr('Hoàn thành', 'Completed'),
                                '${report.totalCompletedTasks}/${report.totalTasks}',
                                report.totalTasks > 0
                                    ? context.tr(
                                        'Đạt ${((report.totalCompletedTasks / report.totalTasks) * 100).round()}% kế hoạch',
                                        '${((report.totalCompletedTasks / report.totalTasks) * 100).round()}% of plan',
                                      )
                                    : context.tr(
                                        'Chưa có đầu việc',
                                        'No tasks',
                                      ),
                                palette.primary,
                                palette,
                              ),
                              const SizedBox(width: 10),
                              _kpiCard(
                                context.tr('Tập trung', 'Focus'),
                                _formatDuration(report.totalFocusMinutes, isEn),
                                context.tr(
                                  '${report.totalFocusSessions} phiên làm việc',
                                  '${report.totalFocusSessions} focus sessions',
                                ),
                                palette.info,
                                palette,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              _kpiCard(
                                context.tr('Kỷ luật đúng hạn', 'On-time rate'),
                                report.totalCompletedTasks +
                                            report.overdueTaskCount >
                                        0
                                    ? _formatOnTime(report.onTimeRate)
                                    : '--',
                                report.totalCompletedTasks +
                                            report.overdueTaskCount ==
                                        0
                                    ? context.tr(
                                        'Chưa có đầu việc đến hạn',
                                        'No due tasks yet',
                                      )
                                    : report.onTimeRate >= 90
                                    ? context.tr(
                                        'Kiểm soát hạn ổn định',
                                        'Steady deadline control',
                                      )
                                    : context.tr(
                                        'Cần cân đối thời lượng',
                                        'Needs better pacing',
                                      ),
                                palette.purple,
                                palette,
                              ),
                              const SizedBox(width: 10),
                              _kpiCard(
                                context.tr('Việc quá hạn', 'Overdue tasks'),
                                '${report.overdueTaskCount}',
                                report.overdueTaskCount > 0
                                    ? context.tr(
                                        'Nên dời lịch xử lý sớm',
                                        'Consider rescheduling soon',
                                      )
                                    : context.tr(
                                        'Không có việc quá hạn',
                                        'No overdue tasks',
                                      ),
                                report.overdueTaskCount > 0
                                    ? palette.danger
                                    : palette.primary,
                                palette,
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // 7-day trend bar chart (interactive tap)
                          if (report.pastWeekTrends.isNotEmpty) ...[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  context.tr(
                                    'Xu hướng 7 ngày gần nhất',
                                    'Last 7 days trend',
                                  ),
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  context.tr(
                                    'Chạm cột để xem ngày đó',
                                    'Tap a bar to view day',
                                  ),
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: palette.glassSurface.withValues(
                                  alpha: 0.92,
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: palette.glassBorder),
                              ),
                              child: SizedBox(
                                height: 145,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: report.pastWeekTrends.map((d) {
                                    final h =
                                        (d.score.clamp(6, 100) / 100.0) * 82;
                                    final isSel = d.date == selectedYmd;
                                    final isTodayCol = d.date == todayYmd;
                                    final barColor = isSel
                                        ? palette.primary
                                        : isTodayCol
                                        ? palette.primary.withValues(
                                            alpha: 0.85,
                                          )
                                        : palette.primary.withValues(
                                            alpha: 0.45,
                                          );

                                    return Expanded(
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () {
                                          final parsed = DateTime.tryParse(
                                            d.date,
                                          );
                                          if (parsed != null)
                                            _changeDate(parsed);
                                        },
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            Text(
                                              '${d.score}',
                                              style: TextStyle(
                                                color: isSel
                                                    ? palette.primary
                                                    : palette.textSecondary,
                                                fontSize: 10.5,
                                                fontWeight: isSel
                                                    ? FontWeight.w800
                                                    : FontWeight.w500,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Container(
                                              width: isSel ? 22 : 18,
                                              height: h,
                                              decoration: BoxDecoration(
                                                color: barColor,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: isSel
                                                    ? Border.all(
                                                        color:
                                                            palette.textPrimary,
                                                        width: 1.5,
                                                      )
                                                    : null,
                                              ),
                                            ),
                                            const SizedBox(height: 5),
                                            Text(
                                              AppStrings.of(context)
                                                  .weekdayShortFromCode(
                                                    d.dayOfWeek,
                                                  ),
                                              style: TextStyle(
                                                color: isSel
                                                    ? palette.primary
                                                    : palette.textPrimary,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              '${d.focusMinutes}${isEn ? 'm' : 'p'}',
                                              style: TextStyle(
                                                color: palette.textSecondary,
                                                fontSize: 9.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // Category Distribution
                          if (report.categoryDistribution.isNotEmpty) ...[
                            Text(
                              context.tr(
                                'Phân bổ theo nhóm',
                                'Distribution by category',
                              ),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _buildCategoryDistribution(report, palette),
                            const SizedBox(height: 16),
                          ],

                          // AI Feedback
                          if ((report.aiFeedback ?? '').isNotEmpty ||
                              (report.aiStrengths ?? '').isNotEmpty ||
                              (report.aiImprovementTips ?? '').isNotEmpty) ...[
                            Text(
                              context.tr(
                                'Nhận xét từ Gemini AI',
                                'Gemini AI Insights',
                              ),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: palette.glassSurface.withValues(
                                  alpha: 0.92,
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: palette.glassBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if ((report.aiFeedback ?? '').isNotEmpty)
                                    Text(
                                      localizeProductivityFeedback(
                                        report.aiFeedback!,
                                        isEnglish: isEn,
                                      ),
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontSize: 13.5,
                                        height: 1.4,
                                      ),
                                    ),
                                  if ((report.aiStrengths ?? '')
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      context.tr(
                                        'Điểm mạnh: ${report.aiStrengths}',
                                        'Strengths: ${localizeProductivityStrengths(report.aiStrengths!, isEnglish: true)}',
                                      ),
                                      style: TextStyle(
                                        color: palette.success,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                  if ((report.aiImprovementTips ?? '')
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      context.tr(
                                        'Gợi ý: ${report.aiImprovementTips}',
                                        'Tips: ${localizeProductivityTips(report.aiImprovementTips!, isEnglish: true)}',
                                      ),
                                      style: TextStyle(
                                        color: palette.warning,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // Daily Task Breakdown
                          _buildTaskBreakdown(report, palette),
                        ],
                      ),
              ),
      ),
    );
  }

  Widget _buildCategoryDistribution(
    ProductivityReport report,
    SmartTaskPalette palette,
  ) {
    final entries = report.categoryDistribution.entries.toList();
    final total = entries.fold<int>(0, (sum, e) => sum + e.value);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.glassSurface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.glassBorder),
      ),
      child: Column(
        children: entries.map((e) {
          final pct = total > 0 ? (e.value / total) : 0.0;
          final color = _categoryColor(e.key);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        AppStrings.of(context).builtInCategoryName(e.key),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Text(
                      context.tr(
                        '${e.value} việc · ${(pct * 100).round()}%',
                        '${e.value} ${e.value == 1 ? 'task' : 'tasks'} · ${(pct * 100).round()}%',
                      ),
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: pct,
                    minHeight: 7,
                    backgroundColor: palette.bgMid,
                    color: color,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTaskBreakdown(
    ProductivityReport report,
    SmartTaskPalette palette,
  ) {
    final isEn = context.isEn;
    final items = _taskTabIndex == 0
        ? report.completedTaskItems
        : report.pendingTaskItems;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.glassSurface.withValues(alpha: 0.92),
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
                  context.tr(
                    'Chi tiết công việc trong ngày',
                    'Daily task breakdown',
                  ),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.calendar_month_rounded, size: 15),
                label: Text(
                  context.tr('Xem lịch', 'View calendar'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: 0,
                label: Text(
                  context.tr(
                    'Đã hoàn thành (${report.completedTaskItems.length})',
                    'Completed (${report.completedTaskItems.length})',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              ButtonSegment(
                value: 1,
                label: Text(
                  context.tr(
                    'Còn lại (${report.pendingTaskItems.length})',
                    'Remaining (${report.pendingTaskItems.length})',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
            selected: {_taskTabIndex},
            onSelectionChanged: (s) => setState(() => _taskTabIndex = s.first),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  _taskTabIndex == 0
                      ? context.tr(
                          'Chưa có công việc nào hoàn thành trong ngày này.',
                          'No tasks completed on this day.',
                        )
                      : context.tr(
                          'Không còn công việc dang dở trong ngày này.',
                          'No pending tasks on this day.',
                        ),
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ),
            )
          else
            ...items.map((item) {
              final tp = context.read<TaskProvider>();
              final isMasked =
                  item.isLocked && !tp.isTaskTemporarilyUnlocked(item.id);
              final catColor = AppTheme.parseHexColor(
                item.categoryColor,
                fallback: palette.primary,
              );
              final readableCatColor = palette.readableAccent(catColor);
              final isDone = _taskTabIndex == 0;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: palette.bgMid.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.glassBorder),
                ),
                child: Row(
                  children: [
                    Icon(
                      isDone
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 18,
                      color: isDone ? palette.primary : palette.textSecondary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMasked
                                ? context.tr(
                                    '🔒 Công việc riêng tư',
                                    '🔒 Private task',
                                  )
                                : item.title,
                            style: TextStyle(
                              color: isMasked
                                  ? palette.textSecondary
                                  : palette.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: readableCatColor.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  item.categoryName.isEmpty
                                      ? context.tr('Chung', 'General')
                                      : AppStrings.of(context)
                                            .builtInCategoryName(
                                              item.categoryName,
                                            ),
                                  style: TextStyle(
                                    color: readableCatColor,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                '${item.dueTimeStr} · ${item.durationMinutes}${isEn ? 'm' : 'p'}',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _kpiCard(
    String title,
    String value,
    String subtitle,
    Color color,
    SmartTaskPalette palette,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.glassSurface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.glassBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: palette.textSecondary, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/notification_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../data/models/notification_models.dart';
import '../../../providers/notification_provider.dart';
import '../../widgets/common/app_animations.dart';
import '../../widgets/common/app_background.dart';
import '../../widgets/task/schedule_invitations_modal.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _filter = 'ALL'; // ALL | UNREAD | ai | alert

  Color _typeColor(String type, SmartTaskPalette palette) {
    if (type == 'alert') return palette.danger;
    if (type == 'ai') return palette.purple;
    if (type == 'success') return palette.success;
    return palette.warning;
  }

  void _openDetail(NotificationModel n, NotificationProvider np) {
    if (n.id != null && !n.isRead) {
      np.markAsRead(n.id!);
    }
    final textLower = '${n.title} ${n.message ?? ''}'.toLowerCase();
    if (textLower.contains('lời mời') || textLower.contains('chia sẻ lịch')) {
      showScheduleInvitationsModal(context);
      return;
    }

    final palette = context.palette;
    final color = _typeColor(n.type, palette);
    showSmoothBottomSheet(
      context: context,
      builder: (ctx) {
        final display = notificationText(n, isEnglish: ctx.isEn);
        final media = MediaQuery.of(ctx);
        final bottomInset = media.viewInsets.bottom + media.padding.bottom;
        return Container(
          decoration: BoxDecoration(
            color: palette.glassSurface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    n.type == 'ai'
                        ? Icons.auto_awesome_rounded
                        : Icons.notifications_active_rounded,
                    color: color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        display.title,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        DateTimeUtils.formatTimeAgo(
                          n.createdAt,
                          isEnglish: ctx.isEn,
                        ),
                        style: TextStyle(
                            color: palette.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if ((n.message ?? '').isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                display.message!,
                style: TextStyle(
                    color: palette.textPrimary, fontSize: 14, height: 1.4),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (n.id != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: palette.danger),
                    onPressed: () {
                      np.deleteNotification(n.id!);
                      Navigator.pop(ctx);
                      showValidationSnackBar(
                        context,
                        context.tr(
                          'Đã xóa thông báo.',
                          'Notification deleted.',
                        ),
                        isError: false,
                      );
                    },
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: Text(ctx.tr('Xóa', 'Delete')),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(ctx.tr('Đóng', 'Close')),
                ),
              ],
            ),
          ],
        ),
      );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final np = context.watch<NotificationProvider>();

    final filtered = np.notifications.where((n) {
      if (_filter == 'UNREAD') return !n.isRead;
      if (_filter == 'ai') return n.type == 'ai';
      if (_filter == 'alert') return n.type == 'alert';
      return true;
    }).toList();

    final canPop = Navigator.canPop(context);

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Row(
                  children: [
                    if (canPop) ...[
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: context.tr('Quay lại', 'Back'),
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 20,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Text(
                        context.tr('Thông báo', 'Notifications'),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TapScaleEffect(
                      pressedScale: 0.94,
                      enabled: np.unreadCount > 0,
                      child: SizedBox(
                        height: 40,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: np.unreadCount == 0
                              ? null
                              : () => np.markAllAsRead(),
                          child: Text(
                            context.tr('Đọc hết', 'Read all'),
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: context.tr(
                        'Xóa tất cả thông báo',
                        'Clear all notifications',
                      ),
                      onPressed: np.notifications.isEmpty
                          ? null
                          : () async {
                              final ok = await showSmoothDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: Text(ctx.tr(
                                    'Xóa tất cả thông báo',
                                    'Clear all notifications',
                                  )),
                                  content: Text(ctx.tr(
                                    'Bạn có chắc muốn dọn sạch toàn bộ thông báo không?',
                                    'Are you sure you want to clear all notifications?',
                                  )),
                                  actions: [
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: Text(ctx.tr('Hủy', 'Cancel'))),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.dangerFill,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: Text(ctx.tr(
                                        'Xóa hết',
                                        'Clear all',
                                      )),
                                    ),
                                  ],
                                ),
                              );
                              if (ok == true) await np.clearAll();
                            },
                      icon: Icon(
                        Icons.delete_sweep_outlined,
                        size: 22,
                        color: np.notifications.isEmpty
                            ? palette.textTertiary
                            : palette.danger,
                      ),
                    ),
                  ],
                ),
              ),

            // Filter chips
            HorizontalFadeEdge(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    for (final f in [
                      (
                        'ALL',
                        context.tr(
                          'Tất cả (${np.notifications.length})',
                          'All (${np.notifications.length})',
                        )
                      ),
                      (
                        'UNREAD',
                        context.tr(
                          'Chưa đọc (${np.unreadCount})',
                          'Unread (${np.unreadCount})',
                        )
                      ),
                      ('ai', 'AI'),
                      ('alert', context.tr('Cảnh báo', 'Alerts')),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label:
                              Text(f.$2, style: const TextStyle(fontSize: 12)),
                          selected: _filter == f.$1,
                          selectedColor:
                              palette.primary.withValues(alpha: 0.2),
                          onSelected: (_) => setState(() => _filter = f.$1),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // Pending schedule invitations banner (smooth in/out)
            SmoothExpandable(
              expanded: np.pendingInvitationCount > 0,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TapScaleEffect(
                  pressedScale: 0.98,
                  onTap: () => showScheduleInvitationsModal(context),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: palette.primary.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.mail_rounded, color: palette.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            context.tr(
                              'Bạn có ${np.pendingInvitationCount} lời mời tham gia lịch trình đang chờ phản hồi',
                              np.pendingInvitationCount == 1
                                  ? 'You have one pending schedule invitation'
                                  : 'You have ${np.pendingInvitationCount} pending schedule invitations',
                            ),
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            Expanded(
              child: RefreshIndicator(
                onRefresh: () => np.fetchAll(evaluate: true, silent: false),
                child: SmoothAnimatedSwitcher(
                  child: np.isLoading
                      ? const Center(
                          key: ValueKey('notif_loading'),
                          child: CircularProgressIndicator(),
                        )
                      : filtered.isEmpty
                          ? ListView(
                              key: ValueKey('notif_empty_$_filter'),
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(
                                32,
                                32,
                                32,
                                (MediaQuery.paddingOf(context).bottom > 0
                                        ? MediaQuery.paddingOf(context).bottom
                                        : 96.0) +
                                    36.0,
                              ),
                              children: [
                                const SizedBox(height: 60),
                                Icon(Icons.notifications_none_rounded,
                                    size: 56, color: palette.textSecondary),
                                const SizedBox(height: 10),
                                Center(
                                  child: Text(
                                    _filter == 'ALL'
                                        ? context.tr(
                                            'Chưa có thông báo nào.',
                                            'No notifications yet.',
                                          )
                                        : context.tr(
                                            'Không có thông báo khớp bộ lọc.',
                                            'No notifications match this filter.',
                                          ),
                                    style:
                                        TextStyle(color: palette.textSecondary),
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              key: ValueKey('notif_list_$_filter'),
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(
                                16,
                                4,
                                16,
                                (MediaQuery.paddingOf(context).bottom > 0
                                        ? MediaQuery.paddingOf(context).bottom
                                        : 96.0) +
                                    36.0,
                              ),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, i) {
                                final n = filtered[i];
                                final display = notificationText(n, isEnglish: context.isEn);
                                final color = _typeColor(n.type, palette);

                              return Dismissible(
                                key: ValueKey('notif_${n.id ?? i}'),
                                direction: DismissDirection.endToStart,
                                background: Container(
                                  alignment: Alignment.centerRight,
                                  padding: const EdgeInsets.only(right: 18),
                                  decoration: BoxDecoration(
                                    color: AppColors.dangerFill,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Icon(Icons.delete_outline,
                                      color: Colors.white),
                                ),
                                onDismissed: (_) {
                                  if (n.id != null) {
                                    np.deleteNotification(n.id!);
                                  }
                                },
                                child: InkWell(
                                  onTap: () => _openDetail(n, np),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    padding: const EdgeInsets.all(13),
                                    decoration: BoxDecoration(
                                      color: palette.glassSurface.withValues(
                                          alpha: n.isRead ? 0.78 : 0.96),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: n.isRead
                                            ? palette.glassBorder
                                            : color.withValues(alpha: 0.55),
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color:
                                                color.withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: Icon(
                                            n.type == 'ai'
                                                ? Icons.auto_awesome_rounded
                                                : Icons
                                                    .notifications_active_rounded,
                                            size: 18,
                                            color: color,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      display.title,
                                                      style: TextStyle(
                                                        color:
                                                            palette.textPrimary,
                                                        fontWeight: n.isRead
                                                            ? FontWeight.w600
                                                            : FontWeight.w700,
                                                        fontSize: 13.5,
                                                      ),
                                                    ),
                                                  ),
                                                  if (!n.isRead)
                                                    Container(
                                                      width: 8,
                                                      height: 8,
                                                      decoration: BoxDecoration(
                                                          color: color,
                                                          shape:
                                                              BoxShape.circle),
                                                    ),
                                                ],
                                              ),
                                              if ((n.message ?? '').isNotEmpty)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 4),
                                                  child: Text(
                                                    display.message!,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                        color: palette
                                                            .textSecondary,
                                                        fontSize: 12.5),
                                                  ),
                                                ),
                                              const SizedBox(height: 4),
                                              Text(
                                                DateTimeUtils.formatTimeAgo(
                                                  n.createdAt,
                                                  isEnglish: context.isEn,
                                                ),
                                                style: TextStyle(
                                                    color:
                                                        palette.textSecondary,
                                                    fontSize: 11),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/api_error_parser.dart';
import '../../../../data/models/preference_models.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/task_provider.dart';
import '../../../widgets/common/app_animations.dart';
import '../../../widgets/common/app_background.dart';

class NotificationSettingsPage extends StatelessWidget {
  const NotificationSettingsPage({super.key});

  Future<void> _updateWithFeedback(
      BuildContext context, TaskProvider tp, UserPreferenceModel next) async {
    final ok = await tp.updatePreferences(next);
    if (!ok && context.mounted) {
      showValidationSnackBar(
        context,
        tp.errorMessage == null ? context.tr(
              'Không thể lưu thiết lập thông báo.',
              'Could not save notification preferences.',
            ) : context.errorText(tp.errorMessage!),
      );
    }
  }

  Future<void> _pickTime(BuildContext context, String current,
      ValueChanged<String> onPicked) async {
    final parts = current.split(':');
    final parsedHour =
        parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 22) : 22;
    final parsedMinute =
        parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: parsedHour.clamp(0, 23),
        minute: parsedMinute.clamp(0, 59),
      ),
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      onPicked(
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
    }
  }

  Widget _timeChipTile({
    required SmartTaskPalette palette,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: palette.bgMid.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.glassBorder),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      color: palette.primary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.bedtime_outlined,
                size: 16, color: palette.textSecondary),
          ],
        ),
      ),
    );
  }

  String _digestMessage(BuildContext context, Map<String, dynamic> result) {
    if (!context.isEn) {
      return result['message']?.toString() ?? 'Đã gửi email tổng hợp!';
    }
    final email = result['email']?.toString();
    return switch (result['mailSent']) {
      true when email != null && email.isNotEmpty =>
        'Daily schedule summary email sent to $email.',
      false => 'Email delivery is not enabled yet. A summary preview was generated.',
      _ => 'Summary email sent!',
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final auth = context.watch<AuthProvider>();
    final isEn = tp.isEnglish;
    final pref = tp.preferences;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(isEn ? 'Notifications & Email' : 'Thông báo và email'),
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
              14, 10, 14, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            // 1. Device Notifications + DND combined compact card
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SmoothSwitchTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isEn ? 'Device notifications' : 'Thông báo trên thiết bị',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    subtitle: Text(
                      isEn
                          ? 'Upcoming schedule reminders & overdue alerts'
                          : 'Nhắc lịch trình sắp diễn ra và cảnh báo quá hạn',
                      style: const TextStyle(fontSize: 11.8),
                    ),
                    value: pref.enableDeviceNotifications,
                    onChanged: (v) => _updateWithFeedback(
                      context,
                      tp,
                      pref.copyWith(enableDeviceNotifications: v),
                    ),
                  ),
                  SmoothExpandable(
                    expanded: pref.enableDeviceNotifications,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: DropdownButtonFormField<int>(
                        key: ValueKey<int>(pref.reminderMinutesBefore),
                        initialValue: const [5, 10, 15, 30, 60]
                                .contains(pref.reminderMinutesBefore)
                            ? pref.reminderMinutesBefore
                            : 15,
                        decoration: InputDecoration(
                          labelText: isEn
                              ? 'Remind before start'
                              : 'Nhắc trước giờ bắt đầu',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 10),
                        ),
                        items: const [5, 10, 15, 30, 60]
                            .map((m) => DropdownMenuItem(
                                value: m,
                                child: Text(isEn ? '$m min' : '$m phút')))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            _updateWithFeedback(
                              context,
                              tp,
                              pref.copyWith(reminderMinutesBefore: v),
                            );
                          }
                        },
                      ),
                    ),
                  ),
                  Divider(
                    height: 20,
                    color: palette.glassBorder.withValues(alpha: 0.6),
                  ),
                  Text(
                    isEn
                        ? 'Do Not Disturb (Quiet Hours)'
                        : 'Không làm phiền (Im lặng)',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _timeChipTile(
                          palette: palette,
                          label: isEn ? 'Start' : 'Bắt đầu',
                          value: pref.dndStartTime,
                          onTap: () => _pickTime(context, pref.dndStartTime,
                              (v) {
                            if (v == pref.dndEndTime) {
                              showValidationSnackBar(
                                context,
                                isEn
                                    ? 'Quiet hours start and end times cannot be the same.'
                                    : 'Giờ bắt đầu và kết thúc không làm phiền không được trùng nhau.',
                              );
                              return;
                            }
                            _updateWithFeedback(
                                context, tp, pref.copyWith(dndStartTime: v));
                          }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _timeChipTile(
                          palette: palette,
                          label: isEn ? 'End' : 'Kết thúc',
                          value: pref.dndEndTime,
                          onTap: () =>
                              _pickTime(context, pref.dndEndTime, (v) {
                            if (v == pref.dndStartTime) {
                              showValidationSnackBar(
                                context,
                                isEn
                                    ? 'Quiet hours start and end times cannot be the same.'
                                    : 'Giờ bắt đầu và kết thúc không làm phiền không được trùng nhau.',
                              );
                              return;
                            }
                            _updateWithFeedback(
                                context, tp, pref.copyWith(dndEndTime: v));
                          }),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            if (!auth.emailVerified)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: palette.warning.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: palette.warning.withValues(alpha: 0.42),
                  ),
                ),
                child: Text(
                  isEn
                      ? '⚠️ Verify your email in "Profile & Security" to enable daily morning summary emails.'
                      : '⚠️ Xác thực Email ở mục "Hồ sơ và bảo mật" để bật nhận Email tổng hợp mỗi sáng.',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),

            // 2. Morning Email Summary Card
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SmoothSwitchTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isEn
                          ? 'Daily morning summary email'
                          : 'Email tổng hợp lịch mỗi sáng',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    subtitle: Text(
                      isEn
                          ? 'Send a daily task digest to your inbox'
                          : 'Gửi bản tóm tắt công việc trong ngày qua hộp thư',
                      style: const TextStyle(fontSize: 11.8),
                    ),
                    value: pref.enableMorningSummaryEmail,
                    onChanged: (v) {
                      if (v && !auth.emailVerified) {
                        showValidationSnackBar(
                          context,
                          isEn
                              ? 'Please verify your email in "Profile & Security" first!'
                              : 'Vui lòng xác thực Email ở mục "Hồ sơ và bảo mật" trước khi bật tính năng này!',
                        );
                        return;
                      }
                      _updateWithFeedback(
                        context,
                        tp,
                        pref.copyWith(enableMorningSummaryEmail: v),
                      );
                    },
                  ),
                  SmoothExpandable(
                    expanded: pref.enableMorningSummaryEmail,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _pickTime(
                          context,
                          pref.morningSummaryTime,
                          (v) => _updateWithFeedback(
                            context,
                            tp,
                            pref.copyWith(morningSummaryTime: v),
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: palette.bgMid.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: palette.glassBorder),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                isEn
                                    ? 'Morning email time'
                                    : 'Giờ gửi Email buổi sáng',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                pref.morningSummaryTime,
                                style: TextStyle(
                                  color: palette.primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 40,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        try {
                          final res = await tp.sendDailyDigestNow();
                          if (context.mounted) {
                            showValidationSnackBar(
                              context,
                              _digestMessage(context, res),
                              isError: false,
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            showValidationSnackBar(
                                context, context.errorText(ApiErrorParser.parse(e)));
                          }
                        }
                      },
                      icon: const Icon(Icons.email_outlined, size: 17),
                      label: Text(
                        isEn
                            ? 'Send test summary email now'
                            : 'Gửi thử Email tổng hợp ngay',
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

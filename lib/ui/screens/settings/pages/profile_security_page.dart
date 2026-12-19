import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/task_rules.dart';
import '../../../../data/models/auth_models.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/task_provider.dart';
import '../../../widgets/common/app_animations.dart';
import '../../../widgets/common/app_background.dart';
import '../../../widgets/common/smart_network_image.dart';
import '../../../widgets/common/auth_validation_text.dart';

/// Mở hộp thoại / BottomSheet Đổi mật khẩu gọn gàng từ màn hình Cài đặt hoặc Hồ sơ & Bảo mật.
Future<void> showChangePasswordModal(BuildContext context) {
  return showSmoothBottomSheet<void>(
    context: context,
    builder: (_) => const _ChangePasswordSheet(),
  );
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _oldPwdCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _newPwdCtrl = TextEditingController();
  final _confirmPwdCtrl = TextEditingController();

  bool _hideOld = true;
  bool _hideNew = true;
  bool _hideConfirm = true;
  bool _submitting = false;
  String Function(BuildContext)? _error;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    _usernameCtrl.text = (auth.userEmail ?? '').split('@').first;
  }

  @override
  void dispose() {
    _oldPwdCtrl.dispose();
    _usernameCtrl.dispose();
    _newPwdCtrl.dispose();
    _confirmPwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(AuthProvider auth) async {
    if (_submitting) return;
    setState(() => _error = null);

    if (auth.hasPassword && _oldPwdCtrl.text.isEmpty) {
      setState(() => _error = (ctx) => ctx.tr(
            'Vui lòng nhập mật khẩu hiện tại trước khi đổi mật khẩu.',
            'Please enter your current password first.',
          ));
      return;
    }
    if (!auth.hasPassword && _usernameCtrl.text.trim().isEmpty) {
      setState(() => _error = (ctx) => ctx.tr(
            'Vui lòng nhập tên đăng nhập trước khi thiết lập mật khẩu.',
            'Please enter a username before setting a password.',
          ));
      return;
    }
    final pwdErr = validateNewPasswordRule(_newPwdCtrl.text);
    if (pwdErr != null) {
      setState(() => _error = (ctx) => authValidationText(ctx, pwdErr));
      return;
    }
    if (_confirmPwdCtrl.text != _newPwdCtrl.text) {
      setState(() => _error = (ctx) => ctx.tr(
            'Mật khẩu xác nhận không trùng khớp.',
            'Confirmation password does not match.',
          ));
      return;
    }
    if (auth.hasPassword && _oldPwdCtrl.text == _newPwdCtrl.text) {
      setState(() => _error = (ctx) => ctx.tr(
            'Mật khẩu mới cần khác với mật khẩu hiện tại đang dùng.',
            'New password must differ from your current password.',
          ));
      return;
    }

    setState(() => _submitting = true);
    bool ok;
    if (auth.hasPassword) {
      ok = await auth.changePassword(_oldPwdCtrl.text, _newPwdCtrl.text);
    } else {
      ok = await auth.setInitialPassword(
          _usernameCtrl.text.trim(), _newPwdCtrl.text);
    }
    if (!mounted) return;
    setState(() => _submitting = false);

    if (ok) {
      Navigator.of(context).pop();
      showValidationSnackBar(
        context,
        context.tr(
          'Cập nhật mật khẩu thành công!',
          'Password updated successfully!',
        ),
        isError: false,
      );
    } else {
      final error = auth.errorMessage;
      setState(
        () => _error = (ctx) => error == null
            ? ctx.tr(
              'Không thể cập nhật mật khẩu.',
              'Could not update password.',
            )
            : ctx.errorText(error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = context.watch<AuthProvider>();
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
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: palette.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.lock_reset_rounded,
                      size: 20, color: palette.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Đổi mật khẩu', 'Change password'),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        auth.hasPassword
                            ? context.tr(
                                'Cập nhật mật khẩu bảo vệ tài khoản & ghi chú khóa',
                                'Update the password protecting your account & locked notes',
                              )
                            : context.tr(
                                'Tạo mật khẩu riêng cho tài khoản liên kết Google',
                                'Create a dedicated password for your Google-linked account',
                              ),
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 36,
                  height: 36,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: context.tr('Đóng', 'Close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded,
                        size: 20, color: palette.textSecondary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (auth.hasPassword)
              TextField(
                controller: _oldPwdCtrl,
                obscureText: _hideOld,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  labelText:
                      context.tr('Mật khẩu hiện tại', 'Current password'),
                  prefixIcon: const Icon(Icons.key_rounded, size: 18),
                  suffixIcon: IconButton(
                    tooltip: _hideOld
                        ? context.tr('Hiện mật khẩu', 'Show password')
                        : context.tr('Ẩn mật khẩu', 'Hide password'),
                    onPressed: () => setState(() => _hideOld = !_hideOld),
                    icon: Icon(
                      _hideOld
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 19,
                    ),
                  ),
                ),
              )
            else
              TextField(
                controller: _usernameCtrl,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  labelText: context.tr('Tên đăng nhập', 'Username'),
                  prefixIcon:
                      const Icon(Icons.alternate_email_rounded, size: 18),
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _newPwdCtrl,
              obscureText: _hideNew,
              textInputAction: TextInputAction.next,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                labelText: context.tr(
                  'Mật khẩu mới (8–50 ký tự)',
                  'New password (8–50 chars)',
                ),
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                suffixIcon: IconButton(
                  tooltip: _hideNew
                      ? context.tr('Hiện mật khẩu', 'Show password')
                      : context.tr('Ẩn mật khẩu', 'Hide password'),
                  onPressed: () => setState(() => _hideNew = !_hideNew),
                  icon: Icon(
                    _hideNew
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmPwdCtrl,
              obscureText: _hideConfirm,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(auth),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                labelText: context.tr(
                  'Xác nhận mật khẩu mới',
                  'Confirm new password',
                ),
                prefixIcon:
                    const Icon(Icons.verified_user_outlined, size: 18),
                suffixIcon: IconButton(
                  tooltip: _hideConfirm
                      ? context.tr('Hiện mật khẩu', 'Show password')
                      : context.tr('Ẩn mật khẩu', 'Hide password'),
                  onPressed: () => setState(() => _hideConfirm = !_hideConfirm),
                  icon: Icon(
                    _hideConfirm
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                  ),
                ),
              ),
            ),
            SmoothExpandable(
              expanded: _error != null,
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: palette.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error?.call(context) ?? '',
                    style: TextStyle(
                      color: palette.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton(
                      onPressed:
                          _submitting ? null : () => Navigator.of(context).pop(),
                      child: Text(context.tr('Hủy', 'Cancel'),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 44,
                    child: FilledButton.icon(
                      onPressed: _submitting ? null : () => _submit(auth),
                      icon: _submitting
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: palette.onPrimary,
                              ),
                            )
                          : const Icon(Icons.check_rounded, size: 18),
                      label: Text(
                        _submitting
                            ? context.tr('Đang cập nhật...', 'Updating...')
                            : context.tr('Đổi mật khẩu', 'Change password'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileSecurityPage extends StatefulWidget {
  const ProfileSecurityPage({super.key});

  @override
  State<ProfileSecurityPage> createState() => _ProfileSecurityPageState();
}

class _ProfileSecurityPageState extends State<ProfileSecurityPage> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailOtpCtrl = TextEditingController();
  int? _revokingSessionId;
  bool _isRevokingOthers = false;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    _nameCtrl.text = auth.userName ?? '';
    _phoneCtrl.text = auth.userPhone ?? '';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      auth.loadActiveSessions();
      context.read<TaskProvider>().loadMediaHistory();
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailOtpCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final picker = ImagePicker();
    final img = await picker.pickImage(source: ImageSource.gallery);
    if (img == null || !mounted) return;
    final auth = context.read<AuthProvider>();
    final uploadedUrl = await auth.uploadAvatar(img.path, img.name);
    final ok = uploadedUrl != null && uploadedUrl.isNotEmpty;
    if (mounted) {
      if (ok) {
        context.read<TaskProvider>().loadMediaHistory();
      }
      showValidationSnackBar(
        context,
        ok
            ? context.tr(
                'Đã cập nhật ảnh đại diện!',
                'Avatar updated!',
              )
            : (auth.errorMessage == null ? context.tr(
                  'Không thể tải ảnh đại diện lên.',
                  'Could not upload avatar.',
                ) : context.errorText(auth.errorMessage!)),
        isError: !ok,
      );
    }
  }

  Future<void> _removeAvatar(AuthProvider auth) async {
    final ok = await auth.updateProfile(avatarUrl: '');
    if (mounted) {
      showValidationSnackBar(
        context,
        ok
            ? context.tr(
                'Đã gỡ ảnh đại diện hiện tại.',
                'Current avatar removed.',
              )
            : (auth.errorMessage == null ? context.tr(
                  'Không thể gỡ ảnh đại diện.',
                  'Could not remove avatar.',
                ) : context.errorText(auth.errorMessage!)),
        isError: !ok,
      );
    }
  }

  Future<void> _confirmRevokeOtherSessions(
    AuthProvider auth,
    int otherCount,
  ) async {
    if (otherCount <= 0) return;
    final confirmed = await showSmoothDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.devices_other_rounded,
                color: ctx.palette.danger, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(ctx.tr(
                'Đăng xuất thiết bị khác',
                'Sign out other devices',
              )),
            ),
          ],
        ),
        content: Text(ctx.tr(
          'Bạn có chắc muốn kết thúc phiên đăng nhập trên toàn bộ $otherCount thiết bị khác không? Chỉ giữ lại thiết bị hiện tại đang dùng.',
          otherCount == 1
              ? 'Sign out of the other device? This device will stay signed in.'
              : 'Are you sure you want to end sessions on all $otherCount other devices? Only this device will stay signed in.',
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
            child: Text(ctx.tr('Đăng xuất tất cả', 'Sign out all')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isRevokingOthers = true);
    final ok = await auth.revokeOtherSessions();
    if (mounted) {
      setState(() => _isRevokingOthers = false);
      showValidationSnackBar(
        context,
        ok
            ? context.tr(
                'Đã đăng xuất khỏi toàn bộ $otherCount thiết bị khác.',
                otherCount == 1 ? 'Signed out of the other device.' : 'Signed out of all $otherCount other devices.',
              )
            : (auth.errorMessage == null ? context.tr(
                  'Không thể đăng xuất thiết bị khác.',
                  'Could not sign out other devices.',
                ) : context.errorText(auth.errorMessage!)),
        isError: !ok,
      );
    }
  }

  Future<void> _revokeSingleSession(
    AuthProvider auth,
    UserSessionItem session,
  ) async {
    setState(() => _revokingSessionId = session.id);
    final ok = await auth.revokeSession(session.id);
    if (mounted) {
      setState(() => _revokingSessionId = null);
      showValidationSnackBar(
        context,
        ok
            ? context.tr(
                'Đã thu hồi phiên "${session.deviceName}".',
                'Revoked session "${session.deviceName}".',
              )
            : (auth.errorMessage == null ? context.tr(
                  'Không thể thu hồi phiên này.',
                  'Could not revoke this session.',
                ) : context.errorText(auth.errorMessage!)),
        isError: !ok,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = context.watch<AuthProvider>();
    final tp = context.watch<TaskProvider>();
    final sessions = auth.activeSessions;
    final otherSessionsCount = sessions.where((s) => !s.current).length;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(context.tr('Hồ sơ và bảo mật', 'Profile & Security')),
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
              14, 12, 14, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            // Card 1: Avatar + Email Verified Status + Lịch sử avatar
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Stack(
                        children: [
                          SmartAvatar(
                            imageUrl: auth.currentUser?.avatarUrl,
                            name: auth.userName,
                            radius: 30,
                            backgroundColor: palette.primaryBg,
                            foregroundColor: palette.primary,
                            fallbackIcon: Icons.person_rounded,
                            fontSize: 22,
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: GestureDetector(
                              onTap: auth.isLoading ? null : _pickAvatar,
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: palette.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: palette.glassSurface,
                                    width: 1.8,
                                  ),
                                ),
                                child: Icon(
                                  Icons.camera_alt_rounded,
                                  size: 11.5,
                                  color: palette.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              auth.userName ??
                                  context.tr(
                                    'Người dùng SmartTask',
                                    'SmartTask User',
                                  ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              auth.userEmail ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: palette.textSecondary, fontSize: 12),
                            ),
                            const SizedBox(height: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: (auth.emailVerified
                                        ? palette.success
                                        : palette.warning)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: (auth.emailVerified
                                          ? palette.success
                                          : palette.warning)
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    auth.emailVerified
                                        ? Icons.verified_rounded
                                        : Icons.gpp_maybe_outlined,
                                    size: 12,
                                    color: auth.emailVerified
                                        ? palette.success
                                        : palette.warning,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    auth.emailVerified
                                        ? context.tr(
                                            'Email đã xác minh',
                                            'Email verified',
                                          )
                                        : context.tr(
                                            'Email chưa xác minh',
                                            'Email unverified',
                                          ),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: auth.emailVerified
                                          ? palette.success
                                          : palette.warning,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: auth.isLoading ? null : _pickAvatar,
                            icon: const Icon(Icons.upload_rounded, size: 15),
                            label: Text(
                              context.tr('Đổi ảnh đại diện', 'Change avatar'),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ),
                      if (auth.userAvatarUrl != null) ...[
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 36,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: palette.danger,
                              side: BorderSide(
                                  color:
                                      palette.danger.withValues(alpha: 0.42)),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: auth.isLoading
                                ? null
                                : () => _removeAvatar(auth),
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 15),
                            label: Text(
                              context.tr('Xóa ảnh', 'Remove'),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (tp.avatarHistory.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      context.tr('Ảnh đại diện gần đây', 'Recent avatars'),
                      style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 54,
                      child: HorizontalFadeEdge(
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: tp.avatarHistory.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final m = tp.avatarHistory[i];
                            final isCurrent =
                                auth.currentUser?.avatarUrl == m.url;
                            return GestureDetector(
                              onTap: () async {
                                final ok =
                                    await auth.updateProfile(avatarUrl: m.url);
                                if (ok && context.mounted) {
                                  showValidationSnackBar(
                                    context,
                                    context.tr(
                                      'Đã đổi ảnh đại diện!',
                                      'Avatar changed!',
                                    ),
                                    isError: false,
                                  );
                                }
                              },
                              child: Stack(
                                children: [
                                  SmartAvatar(
                                    imageUrl: m.url,
                                    radius: 24,
                                    backgroundColor: palette.primaryBg,
                                    foregroundColor: palette.primary,
                                    fallbackIcon: Icons.person_rounded,
                                    border: Border.all(
                                      color: isCurrent
                                          ? palette.primary
                                          : palette.glassBorder,
                                      width: isCurrent ? 2 : 1,
                                    ),
                                  ),
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    child: GestureDetector(
                                      onTap: () => tp.deleteMediaHistory(m.id),
                                      child: const CircleAvatar(
                                        radius: 9,
                                        backgroundColor: AppColors.dangerFill,
                                        child: Icon(Icons.close,
                                            size: 10, color: Colors.white),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Card 2: Thông tin cá nhân (Gộp gọn trong 1 card)
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.badge_outlined,
                          size: 18, color: palette.primary),
                      const SizedBox(width: 8),
                      Text(
                        context.tr('Thông tin cá nhân', 'Personal Info'),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(
                      labelText: context.tr('Họ và tên *', 'Full name *'),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 9),
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: context.tr('Số điện thoại', 'Phone number'),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 9),
                  TextFormField(
                    initialValue: auth.userEmail ?? '',
                    readOnly: true,
                    enabled: false,
                    decoration: InputDecoration(
                      labelText: context.tr('Email tài khoản', 'Account email'),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      onPressed: auth.isLoading
                          ? null
                          : () async {
                              final nameErr =
                                  validateFullNameRule(_nameCtrl.text);
                              if (nameErr != null) {
                                showValidationSnackBar(context, authValidationText(context, nameErr));
                                return;
                              }
                              final phoneErr =
                                  validatePhoneRule(_phoneCtrl.text);
                              if (phoneErr != null) {
                                showValidationSnackBar(context, authValidationText(context, phoneErr));
                                return;
                              }
                              final ok = await auth.updateProfile(
                                fullName: _nameCtrl.text.trim(),
                                phone: _phoneCtrl.text.trim(),
                              );
                              if (context.mounted) {
                                showValidationSnackBar(
                                  context,
                                  ok
                                      ? context.tr(
                                          'Đã lưu thông tin cá nhân!',
                                          'Personal info saved!',
                                        )
                                      : (auth.errorMessage == null ? context.tr(
                                            'Không thể cập nhật hồ sơ',
                                            'Could not update profile',
                                          ) : context.errorText(auth.errorMessage!)),
                                  isError: !ok,
                                );
                              }
                            },
                      child: Text(
                        context.tr(
                          'Lưu thông tin cá nhân',
                          'Save personal info',
                        ),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Email Verification Card
            if (!auth.emailVerified) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: palette.glassSurface.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.glassBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.mark_email_read_outlined,
                            size: 18, color: palette.warning),
                        const SizedBox(width: 8),
                        Text(
                          context.tr('Xác thực email', 'Email verification'),
                          style: TextStyle(
                              color: palette.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _emailOtpCtrl,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: InputDecoration(
                              hintText: context.tr(
                                'Mã OTP (6 số)',
                                'OTP code (6 digits)',
                              ),
                              isDense: true,
                              counterText: '',
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 38),
                          ),
                          onPressed: auth.otpCountdown > 0
                              ? null
                              : () async {
                                  final ok =
                                      await auth.sendAccountVerificationOtp();
                                  if (context.mounted) {
                                    showValidationSnackBar(
                                      context,
                                      ok
                                          ? context.tr(
                                              'Đã gửi mã OTP tới email của bạn!',
                                              'OTP sent to your email!',
                                            )
                                          : (auth.errorMessage == null ? context.tr(
                                                'Không thể gửi OTP',
                                                'Could not send OTP',
                                              ) : context.errorText(auth.errorMessage!)),
                                      isError: !ok,
                                    );
                                  }
                                },
                          child: Text(auth.otpCountdown > 0
                              ? '${auth.otpCountdown}s'
                              : context.tr('Gửi OTP', 'Send OTP')),
                        ),
                        const SizedBox(width: 6),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 38),
                          ),
                          onPressed: () async {
                            final otp = _emailOtpCtrl.text.trim();
                            if (otp.isEmpty) {
                              showValidationSnackBar(
                                context,
                                context.tr(
                                  'Vui lòng nhập mã OTP nhận được trong email trước khi xác thực.',
                                  'Please enter the OTP code from your email first.',
                                ),
                              );
                              return;
                            }
                            if (otp.length < 6) {
                              showValidationSnackBar(
                                context,
                                context.tr(
                                  'Mã OTP xác thực phải gồm 6 chữ số.',
                                  'Verification OTP must be 6 digits.',
                                ),
                              );
                              return;
                            }
                            final ok = await auth.verifyAccountEmail(otp);
                            if (context.mounted) {
                              showValidationSnackBar(
                                context,
                                ok
                                    ? context.tr(
                                        'Xác thực Email thành công!',
                                        'Email verified successfully!',
                                      )
                                    : (auth.errorMessage == null ? context.tr(
                                          'Mã OTP không đúng',
                                          'Invalid OTP code',
                                        ) : context.errorText(auth.errorMessage!)),
                                isError: !ok,
                              );
                            }
                          },
                          child: Text(context.tr('Xác thực', 'Verify')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            // Card 3: Mật khẩu bảo mật (gọn gàng, không bọc khung icon)
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, color: palette.primary, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Mật khẩu bảo mật', 'Security password'),
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          auth.hasPassword
                              ? context.tr(
                                  'Bảo vệ đăng nhập & mục riêng tư',
                                  'Protects sign-in & private items',
                                )
                              : context.tr(
                                  'Chưa đặt mật khẩu riêng',
                                  'No dedicated password set',
                                ),
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  TapScaleEffect(
                    pressedScale: 0.95,
                    child: SizedBox(
                      height: 36,
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          backgroundColor:
                              palette.primary.withValues(alpha: 0.14),
                          foregroundColor: palette.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                            side: BorderSide(
                              color: palette.primary.withValues(alpha: 0.30),
                            ),
                          ),
                        ),
                        onPressed: () => showChangePasswordModal(context),
                        icon: const Icon(Icons.lock_reset_rounded, size: 16),
                        label: Text(
                          context.tr('Đổi mật khẩu', 'Change password'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Card 4: Phiên đăng nhập (Compact)
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.devices_rounded,
                          size: 18, color: palette.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              context.tr('Phiên đăng nhập', 'Active sessions'),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: palette.primaryBg,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                context.tr(
                                  '${sessions.isEmpty ? 1 : sessions.length} hoạt động',
                                  '${sessions.isEmpty ? 1 : sessions.length} active',
                                ),
                                style: TextStyle(
                                  color: palette.primary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 32,
                        height: 32,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          tooltip: context.tr(
                            'Làm mới danh sách phiên',
                            'Refresh sessions',
                          ),
                          onPressed: auth.isLoadingSessions
                              ? null
                              : () => auth.loadActiveSessions(),
                          icon: auth.isLoadingSessions
                              ? SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: palette.primary),
                                )
                              : Icon(Icons.refresh_rounded,
                                  size: 18, color: palette.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (auth.isLoadingSessions && sessions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: CircularProgressIndicator(color: palette.primary),
                      ),
                    )
                  else
                    ...sessions.map((s) => _buildProSessionCard(
                          context,
                          session: s,
                          auth: auth,
                          palette: palette,
                        )),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 36,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.danger,
                        side: BorderSide(
                          color: otherSessionsCount > 0
                              ? palette.danger.withValues(alpha: 0.45)
                              : palette.glassBorder,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      onPressed: (_isRevokingOthers || otherSessionsCount == 0)
                          ? null
                          : () => _confirmRevokeOtherSessions(
                              auth, otherSessionsCount),
                      icon: _isRevokingOthers
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.gpp_maybe_outlined, size: 16),
                      label: Text(
                        otherSessionsCount > 0
                            ? context.tr(
                                'Đăng xuất tất cả thiết bị khác ($otherSessionsCount)',
                                'Sign out all other devices ($otherSessionsCount)',
                              )
                            : context.tr(
                                'Không có thiết bị nào khác',
                                'No other devices',
                              ),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 12),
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

  Widget _buildProSessionCard(
    BuildContext context, {
    required UserSessionItem session,
    required AuthProvider auth,
    required SmartTaskPalette palette,
  }) {
    final upperType = session.deviceType.toUpperCase();
    final deviceIcon = upperType.contains('MOBILE')
        ? Icons.smartphone_rounded
        : (upperType.contains('TABLET')
            ? Icons.tablet_mac_rounded
            : Icons.computer_rounded);
    final isRevokingThis = _revokingSessionId == session.id;
    final isEn = context.isEn;
    final lastActive = DateTimeUtils.parseIsoToLocal(session.lastActiveAt);
    final relativeTime = isEn && !session.current && lastActive != null &&
            DateTime.now().difference(lastActive).inDays >= 7
        ? DateFormat('MMM d, y HH:mm', 'en').format(lastActive)
        : DateTimeUtils.formatSessionRelativeTime(
      session.lastActiveAt,
      isCurrent: session.current,
      isEnglish: isEn,
    );
    final createdAt = DateTimeUtils.parseIsoToLocal(session.createdAt);
    final signedInAt = context.isEn && createdAt != null
        ? DateFormat('MMM d, y HH:mm', 'en').format(createdAt)
        : DateTimeUtils.formatDateTimeDDMMYYYYHHmm(session.createdAt);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: session.current
            ? palette.primarySurface.withValues(alpha: palette.isDark ? 0.85 : 1)
            : palette.bgMid.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: session.current
              ? palette.primary.withValues(alpha: 0.55)
              : palette.glassBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: session.current
                  ? palette.primary
                  : palette.glassSurface,
              borderRadius: BorderRadius.circular(11),
              border: session.current
                  ? null
                  : Border.all(color: palette.glassBorder),
            ),
            child: Icon(
              deviceIcon,
              size: 19,
              color: session.current
                  ? palette.onPrimary
                  : palette.textSecondary,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      session.deviceName,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    if (session.current)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: palette.success.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 3,
                              backgroundColor: palette.success,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              context.tr('Thiết bị này', 'This device'),
                              style: TextStyle(
                                color: palette.success,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 10,
                  runSpacing: 3,
                  children: [
                    _sessionMetaChip(
                      Icons.place_outlined,
                      session.location.isNotEmpty
                          ? session.location
                          : 'Asia/Ho_Chi_Minh',
                      palette.textSecondary,
                    ),
                    _sessionMetaChip(
                      Icons.public_rounded,
                      session.ipAddress.isNotEmpty
                          ? session.ipAddress
                          : '127.0.0.1',
                      palette.textSecondary,
                    ),
                    _sessionMetaChip(
                      Icons.access_time_rounded,
                      relativeTime,
                      session.current
                          ? palette.success
                          : palette.textSecondary,
                    ),
                  ],
                ),
                if (signedInAt.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    context.tr(
                      'Đăng nhập lúc: $signedInAt${session.operatingSystem.isNotEmpty ? ' • ${session.operatingSystem}' : ''}',
                      'Signed in: $signedInAt${session.operatingSystem.isNotEmpty ? ' • ${session.operatingSystem}' : ''}',
                    ),
                    style: TextStyle(
                      color: palette.textTertiary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!session.current && session.id > 0)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.danger,
                  side: BorderSide(
                      color: palette.danger.withValues(alpha: 0.45)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: const Size(0, 32),
                ),
                onPressed: (_isRevokingOthers || isRevokingThis)
                    ? null
                    : () => _revokeSingleSession(auth, session),
                child: isRevokingThis
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.tr('Thu hồi', 'Revoke'),
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sessionMetaChip(IconData icon, String text, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11.5, color: color),
        const SizedBox(width: 3),
        Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

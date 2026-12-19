import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../data/services/auth_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/note_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../../providers/task_provider.dart';
import '../../../providers/team_provider.dart';
import '../../widgets/ai/ai_privacy_modal.dart';
import '../../widgets/common/app_animations.dart';
import '../../widgets/common/notification_bell_button.dart';
import '../../widgets/common/smart_network_image.dart';
import 'pages/appearance_page.dart';
import 'pages/notification_settings_page.dart';
import 'pages/profile_security_page.dart';
import 'pages/server_stats_page.dart';
import 'pages/work_schedule_page.dart';
import 'pages/workspace_category_page.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const Duration _adminHoldDuration = Duration(seconds: 5);
  static const double _maxHoldDriftPx = 18.0;

  Timer? _adminHoldTimer;
  Offset? _adminHoldStartPos;
  int? _adminHoldPointerId;
  bool _adminDialogOpen = false;

  @override
  void dispose() {
    _cancelAdminHold();
    super.dispose();
  }

  void _startAdminHold(PointerDownEvent event) {
    if (_adminDialogOpen || _adminHoldPointerId != null) return;
    _cancelAdminHold();
    _adminHoldPointerId = event.pointer;
    _adminHoldStartPos = event.position;
    _adminHoldTimer = Timer(_adminHoldDuration, _onAdminHoldTriggered);
  }

  void _moveAdminHold(PointerMoveEvent event) {
    if (event.pointer != _adminHoldPointerId) return;
    final start = _adminHoldStartPos;
    if (start != null && (event.position - start).distance > _maxHoldDriftPx) {
      _cancelAdminHold();
    }
  }

  void _endAdminHold(int pointerId) {
    if (pointerId == _adminHoldPointerId) {
      _cancelAdminHold();
    }
  }

  void _cancelAdminHold() {
    _adminHoldTimer?.cancel();
    _adminHoldTimer = null;
    _adminHoldStartPos = null;
    _adminHoldPointerId = null;
  }

  Future<void> _onAdminHoldTriggered() async {
    _cancelAdminHold();
    if (!mounted || _adminDialogOpen) return;
    _adminDialogOpen = true;
    unawaited(HapticFeedback.mediumImpact());
    final currentEmail = context.read<AuthProvider>().userEmail;
    try {
      final verified = await showSmoothDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _AdminPasswordDialog(
          currentEmail: currentEmail,
        ),
      );
      if (verified == true && mounted) {
        pushSmoothPage(context, const ServerAndStatsPage());
      }
    } finally {
      _adminDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = context.watch<AuthProvider>();
    final tp = context.watch<TaskProvider>();
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final listBottomPadding = bottomInset + 24.0;

    final gridItems = <({
      IconData icon,
      String title,
      Color accent,
      VoidCallback onTap,
    })>[
      (
        icon: Icons.person_outline_rounded,
        title: tp.isEnglish ? 'Profile &\nSecurity' : 'Hồ sơ và\nbảo mật',
        accent: palette.primary,
        onTap: () => pushSmoothPage(context, const ProfileSecurityPage()),
      ),
      (
        icon: Icons.workspaces_outlined,
        title: tp.isEnglish ? 'Spaces &\nCategories' : 'Không gian và\nnhóm việc',
        accent: palette.info,
        onTap: () => pushSmoothPage(context, const WorkspaceCategoryPage()),
      ),
      (
        icon: Icons.schedule_rounded,
        title: tp.isEnglish ? 'Schedule &\nWork' : 'Lịch trình và\ngiờ làm',
        accent: palette.warning,
        onTap: () => pushSmoothPage(context, const WorkScheduleSettingsPage()),
      ),
      (
        icon: Icons.shield_outlined,
        title: tp.isEnglish ? 'Privacy &\nAI' : 'Quyền riêng tư\nvà AI',
        accent: palette.primary,
        onTap: () => showAiPrivacyModal(context),
      ),
      (
        icon: Icons.palette_outlined,
        title: tp.isEnglish ? 'Appearance &\nLanguage' : 'Giao diện và\nngôn ngữ',
        accent: palette.purple,
        onTap: () => pushSmoothPage(context, const AppearancePage()),
      ),
      (
        icon: Icons.notifications_active_outlined,
        title: tp.isEnglish ? 'Alerts &\nEmail' : 'Thông báo và\nemail',
        accent: palette.readableAccent(const Color(0xFFE07A5F)),
        onTap: () => pushSmoothPage(context, const NotificationSettingsPage()),
      ),
    ];

    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            await Future.wait([
              auth.refreshProfile(silent: true),
              tp.fetchAllData(silent: true),
            ]);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, 10, 16, listBottomPadding),
            children: [
              // Clean Header: Title only + Uniform 40x40 Action Buttons
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: _startAdminHold,
                        onPointerMove: _moveAdminHold,
                        onPointerUp: (e) => _endAdminHold(e.pointer),
                        onPointerCancel: (e) => _endAdminHold(e.pointer),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            tp.isEnglish ? 'Settings' : 'Cài đặt',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: tp.isDarkTheme
                        ? (tp.isEnglish
                            ? 'Switch to Light Theme'
                            : 'Chuyển sang Giao diện Sáng')
                        : (tp.isEnglish
                            ? 'Switch to Dark Theme'
                            : 'Chuyển sang Giao diện Tối'),
                    onPressed: tp.toggleTheme,
                    icon: SmoothIconSwap(
                      child: Icon(
                        tp.isDarkTheme
                            ? Icons.wb_sunny_outlined
                            : Icons.dark_mode_outlined,
                        key: ValueKey<bool>(tp.isDarkTheme),
                        size: 21,
                        color: palette.primary,
                      ),
                    ),
                  ),
                  const NotificationBellButton(boxed: false, size: 40),
                ],
              ),
              const SizedBox(height: 14),

              // Profile Summary Card
              StaggeredEntrance(
                index: 0,
                child: TapScaleEffect(
                  pressedScale: 0.98,
                  onTap: () =>
                      pushSmoothPage(context, const ProfileSecurityPage()),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.glassSurface.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: palette.glassBorder),
                    ),
                    child: Row(
                      children: [
                        SmartAvatar(
                          imageUrl: auth.currentUser?.avatarUrl,
                          name: auth.userName ?? 'U',
                          radius: 26,
                          backgroundColor: palette.primaryBg,
                          foregroundColor: palette.primary,
                          fontSize: 20,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      auth.userName ??
                                          (tp.isEnglish
                                              ? 'User'
                                              : 'Người dùng'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  if (auth.emailVerified) ...[
                                    const SizedBox(width: 6),
                                    Icon(Icons.verified_rounded,
                                        size: 17, color: palette.primary),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                auth.userEmail ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.edit_outlined,
                          size: 22,
                          color: palette.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 3-Column Feature Grid
              GridView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: gridItems.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.94,
                ),
                itemBuilder: (ctx, idx) {
                  final item = gridItems[idx];
                  return StaggeredEntrance(
                    index: idx + 1,
                    delayStep: const Duration(milliseconds: 35),
                    child: _gridMenuTile(
                      context,
                      icon: item.icon,
                      title: item.title,
                      accent: item.accent,
                      onTap: item.onTap,
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),

              // Sign out Button
              StaggeredEntrance(
                index: gridItems.length + 1,
                delayStep: const Duration(milliseconds: 35),
                child: TapScaleEffect(
                  pressedScale: 0.96,
                  child: SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: palette.danger,
                        backgroundColor:
                            palette.danger.withValues(alpha: 0.12),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: palette.danger.withValues(alpha: 0.30),
                          ),
                        ),
                      ),
                      onPressed: () async {
                        final ok = await showSmoothDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(
                                tp.isEnglish ? 'Sign out' : 'Đăng xuất'),
                            content: Text(tp.isEnglish
                                ? 'Are you sure you want to sign out of this account?'
                                : 'Bạn muốn đăng xuất khỏi tài khoản này?'),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child:
                                      Text(tp.isEnglish ? 'Cancel' : 'Hủy')),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.dangerFill,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: Text(
                                    tp.isEnglish ? 'Sign out' : 'Đăng xuất'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true && context.mounted) {
                          context.read<TaskProvider>().clearOnLogout();
                          context.read<TeamProvider>().clearOnLogout();
                          context
                              .read<NotificationProvider>()
                              .clearOnLogout();
                          context.read<NoteProvider>().clear();
                          await context.read<AuthProvider>().logout();
                        }
                      },
                      icon: const Icon(Icons.logout_rounded, size: 19),
                      label: Text(
                        tp.isEnglish ? 'Sign out' : 'Đăng xuất',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13.2),
                      ),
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

  Widget _gridMenuTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Color accent,
    required VoidCallback onTap,
  }) {
    final palette = context.palette;
    return TapScaleEffect(
      pressedScale: 0.94,
      child: Material(
        color: palette.glassSurface.withValues(alpha: 0.94),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.glassBorder),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: accent, size: 30),
                const SizedBox(height: 10),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.2,
                    height: 1.22,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminPasswordDialog extends StatefulWidget {
  final String? currentEmail;

  const _AdminPasswordDialog({
    this.currentEmail,
  });

  @override
  State<_AdminPasswordDialog> createState() => _AdminPasswordDialogState();
}

class _AdminPasswordDialogState extends State<_AdminPasswordDialog> {
  final _controller = TextEditingController();
  final _authService = AuthService();
  bool _obscure = true;
  bool _isLoading = false;
  String Function(BuildContext)? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pwd = _controller.text;
    if (pwd.isEmpty) {
      setState(() {
        _error = (ctx) => ctx.tr(
              'Vui lòng nhập mật khẩu của tài khoản ${AuthService.adminEmail}.',
              'Please enter the password for ${AuthService.adminEmail}.',
            );
      });
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await _authService.verifyAdminPassword(
        pwd,
        currentEmail: widget.currentEmail,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      String Function(BuildContext) message;
      final isInvalidCredentials = e is DioException &&
          (e.response?.statusCode == 400 || e.response?.statusCode == 401);
      if (isInvalidCredentials) {
        final rawData = e.response?.data;
        final serverMsg = rawData is Map ? rawData['message']?.toString() : null;
        final isPwdMismatch = serverMsg == null ||
            serverMsg.isEmpty ||
            serverMsg.toLowerCase().contains('mật khẩu') ||
            serverMsg.toLowerCase().contains('password') ||
            serverMsg.toLowerCase().contains('credential');
        final raw = isPwdMismatch
            ? ''
            : ApiErrorParser.parse(e, defaultMessage: '');
        message = (ctx) => raw.isEmpty
            ? ctx.tr(
                'Mật khẩu tài khoản ${AuthService.adminEmail} không chính xác.',
                'Incorrect password for ${AuthService.adminEmail}.',
              )
            : ctx.errorText(raw);
      } else {
        final raw = ApiErrorParser.parse(e, defaultMessage: '');
        message = (ctx) => raw.isEmpty
            ? ctx.tr('Không thể xác thực mật khẩu quản trị lúc này.',
                'Unable to verify admin password right now.')
            : ctx.errorText(raw);
      }
      setState(() {
        _isLoading = false;
        _error = message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isEn = context.isEn;

    return AlertDialog(
      backgroundColor: palette.glassSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: palette.glassBorder),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: palette.info.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.admin_panel_settings_outlined,
              color: palette.info,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isEn ? 'Admin Verification' : 'Xác thực quản trị',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isEn
                ? 'Enter the password for ${AuthService.adminEmail} to open System & Connection.'
                : 'Nhập mật khẩu của tài khoản ${AuthService.adminEmail} để truy cập Hệ thống và kết nối.',
            style: TextStyle(color: palette.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            obscureText: _obscure,
            autofocus: true,
            enabled: !_isLoading,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: isEn ? 'Admin password' : 'Mật khẩu admin',
              prefixIcon: const Icon(Icons.key_rounded, size: 18),
              suffixIcon: IconButton(
                tooltip: _obscure
                    ? context.tr('Hiện mật khẩu', 'Show password')
                    : context.tr('Ẩn mật khẩu', 'Hide password'),
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 18,
                ),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!.call(context),
              style: TextStyle(color: palette.danger, fontSize: 12),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(false),
          child: Text(isEn ? 'Cancel' : 'Hủy'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: _isLoading ? null : _submit,
          child: _isLoading
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: palette.onPrimary,
                  ),
                )
              : Text(isEn ? 'Continue' : 'Xác nhận'),
        ),
      ],
    );
  }
}

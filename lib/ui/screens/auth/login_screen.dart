import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/task_rules.dart';
import '../../../data/models/auth_models.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/task_provider.dart';
import '../../widgets/common/app_animations.dart';
import '../../widgets/common/brand_logo.dart';
import '../../widgets/common/smart_network_image.dart';
import '../../widgets/common/auth_validation_text.dart';

enum _AuthTab { login, register }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  _AuthTab _tab = _AuthTab.login;
  bool _showManualLogin = false;
  bool _rememberMe = true;
  bool _obscureLoginPwd = true;
  bool _obscureRegPwd = true;
  String? _busySavedEmail;

  // Login controllers
  final _loginEmailCtrl = TextEditingController();
  final _loginPwdCtrl = TextEditingController();

  // Register controllers
  final _regNameCtrl = TextEditingController();
  final _regEmailCtrl = TextEditingController();
  final _regPwdCtrl = TextEditingController();
  final _regConfirmPwdCtrl = TextEditingController();
  final _regOtpCtrl = TextEditingController();

  @override
  void dispose() {
    _loginEmailCtrl.dispose();
    _loginPwdCtrl.dispose();
    _regNameCtrl.dispose();
    _regEmailCtrl.dispose();
    _regPwdCtrl.dispose();
    _regConfirmPwdCtrl.dispose();
    _regOtpCtrl.dispose();
    super.dispose();
  }

  void _switchTab(_AuthTab next, AuthProvider auth) {
    if (_tab == next) return;
    auth.clearMessages();
    setState(() => _tab = next);
  }

  String _authSuccessText(BuildContext context, AuthProvider auth) {
    final message = auth.successMessage!;
    if (!context.isEn) return message;
    if (message == 'Mã OTP xác thực đã được gửi tới ${auth.registerEmail}') {
      return 'A verification code was sent to ${auth.registerEmail}.';
    }
    if (message == 'Mã OTP đặt lại mật khẩu đã được gửi tới ${auth.forgotEmail}') {
      return 'A password reset code was sent to ${auth.forgotEmail}.';
    }
    return switch (message) {
      'Đặt lại mật khẩu thành công! Vui lòng đăng nhập bằng mật khẩu mới.' =>
        'Password reset successfully. Sign in with your new password.',
      'Đã cập nhật hồ sơ thành công' => 'Profile updated successfully.',
      'Đổi mật khẩu thành công' => 'Password changed successfully.',
      'Đã thiết lập mật khẩu đăng nhập thành công' => 'Sign-in password set successfully.',
      _ => 'Completed successfully.',
    };
  }

  Future<void> _handleLogin(AuthProvider auth) async {
    final email = _loginEmailCtrl.text.trim();
    if (email.isEmpty) {
      showValidationSnackBar(
        context,
        context.tr(
          'Vui lòng nhập địa chỉ Email để đăng nhập.',
          'Please enter your email address to sign in.',
        ),
      );
      return;
    }
    if (!isValidEmailFormat(email)) {
      showValidationSnackBar(
        context,
        context.tr(
          'Địa chỉ Email không hợp lệ. Vui lòng kiểm tra lại.',
          'Invalid email address. Please check and try again.',
        ),
      );
      return;
    }
    if (_loginPwdCtrl.text.isEmpty) {
      showValidationSnackBar(
        context,
        context.tr(
          'Vui lòng nhập mật khẩu để đăng nhập.',
          'Please enter your password to sign in.',
        ),
      );
      return;
    }
    await auth.login(email, _loginPwdCtrl.text, remember: _rememberMe);
  }

  Future<void> _handleSavedAccountTap(
    AuthProvider auth,
    LoginHistoryAccount acc,
  ) async {
    if (auth.isLoading) return;
    final isGoogle = (acc.authProvider ?? '').toUpperCase() == 'GOOGLE';
    if (acc.savedToken != null && acc.savedToken!.isNotEmpty) {
      setState(() => _busySavedEmail = acc.email);
      final ok = await auth.loginWithSavedAccount(acc);
      if (!mounted) return;
      setState(() => _busySavedEmail = null);
      if (!ok) {
        if (isGoogle) {
          await auth.loginWithGoogle(remember: true, loginHint: acc.email);
        } else {
          setState(() {
            _loginEmailCtrl.text = acc.email;
            _showManualLogin = true;
          });
        }
      }
    } else if (isGoogle) {
      setState(() => _busySavedEmail = acc.email);
      await auth.loginWithGoogle(
        remember: acc.remembered,
        loginHint: acc.email,
      );
      if (mounted) setState(() => _busySavedEmail = null);
    } else {
      auth.clearMessages();
      setState(() {
        _loginEmailCtrl.text = acc.email;
        _showManualLogin = true;
      });
    }
  }

  Future<void> _handleRegisterStep1(AuthProvider auth) async {
    final name = _regNameCtrl.text.trim();
    final email = _regEmailCtrl.text.trim();
    final pwd = _regPwdCtrl.text;
    final confirmPwd = _regConfirmPwdCtrl.text;

    final nameErr = validateFullNameRule(name);
    if (nameErr != null) {
      showValidationSnackBar(context, authValidationText(context, nameErr));
      return;
    }
    if (email.isEmpty) {
      showValidationSnackBar(
        context,
        context.tr(
          'Vui lòng nhập địa chỉ Email đăng ký trước khi gửi OTP.',
          'Please enter your email address before sending OTP.',
        ),
      );
      return;
    }
    if (!isValidEmailFormat(email)) {
      showValidationSnackBar(
        context,
        context.tr(
          'Địa chỉ Email đăng ký không hợp lệ.',
          'Invalid registration email address.',
        ),
      );
      return;
    }
    final pwdErr = validateNewPasswordRule(pwd);
    if (pwdErr != null) {
      showValidationSnackBar(context, authValidationText(context, pwdErr));
      return;
    }
    if (confirmPwd.isEmpty) {
      showValidationSnackBar(
        context,
        context.tr(
          'Vui lòng nhập xác nhận mật khẩu.',
          'Please confirm your password.',
        ),
      );
      return;
    }
    if (pwd != confirmPwd) {
      showValidationSnackBar(
        context,
        context.tr(
          'Mật khẩu xác nhận không khớp. Vui lòng kiểm tra lại.',
          'Passwords do not match. Please check again.',
        ),
      );
      return;
    }
    _regOtpCtrl.clear();
    await auth.sendRegisterOtp(name, email);
  }

  Future<void> _handleRegisterStep2(AuthProvider auth) async {
    final otp = _regOtpCtrl.text.trim();
    if (otp.isEmpty) {
      showValidationSnackBar(
        context,
        context.tr(
          'Vui lòng nhập mã OTP đã gửi về email của bạn.',
          'Please enter the OTP code sent to your email.',
        ),
      );
      return;
    }
    if (otp.length < 6) {
      showValidationSnackBar(
        context,
        context.tr(
          'Mã OTP xác thực phải gồm đủ 6 chữ số.',
          'Verification OTP must be 6 digits.',
        ),
      );
      return;
    }
    await auth.completeRegister(
      otp: otp,
      password: _regPwdCtrl.text,
      remember: _rememberMe,
    );
  }

  Future<void> _showForgotPasswordModal() async {
    final auth = context.read<AuthProvider>();
    auth.resetForgotFlow();

    final emailCtrl = TextEditingController(text: _loginEmailCtrl.text.trim());
    final otpCtrl = TextEditingController();
    final newPwdCtrl = TextEditingController();
    final confirmPwdCtrl = TextEditingController();
    var obscureNew = true;
    String Function(BuildContext)? localErr;

    await showSmoothDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final palette = ctx.palette;
          final a = ctx.watch<AuthProvider>();
          final isStep2 = a.forgotStep == 2;
          return Dialog(
            backgroundColor: palette.glassSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: palette.glassBorder),
            ),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: palette.primaryBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.lock_reset_rounded,
                            color: palette.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            ctx.tr('Khôi phục mật khẩu', 'Reset password'),
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.pop(ctx),
                          icon: Icon(Icons.close_rounded,
                              color: palette.textSecondary, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isStep2
                          ? ctx.tr(
                              'Nhập mã OTP 6 chữ số đã gửi về email và thiết lập mật khẩu mới.',
                              'Enter the 6-digit OTP sent to your email and set a new password.',
                            )
                          : ctx.tr(
                              'Nhập địa chỉ Email tài khoản SmartTask để nhận mã OTP khôi phục mật khẩu.',
                              'Enter your SmartTask account email to receive a recovery OTP.',
                            ),
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (localErr != null || a.errorMessage != null) ...[
                      _alertBanner(
                        localErr?.call(ctx) ?? ctx.errorText(a.errorMessage!),
                        isError: true,
                        palette: palette,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (a.successMessage != null && isStep2) ...[
                      _alertBanner(
                        _authSuccessText(ctx, a),
                        isError: false,
                        palette: palette,
                      ),
                      const SizedBox(height: 12),
                    ],
                    AnimatedSize(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      child: SmoothAnimatedSwitcher(
                        slideBegin: const Offset(0.08, 0.0),
                        child: !isStep2
                            ? Column(
                                key: const ValueKey('forgot_step_1'),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _fieldLabel(
                                    ctx.tr('Địa chỉ Email', 'Email address'),
                                    palette,
                                  ),
                                  const SizedBox(height: 6),
                                  _webInput(
                                    controller: emailCtrl,
                                    hintText: 'name@example.com',
                                    icon: Icons.mail_outline_rounded,
                                    keyboardType: TextInputType.emailAddress,
                                    palette: palette,
                                    onChanged: (_) {
                                      if (localErr != null) {
                                        setDlg(() => localErr = null);
                                      }
                                      if (a.errorMessage != null) {
                                        a.clearMessages();
                                      }
                                    },
                                  ),
                                  const SizedBox(height: 16),
                                  _primaryAuthButton(
                                    label: ctx.tr(
                                      'Gửi mã OTP khôi phục',
                                      'Send recovery OTP',
                                    ),
                                    loadingLabel: ctx.tr(
                                      'Đang gửi mã OTP...',
                                      'Sending OTP...',
                                    ),
                                    trailingIcon: Icons.arrow_forward_rounded,
                                    isLoading: a.isLoading,
                                    onPressed: () async {
                                      final email = emailCtrl.text.trim();
                                      if (email.isEmpty) {
                                        setDlg(() => localErr = (localeContext) => localeContext.tr(
                                              'Vui lòng nhập Email tài khoản cần khôi phục.',
                                              'Please enter your account email.',
                                            ));
                                        return;
                                      }
                                      if (!isValidEmailFormat(email)) {
                                        setDlg(() => localErr = (localeContext) => localeContext.tr(
                                              'Địa chỉ Email khôi phục không hợp lệ.',
                                              'Invalid recovery email address.',
                                            ));
                                        return;
                                      }
                                      setDlg(() => localErr = null);
                                      await a.sendForgotOtp(email);
                                    },
                                  ),
                                ],
                              )
                            : Column(
                                key: const ValueKey('forgot_step_2'),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _otpNoticeBar(
                                    email: a.forgotEmail,
                                    palette: palette,
                                    onChangeEmail: () {
                                      otpCtrl.clear();
                                      setDlg(() => localErr = null);
                                      a.resetForgotFlow();
                                    },
                                  ),
                                  const SizedBox(height: 14),
                                  _fieldLabel(
                                    ctx.tr(
                                      'Mã xác thực OTP (6 chữ số)',
                                      'Verification OTP (6 digits)',
                                    ),
                                    palette,
                                  ),
                                  const SizedBox(height: 6),
                                  _otpCodeInput(
                                    controller: otpCtrl,
                                    palette: palette,
                                    onChanged: (_) {
                                      if (localErr != null) {
                                        setDlg(() => localErr = null);
                                      }
                                    },
                                  ),
                                  const SizedBox(height: 12),
                                  _fieldLabel(
                                    ctx.tr('Mật khẩu mới', 'New password'),
                                    palette,
                                  ),
                                  const SizedBox(height: 6),
                                  _webInput(
                                    controller: newPwdCtrl,
                                    hintText: ctx.tr(
                                      'Tối thiểu 8 ký tự',
                                      'At least 8 characters',
                                    ),
                                    icon: Icons.lock_outline_rounded,
                                    obscureText: obscureNew,
                                    palette: palette,
                                    trailing: IconButton(
                                      tooltip: obscureNew
                                          ? ctx.tr('Hiện mật khẩu', 'Show password')
                                          : ctx.tr('Ẩn mật khẩu', 'Hide password'),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => setDlg(
                                          () => obscureNew = !obscureNew),
                                      icon: Icon(
                                        obscureNew
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        size: 18,
                                        color: palette.textSecondary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  _fieldLabel(
                                    ctx.tr(
                                      'Xác nhận mật khẩu mới',
                                      'Confirm new password',
                                    ),
                                    palette,
                                  ),
                                  const SizedBox(height: 6),
                                  _webInput(
                                    controller: confirmPwdCtrl,
                                    hintText: ctx.tr(
                                      'Nhập lại mật khẩu mới',
                                      'Re-enter new password',
                                    ),
                                    icon: Icons.lock_outline_rounded,
                                    obscureText: obscureNew,
                                    palette: palette,
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        ctx.tr(
                                          'Chưa nhận được mã? ',
                                          "Didn't receive the code? ",
                                        ),
                                        style: TextStyle(
                                            color: palette.textSecondary,
                                            fontSize: 12),
                                      ),
                                      if (a.otpCountdown > 0)
                                        Text(
                                          ctx.tr(
                                            'Gửi lại sau (${a.otpCountdown}s)',
                                            'Resend in (${a.otpCountdown}s)',
                                          ),
                                          style: TextStyle(
                                            color: palette.textSecondary,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        )
                                      else
                                        GestureDetector(
                                          onTap: a.isLoading
                                              ? null
                                              : () => a
                                                  .sendForgotOtp(a.forgotEmail),
                                          child: Text(
                                            ctx.tr('Gửi lại mã', 'Resend code'),
                                            style: TextStyle(
                                              color: palette.primary,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  _primaryAuthButton(
                                    label: ctx.tr(
                                      'Đặt lại mật khẩu',
                                      'Reset password',
                                    ),
                                    loadingLabel: ctx.tr(
                                      'Đang xác thực...',
                                      'Verifying...',
                                    ),
                                    trailingIcon:
                                        Icons.check_circle_outline_rounded,
                                    isLoading: a.isLoading,
                                    onPressed: () async {
                                      final otp = otpCtrl.text.trim();
                                      if (otp.isEmpty) {
                                        setDlg(() => localErr = (localeContext) => localeContext.tr(
                                              'Vui lòng nhập mã OTP khôi phục.',
                                              'Please enter the recovery OTP.',
                                            ));
                                        return;
                                      }
                                      if (otp.length < 6) {
                                        setDlg(() => localErr = (localeContext) => localeContext.tr(
                                              'Mã OTP phải gồm đủ 6 chữ số.',
                                              'OTP must be 6 digits.',
                                            ));
                                        return;
                                      }
                                      final pwdErr = validateNewPasswordRule(
                                          newPwdCtrl.text);
                                      if (pwdErr != null) {
                                        setDlg(() => localErr = (localeContext) => authValidationText(localeContext, pwdErr));
                                        return;
                                      }
                                      if (confirmPwdCtrl.text !=
                                          newPwdCtrl.text) {
                                        setDlg(() => localErr = (localeContext) => localeContext.tr(
                                              'Mật khẩu xác nhận không khớp.',
                                              'Passwords do not match.',
                                            ));
                                        return;
                                      }
                                      setDlg(() => localErr = null);
                                      final ok = await a.resetPasswordWithOtp(
                                        otp: otp,
                                        newPassword: newPwdCtrl.text,
                                      );
                                      if (ok && ctx.mounted) {
                                        _loginEmailCtrl.text = a.forgotEmail;
                                        Navigator.pop(ctx);
                                        if (mounted) {
                                          showValidationSnackBar(
                                            context,
                                            context.tr(
                                              'Đặt lại mật khẩu thành công! Vui lòng đăng nhập bằng mật khẩu mới.',
                                              'Password reset successfully! Please sign in with your new password.',
                                            ),
                                            isError: false,
                                          );
                                        }
                                      }
                                    },
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    disposeAfterDialogTransition(
      [emailCtrl, otpCtrl, newPwdCtrl, confirmPwdCtrl],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = context.watch<AuthProvider>();
    final isDark = context.watch<TaskProvider>().isDarkTheme;
    final hasHistory = auth.loginHistory.isNotEmpty;
    final showHistoryPicker = hasHistory && !_showManualLogin;

    return Scaffold(
      backgroundColor: palette.bgTop,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Dot-grid background matching Web AuthPage.css (.auth-shell)
          CustomPaint(
            painter: _DotGridBackgroundPainter(
              dotColor: palette.textPrimary
                  .withValues(alpha: palette.isDark ? 0.08 : 0.07),
              spacing: 28,
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ─── Top Bar (ONLY Theme Toggle Pill, matching Web .auth-topbar) ───
                      StaggeredEntrance(
                        index: 0,
                        offsetY: 10,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TapScaleEffect(
                              onTap: () =>
                                  context.read<TaskProvider>().toggleTheme(),
                              child: Container(
                                height: 34,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 13),
                                decoration: BoxDecoration(
                                  color: palette.glassSurface,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: palette.glassBorder,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isDark
                                          ? Icons.light_mode_outlined
                                          : Icons.dark_mode_outlined,
                                      size: 16,
                                      color: palette.textPrimary,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      isDark
                                          ? context.tr(
                                              'Giao diện Sáng',
                                              'Light Mode',
                                            )
                                          : context.tr(
                                              'Giao diện Tối',
                                              'Dark Mode',
                                            ),
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // ─── Editorial Hero Header (matching Web .auth-headline-block) ───
                      StaggeredEntrance(
                        index: 1,
                        child: Column(
                          children: [
                            const BrandLogo(
                              variant: BrandLogoVariant.stacked,
                              height: 70,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              context.tr(
                                'Sắp xếp ngày mới nhẹ nhàng hơn.',
                                'Organize your day effortlessly.',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 21,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.45,
                                height: 1.18,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              child: Text(
                                context.tr(
                                  'Quản lý công việc thông minh, sắp xếp lịch trình linh hoạt và tối ưu hiệu suất công việc mỗi ngày cùng SmartTask!',
                                  'Manage tasks smartly, plan flexible schedules, and boost your daily productivity with SmartTask!',
                                ),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 12.8,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // ─── Auth Form Card (matching Web .auth-card) ───
                      StaggeredEntrance(
                        index: 2,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                          decoration: BoxDecoration(
                            color: palette.glassSurface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: palette.glassBorder),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                    alpha: palette.isDark ? 0.34 : 0.08),
                                blurRadius: 28,
                                offset: const Offset(0, 12),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // 2 Sliding Tabs (Đăng nhập | Đăng ký tài khoản)
                              _buildSlidingTabs(auth, palette),
                              const SizedBox(height: 18),

                              // Animated Error / Success alerts
                              AnimatedSize(
                                duration: const Duration(milliseconds: 240),
                                curve: Curves.easeOutCubic,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (auth.errorMessage != null) ...[
                                      _alertBanner(
                                        context.errorText(auth.errorMessage!),
                                        isError: true,
                                        palette: palette,
                                      ),
                                      const SizedBox(height: 14),
                                    ],
                                    if (auth.successMessage != null) ...[
                                      _alertBanner(
                                        _authSuccessText(context, auth),
                                        isError: false,
                                        palette: palette,
                                      ),
                                      const SizedBox(height: 14),
                                    ],
                                  ],
                                ),
                              ),

                              // Horizontal Sliding Viewport (Login <-> Register)
                              AnimatedSize(
                                duration: const Duration(milliseconds: 340),
                                curve: Curves.easeOutQuart,
                                alignment: Alignment.topCenter,
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 340),
                                  reverseDuration:
                                      const Duration(milliseconds: 220),
                                  switchInCurve: Curves.easeOutQuart,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, animation) {
                                    final isRegisterSlide = child.key ==
                                        const ValueKey('tab_register');
                                    final beginDx =
                                        isRegisterSlide ? 0.16 : -0.16;
                                    return FadeTransition(
                                      opacity: animation,
                                      child: SlideTransition(
                                        position: Tween<Offset>(
                                          begin: Offset(beginDx, 0),
                                          end: Offset.zero,
                                        ).animate(animation),
                                        child: ScaleTransition(
                                          scale: Tween<double>(
                                                  begin: 0.96, end: 1.0)
                                              .animate(animation),
                                          child: child,
                                        ),
                                      ),
                                    );
                                  },
                                  child: _tab == _AuthTab.login
                                      ? KeyedSubtree(
                                          key: const ValueKey('tab_login'),
                                          child: _buildLoginTab(
                                            auth,
                                            palette,
                                            showHistoryPicker:
                                                showHistoryPicker,
                                            hasHistory: hasHistory,
                                          ),
                                        )
                                      : KeyedSubtree(
                                          key: const ValueKey('tab_register'),
                                          child: _buildRegisterTab(
                                            auth,
                                            palette,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 26),

                      // ─── Editorial Schedule Showcase Visual (matching Web .auth-showcase-visual) ───
                      StaggeredEntrance(
                        index: 3,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                    alpha: palette.isDark ? 0.36 : 0.14),
                                blurRadius: 28,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Image.asset(
                              'assets/brand/auth-schedule-showcase.png',
                              width: double.infinity,
                              fit: BoxFit.fitWidth,
                              filterQuality: FilterQuality.high,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlidingTabs(AuthProvider auth, SmartTaskPalette palette) {
    final isRegister = _tab == _AuthTab.register;
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.bgMid,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: palette.glassBorder.withValues(alpha: 0.7),
        ),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutQuart,
            alignment:
                isRegister ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: Container(
                decoration: BoxDecoration(
                  color: palette.glassSurface,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: palette.glassBorder.withValues(alpha: 0.75),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black
                          .withValues(alpha: palette.isDark ? 0.25 : 0.06),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _switchTab(_AuthTab.login, auth),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 220),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            !isRegister ? FontWeight.w600 : FontWeight.w500,
                        color: !isRegister
                            ? palette.textPrimary
                            : palette.textSecondary,
                      ),
                      child: Text(context.tr('Đăng nhập', 'Sign in')),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _switchTab(_AuthTab.register, auth),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 220),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            isRegister ? FontWeight.w600 : FontWeight.w500,
                        color: isRegister
                            ? palette.textPrimary
                            : palette.textSecondary,
                      ),
                      child: Text(context.tr('Đăng ký tài khoản', 'Sign up')),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLoginTab(
    AuthProvider auth,
    SmartTaskPalette palette, {
    required bool showHistoryPicker,
    required bool hasHistory,
  }) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutQuart,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final isManual = child.key == const ValueKey('login_manual');
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(isManual ? 0.14 : -0.14, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: showHistoryPicker
          ? KeyedSubtree(
              key: const ValueKey('login_history'),
              child: _buildRecentAccountsPicker(auth, palette),
            )
          : KeyedSubtree(
              key: const ValueKey('login_manual'),
              child: _buildManualLoginForm(
                auth,
                palette,
                hasHistory: hasHistory,
              ),
            ),
    );
  }

  Widget _buildRecentAccountsPicker(
    AuthProvider auth,
    SmartTaskPalette palette,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.history_rounded,
                size: 16, color: palette.textSecondary),
            const SizedBox(width: 6),
            Text(
              context.tr(
                'Chọn tài khoản để tiếp tục',
                'Choose an account to continue',
              ),
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: palette.bgTop,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: palette.glassBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ...List.generate(auth.loginHistory.length, (idx) {
                final acc = auth.loginHistory[idx];
                final isBusy = _busySavedEmail == acc.email;
                final isGoogle =
                    (acc.authProvider ?? '').toUpperCase() == 'GOOGLE';

                return Column(
                  children: [
                    TapScaleEffect(
                      pressedScale: 0.985,
                      onTap: auth.isLoading
                          ? null
                          : () => _handleSavedAccountTap(auth, acc),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 11),
                        child: Row(
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                SmartAvatar(
                                  imageUrl: acc.avatarUrl,
                                  name: acc.fullName,
                                  radius: 20,
                                  backgroundColor: palette.primaryBg,
                                  foregroundColor: palette.primary,
                                  fontSize: 14,
                                ),
                                if (isGoogle)
                                  Positioned(
                                    right: -2,
                                    bottom: -2,
                                    child: Container(
                                      width: 17,
                                      height: 17,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                            color: palette.bgTop, width: 1.5),
                                      ),
                                      alignment: Alignment.center,
                                      child: const GoogleMarkIcon(size: 10),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    acc.fullName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    acc.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 11.8,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                  minWidth: 28, minHeight: 28),
                              tooltip:
                                  context.tr('Gỡ tài khoản', 'Remove account'),
                              onPressed: auth.isLoading
                                  ? null
                                  : () => auth
                                      .removeSavedHistoryAccount(acc.email),
                              icon: Icon(Icons.close_rounded,
                                  size: 16, color: palette.textSecondary),
                            ),
                            const SizedBox(width: 2),
                            if (isBusy)
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: palette.primary,
                                ),
                              )
                            else
                              Icon(Icons.chevron_right_rounded,
                                  size: 18, color: palette.textSecondary),
                          ],
                        ),
                      ),
                    ),
                    if (idx < auth.loginHistory.length - 1)
                      Divider(
                          height: 1,
                          thickness: 1,
                          color: palette.glassBorder.withValues(alpha: 0.6)),
                  ],
                );
              }),
              Divider(
                height: 1,
                thickness: 1,
                color: palette.glassBorder,
              ),
              TapScaleEffect(
                pressedScale: 0.985,
                onTap: () {
                  auth.clearMessages();
                  setState(() => _showManualLogin = true);
                },
                child: Container(
                  color: palette.glassSurface,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: palette.primaryBg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.person_add_alt_1_outlined,
                          size: 17,
                          color: palette.primary,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          context.tr(
                            'Đăng nhập bằng tài khoản khác',
                            'Sign in with another account',
                          ),
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _orDivider(palette),
        const SizedBox(height: 14),
        _googleButton(auth, palette),
      ],
    );
  }

  Widget _buildManualLoginForm(
    AuthProvider auth,
    SmartTaskPalette palette, {
    required bool hasHistory,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasHistory) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: GestureDetector(
              onTap: () {
                auth.clearMessages();
                setState(() => _showManualLogin = false);
              },
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.arrow_back_rounded,
                        size: 15, color: palette.primary),
                    const SizedBox(width: 5),
                    Text(
                      context.tr(
                        'Tài khoản đăng nhập gần đây',
                        'Recently signed-in accounts',
                      ),
                      style: TextStyle(
                        color: palette.primary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        _fieldLabel(context.tr('Email tài khoản', 'Account email'), palette),
        const SizedBox(height: 6),
        _webInput(
          controller: _loginEmailCtrl,
          hintText: 'name@example.com',
          icon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          palette: palette,
          onChanged: (_) {
            if (auth.errorMessage != null) auth.clearMessages();
          },
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _fieldLabel(context.tr('Mật khẩu', 'Password'), palette),
            GestureDetector(
              onTap: _showForgotPasswordModal,
              child: Text(
                context.tr('Quên mật khẩu?', 'Forgot password?'),
                style: TextStyle(
                  color: palette.primary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _webInput(
          controller: _loginPwdCtrl,
          hintText: context.tr('Nhập mật khẩu', 'Enter password'),
          icon: Icons.lock_outline_rounded,
          obscureText: _obscureLoginPwd,
          palette: palette,
          onSubmitted: (_) => _handleLogin(auth),
          onChanged: (_) {
            if (auth.errorMessage != null) auth.clearMessages();
          },
          trailing: IconButton(
            tooltip: _obscureLoginPwd
                ? context.tr('Hiện mật khẩu', 'Show password')
                : context.tr('Ẩn mật khẩu', 'Hide password'),
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                setState(() => _obscureLoginPwd = !_obscureLoginPwd),
            icon: Icon(
              _obscureLoginPwd
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 18,
              color: palette.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Remember Login custom checkbox (matching Web .auth-checkbox-box)
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _rememberMe = !_rememberMe),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: _rememberMe ? palette.primary : palette.bgTop,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: _rememberMe ? palette.primary : palette.glassBorder,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: _rememberMe
                    ? Icon(Icons.check_rounded,
                        size: 13, color: palette.onPrimary)
                    : null,
              ),
              const SizedBox(width: 8),
              Text(
                context.tr('Lưu thông tin đăng nhập', 'Remember me'),
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        _primaryAuthButton(
          label: context.tr('Đăng nhập', 'Sign in'),
          loadingLabel: context.tr('Đang xử lý...', 'Signing in...'),
          trailingIcon: Icons.arrow_forward_rounded,
          isLoading: auth.isLoading,
          onPressed: () => _handleLogin(auth),
        ),
        const SizedBox(height: 14),
        _orDivider(palette),
        const SizedBox(height: 14),
        _googleButton(auth, palette),
      ],
    );
  }

  Widget _buildRegisterTab(AuthProvider auth, SmartTaskPalette palette) {
    final isOtpStep = auth.registerStep == 2;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      reverseDuration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutQuart,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final isStep2 = child.key == const ValueKey('reg_step_2');
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(isStep2 ? 0.14 : -0.14, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: !isOtpStep
          ? Column(
              key: const ValueKey('reg_step_1'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _fieldLabel(context.tr('Họ và tên', 'Full name'), palette),
                const SizedBox(height: 6),
                _webInput(
                  controller: _regNameCtrl,
                  hintText: context.tr(
                    'VD: Nguyễn Minh Anh',
                    'E.g. Alex Morgan',
                  ),
                  icon: Icons.person_outline_rounded,
                  palette: palette,
                  onChanged: (_) {
                    if (auth.errorMessage != null) auth.clearMessages();
                  },
                ),
                const SizedBox(height: 13),
                _fieldLabel(
                    context.tr('Địa chỉ Email', 'Email address'), palette),
                const SizedBox(height: 6),
                _webInput(
                  controller: _regEmailCtrl,
                  hintText: 'name@example.com',
                  icon: Icons.mail_outline_rounded,
                  keyboardType: TextInputType.emailAddress,
                  palette: palette,
                  onChanged: (_) {
                    if (auth.errorMessage != null) auth.clearMessages();
                  },
                ),
                const SizedBox(height: 13),
                _fieldLabel(context.tr('Mật khẩu', 'Password'), palette),
                const SizedBox(height: 6),
                _webInput(
                  controller: _regPwdCtrl,
                  hintText:
                      context.tr('Tối thiểu 8 ký tự', 'At least 8 characters'),
                  icon: Icons.lock_outline_rounded,
                  obscureText: _obscureRegPwd,
                  palette: palette,
                  trailing: IconButton(
                    tooltip: _obscureRegPwd
                        ? context.tr('Hiện mật khẩu', 'Show password')
                        : context.tr('Ẩn mật khẩu', 'Hide password'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        setState(() => _obscureRegPwd = !_obscureRegPwd),
                    icon: Icon(
                      _obscureRegPwd
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: 13),
                _fieldLabel(
                    context.tr('Xác nhận mật khẩu', 'Confirm password'),
                    palette),
                const SizedBox(height: 6),
                _webInput(
                  controller: _regConfirmPwdCtrl,
                  hintText:
                      context.tr('Nhập lại mật khẩu', 'Re-enter password'),
                  icon: Icons.lock_outline_rounded,
                  obscureText: _obscureRegPwd,
                  palette: palette,
                  onSubmitted: (_) => _handleRegisterStep1(auth),
                ),
                const SizedBox(height: 16),
                _primaryAuthButton(
                  label: context.tr(
                    'Tiếp tục xác thực OTP',
                    'Continue to OTP verification',
                  ),
                  loadingLabel:
                      context.tr('Đang gửi mã OTP...', 'Sending OTP...'),
                  trailingIcon: Icons.arrow_forward_rounded,
                  isLoading: auth.isLoading,
                  onPressed: () => _handleRegisterStep1(auth),
                ),
                const SizedBox(height: 14),
                _orDivider(palette),
                const SizedBox(height: 14),
                _googleButton(auth, palette),
              ],
            )
          : Column(
              key: const ValueKey('reg_step_2'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _otpNoticeBar(
                  email: auth.registerEmail,
                  palette: palette,
                  onChangeEmail: () {
                    _regOtpCtrl.clear();
                    auth.resetRegisterFlow();
                  },
                ),
                const SizedBox(height: 16),
                Center(
                  child: _fieldLabel(
                    context.tr(
                      'Nhập mã xác thực OTP (6 chữ số)',
                      'Enter verification OTP (6 digits)',
                    ),
                    palette,
                  ),
                ),
                const SizedBox(height: 8),
                _otpCodeInput(
                  controller: _regOtpCtrl,
                  palette: palette,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr(
                    'Mã xác thực có hiệu lực trong vòng 5 phút.',
                    'The verification code expires in 5 minutes.',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      context.tr(
                        'Chưa nhận được mã? ',
                        "Didn't receive the code? ",
                      ),
                      style:
                          TextStyle(color: palette.textSecondary, fontSize: 12.5),
                    ),
                    if (auth.otpCountdown > 0)
                      Text(
                        context.tr(
                          'Gửi lại sau (${auth.otpCountdown}s)',
                          'Resend in (${auth.otpCountdown}s)',
                        ),
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else
                      GestureDetector(
                        onTap: auth.isLoading
                            ? null
                            : () => auth.sendRegisterOtp(
                                auth.registerName, auth.registerEmail),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.refresh_rounded,
                                size: 13, color: palette.primary),
                            const SizedBox(width: 3),
                            Text(
                              context.tr('Gửi lại mã', 'Resend code'),
                              style: TextStyle(
                                color: palette.primary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                _primaryAuthButton(
                  label: context.tr(
                    'Xác nhận & Hoàn tất đăng ký',
                    'Verify & Complete sign up',
                  ),
                  loadingLabel:
                      context.tr('Đang xác thực...', 'Verifying...'),
                  trailingIcon: Icons.check_circle_outline_rounded,
                  isLoading: auth.isLoading,
                  onPressed: () => _handleRegisterStep2(auth),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(42),
                    side: BorderSide(color: palette.glassBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: auth.isLoading
                      ? null
                      : () {
                          _regOtpCtrl.clear();
                          auth.resetRegisterFlow();
                        },
                  icon: const Icon(Icons.arrow_back_rounded, size: 16),
                  label: Text(
                    context.tr(
                      'Quay lại chỉnh sửa thông tin',
                      'Back to edit details',
                    ),
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _fieldLabel(String text, SmartTaskPalette palette) {
    return Text(
      text,
      style: TextStyle(
        color: palette.textPrimary.withValues(alpha: 0.88),
        fontSize: 12.8,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _webInput({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    required SmartTaskPalette palette,
    TextInputType? keyboardType,
    bool obscureText = false,
    Widget? trailing,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: TextStyle(color: palette.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(
          color: palette.textSecondary.withValues(alpha: 0.72),
          fontSize: 13.5,
        ),
        filled: true,
        fillColor: palette.bgTop,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        prefixIcon: Icon(icon, size: 18, color: palette.textSecondary),
        suffixIcon: trailing,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: palette.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:
              BorderSide(color: palette.primary, width: 1.5),
        ),
      ),
    );
  }

  Widget _otpCodeInput({
    required TextEditingController controller,
    required SmartTaskPalette palette,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      maxLength: 6,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: onChanged,
      style: TextStyle(
        color: palette.textPrimary,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: 10,
      ),
      decoration: InputDecoration(
        counterText: '',
        hintText: '••••••',
        hintStyle: TextStyle(
          color: palette.textSecondary.withValues(alpha: 0.45),
          letterSpacing: 10,
        ),
        filled: true,
        fillColor: palette.bgTop,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: palette.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:
              BorderSide(color: palette.primary, width: 1.6),
        ),
      ),
    );
  }

  Widget _otpNoticeBar({
    required String email,
    required SmartTaskPalette palette,
    required VoidCallback onChangeEmail,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.bgTop,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.glassBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.mail_outline_rounded,
              size: 16, color: palette.primary),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              text: TextSpan(
                style: TextStyle(color: palette.textSecondary, fontSize: 12.5),
                children: [
                  TextSpan(text: context.tr('Mã gửi tới: ', 'Code sent to: ')),
                  TextSpan(
                    text: email,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onChangeEmail,
            child: Text(
              context.tr('Đổi email', 'Change email'),
              style: TextStyle(
                color: palette.primary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _primaryAuthButton({
    required String label,
    required String loadingLabel,
    required IconData trailingIcon,
    required bool isLoading,
    required VoidCallback onPressed,
  }) {
    return Builder(
      builder: (ctx) {
        final palette = ctx.palette;
        return TapScaleEffect(
          pressedScale: 0.97,
          enabled: !isLoading,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              elevation: 0,
            ),
            onPressed: isLoading ? null : onPressed,
            child: isLoading
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.onPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        loadingLabel,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                      const SizedBox(width: 7),
                      Icon(trailingIcon, size: 17),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _orDivider(SmartTaskPalette palette) {
    return Row(
      children: [
        Expanded(
          child: Divider(
            color: palette.glassBorder.withValues(alpha: 0.8),
            thickness: 1,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            context.tr('HOẶC', 'OR'),
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.8,
            ),
          ),
        ),
        Expanded(
          child: Divider(
            color: palette.glassBorder.withValues(alpha: 0.8),
            thickness: 1,
          ),
        ),
      ],
    );
  }

  Widget _googleButton(AuthProvider auth, SmartTaskPalette palette) {
    return TapScaleEffect(
      pressedScale: 0.97,
      enabled: !auth.isLoading,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(44),
          backgroundColor: palette.bgTop,
          foregroundColor: palette.textPrimary,
          side: BorderSide(color: palette.glassBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        onPressed: auth.isLoading
            ? null
            : () => auth.loginWithGoogle(remember: _rememberMe),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const GoogleMarkIcon(size: 18),
            const SizedBox(width: 10),
            Text(
              context.tr('Tiếp tục với Google', 'Continue with Google'),
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.8),
            ),
          ],
        ),
      ),
    );
  }

  Widget _alertBanner(
    String message, {
    required bool isError,
    required SmartTaskPalette palette,
  }) {
    final fg = isError ? palette.danger : palette.success;
    final bg = fg.withValues(alpha: 0.12);
    final border = fg.withValues(alpha: 0.35);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            size: 16,
            color: fg,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: fg,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nền chấm bi tinh tế giống Web `AuthPage.css` (`radial-gradient` 28px x 28px).
class _DotGridBackgroundPainter extends CustomPainter {
  final Color dotColor;
  final double spacing;

  const _DotGridBackgroundPainter({
    required this.dotColor,
    this.spacing = 28,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = dotColor
      ..style = PaintingStyle.fill;

    for (double y = 14; y < size.height; y += spacing) {
      for (double x = 14; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x, y), 1.15, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridBackgroundPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor || oldDelegate.spacing != spacing;
}

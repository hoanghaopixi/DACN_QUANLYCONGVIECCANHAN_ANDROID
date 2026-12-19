import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/task_rules.dart';
import '../../../providers/auth_provider.dart';
import './auth_validation_text.dart';

/// Prompts Google-authenticated users who do not yet have a SmartTask password
/// to create a linked username + password before locking private schedules.
Future<bool> showGoogleAccountLinkDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => const _GoogleAccountLinkDialog(),
  );
  return result == true;
}

class _GoogleAccountLinkDialog extends StatefulWidget {
  const _GoogleAccountLinkDialog();

  @override
  State<_GoogleAccountLinkDialog> createState() =>
      _GoogleAccountLinkDialogState();
}

class _GoogleAccountLinkDialogState extends State<_GoogleAccountLinkDialog> {
  late final TextEditingController _usernameCtrl;
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  String Function(BuildContext)? _error;

  @override
  void initState() {
    super.initState();
    _usernameCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _usernameCtrl.text.trim();
    final pass = _passwordCtrl.text;
    final confirm = _confirmCtrl.text;

    final nameErr = validateFullNameRule(username);
    if (nameErr != null) {
      setState(() => _error = (ctx) => authValidationText(ctx, nameErr));
      return;
    }
    final passErr = validateNewPasswordRule(pass);
    if (passErr != null) {
      setState(() => _error = (ctx) => authValidationText(ctx, passErr));
      return;
    }
    if (pass != confirm) {
      setState(() => _error = (ctx) => ctx.tr(
          'Xác nhận mật khẩu không khớp.', 'Password confirmation does not match.'));
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final auth = context.read<AuthProvider>();
    final ok = await auth.setInitialPassword(username, pass);
    if (!mounted) return;

    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      final error = auth.errorMessage;
      setState(() {
        _submitting = false;
        _error = (ctx) => error == null
            ? ctx.tr(
              'Không thể liên kết tài khoản SmartTask.',
              'Could not link SmartTask account.',
            )
            : ctx.errorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final email = context.read<AuthProvider>().currentUser?.email ?? '';

    return AlertDialog(
      title: Text(
        context.tr(
          'Tạo tài khoản SmartTask liên kết Google',
          'Create Google-linked SmartTask account',
        ),
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.primaryBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                context.tr(
                  'Tài khoản Google chưa có mật khẩu SmartTask để bảo mật lịch trình riêng tư. Hãy tạo tên người dùng và mật khẩu liên kết với $email.',
                  'This Google account has no SmartTask password to protect private schedules yet. Create a username and password linked to $email.',
                ),
                style: TextStyle(
                  fontSize: 12.5,
                  color: palette.textSecondary,
                  height: 1.4,
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!.call(context),
                style: TextStyle(
                  color: palette.danger,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _usernameCtrl,
              enabled: !_submitting,
              decoration: InputDecoration(
                labelText: context.tr('Tên người dùng (Username)', 'Username'),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passwordCtrl,
              enabled: !_submitting,
              obscureText: _obscurePass,
              decoration: InputDecoration(
                labelText: context.tr(
                  'Mật khẩu SmartTask (8–50 ký tự)',
                  'SmartTask password (8–50 chars)',
                ),
                isDense: true,
                suffixIcon: IconButton(
                  tooltip: _obscurePass
                      ? context.tr('Hiện mật khẩu', 'Show password')
                      : context.tr('Ẩn mật khẩu', 'Hide password'),
                  icon: Icon(_obscurePass
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onPressed: () =>
                      setState(() => _obscurePass = !_obscurePass),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _confirmCtrl,
              enabled: !_submitting,
              obscureText: _obscureConfirm,
              decoration: InputDecoration(
                labelText: context.tr('Xác nhận mật khẩu', 'Confirm password'),
                isDense: true,
                suffixIcon: IconButton(
                  tooltip: _obscureConfirm
                      ? context.tr('Hiện mật khẩu', 'Show password')
                      : context.tr('Ẩn mật khẩu', 'Hide password'),
                  icon: Icon(_obscureConfirm
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(context.tr('Hủy', 'Cancel')),
        ),
        ElevatedButton(
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting
              ? context.tr('Đang liên kết...', 'Linking...')
              : context.tr('Tạo & Tiếp tục', 'Create & Continue')),
        ),
      ],
    );
  }
}

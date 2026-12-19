import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../providers/auth_provider.dart';
import 'app_animations.dart';
import 'eye_lock_icon.dart';

Future<bool> showVerifyPasswordDialog(
  BuildContext context, {
  String? title,
  String? subtitle,
}) async {
  final result = await showSmoothDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _VerifyPasswordDialog(
      title: title,
      subtitle: subtitle,
    ),
  );
  return result == true;
}

class _VerifyPasswordDialog extends StatefulWidget {
  final String? title;
  final String? subtitle;

  const _VerifyPasswordDialog({
    required this.title,
    required this.subtitle,
  });

  @override
  State<_VerifyPasswordDialog> createState() => _VerifyPasswordDialogState();
}

class _VerifyPasswordDialogState extends State<_VerifyPasswordDialog> {
  final _controller = TextEditingController();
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
      setState(() => _error = (ctx) => ctx.tr('Vui lòng nhập mật khẩu.', 'Please enter your password.'));
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await context.read<AuthProvider>().verifyPassword(pwd);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          final rawError = ApiErrorParser.parse(e, defaultMessage: '');
          _error = (ctx) => rawError.isEmpty
              ? ctx.tr('Mật khẩu xác thực không chính xác.', 'Incorrect verification password.')
              : ctx.errorText(rawError);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasPwd = context.read<AuthProvider>().hasPassword;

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
              color: palette.warning.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: EyeLockIcon(
                locked: true, color: palette.warning, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              widget.title ?? context.tr('Mở khóa công việc riêng tư', 'Unlock private task'),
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
            widget.subtitle ?? context.tr(
              'Nhập mật khẩu tài khoản SmartTask của bạn để xem hoặc chỉnh sửa lịch trình được bảo vệ.',
              'Enter your SmartTask account password to view or edit protected schedules.',
            ),
            style: TextStyle(color: palette.textSecondary, fontSize: 13),
          ),
          if (!hasPwd) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.warning.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: palette.warning.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                context.tr(
                  'Tài khoản Google của bạn chưa thiết lập mật khẩu riêng. Hãy vào Cài đặt -> Hồ sơ & Bảo mật để tạo mật khẩu trước khi khóa công việc.',
                  'Your Google account does not have a SmartTask password yet. Go to Settings -> Profile & Security to set one before locking tasks.',
                ),
                style: TextStyle(
                    fontSize: 12,
                    color: palette.warning,
                    fontWeight: FontWeight.w600),
              ),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            obscureText: _obscure,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: context.tr('Mật khẩu tài khoản', 'Account password'),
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
          child: Text(context.tr('Hủy', 'Cancel')),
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
                      strokeWidth: 2, color: palette.onPrimary),
                )
              : Text(context.tr('Mở khóa', 'Unlock')),
        ),
      ],
    );
  }
}

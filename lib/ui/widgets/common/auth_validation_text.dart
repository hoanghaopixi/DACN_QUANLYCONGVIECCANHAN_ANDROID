import 'package:flutter/widgets.dart';
import '../../../core/localization/app_strings.dart';

// Messages from the shared auth validators, not raw API errors or user text.
const _englishValidation = {
  'Vui lòng nhập mật khẩu (tối thiểu 8 ký tự).':
      'Please enter a password (at least 8 characters).',
  'Mật khẩu mới cần có tối thiểu 8 ký tự.':
      'The new password must be at least 8 characters long.',
  'Mật khẩu không được vượt quá 50 ký tự.':
      'The password cannot exceed 50 characters.',
  'Mật khẩu vượt quá giới hạn bảo mật 72 bytes UTF-8. Vui lòng dùng mật khẩu ngắn hơn.':
      'The password exceeds 72 UTF-8 bytes. Please use a shorter password.',
  'Vui lòng nhập họ và tên.': 'Please enter your full name.',
  'Họ và tên phải có tối thiểu 2 ký tự.':
      'Your full name must be at least 2 characters long.',
  'Họ và tên không được vượt quá 100 ký tự.':
      'Your full name cannot exceed 100 characters.',
  'Số điện thoại không được vượt quá 20 ký tự.':
      'The phone number cannot exceed 20 characters.',
  'Số điện thoại chỉ được chứa chữ số, dấu + và khoảng trắng.':
      'The phone number may contain only digits, + signs and spaces.',
};

String authValidationText(BuildContext context, String message) {
  if (!context.isEn) return message;
  return _englishValidation[message] ?? context.errorText(message);
}

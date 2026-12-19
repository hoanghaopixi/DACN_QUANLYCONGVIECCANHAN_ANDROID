import 'package:dio/dio.dart';

class ApiErrorParser {
  static String parse(Object error,
      {String defaultMessage = 'Thao tác không thành công. Vui lòng thử lại.'}) {
    if (error is DioException) {
      final response = error.response;
      if (response != null) {
        final data = response.data;
        if (data is Map) {
          final msg = data['message']?.toString() ?? data['error']?.toString();
          if (msg != null && msg.trim().isNotEmpty && !_isTechnical(msg)) {
            return _sanitize(msg);
          }
        } else if (data is String &&
            data.trim().isNotEmpty &&
            !data.trim().startsWith('<') &&
            data.length < 220 &&
            !_isTechnical(data)) {
          return _sanitize(data);
        }

        switch (response.statusCode) {
          case 400:
            return 'Thông tin yêu cầu không hợp lệ. Vui lòng kiểm tra lại dữ liệu đã nhập.';
          case 401:
            return 'Phiên làm việc đã hết hạn hoặc thông tin đăng nhập không chính xác.';
          case 403:
            return 'Bạn không có quyền thực hiện thao tác này hoặc tài khoản đang bị hạn chế.';
          case 404:
            return 'Không tìm thấy dữ liệu yêu cầu hoặc nội dung đã bị xóa.';
          case 409:
            return 'Dữ liệu này đã tồn tại hoặc đang có ràng buộc dữ liệu.';
          case 413:
            return 'Tệp tải lên vượt quá dung lượng cho phép (tối đa 50MB).';
          case 422:
            return 'Dữ liệu cung cấp chưa đầy đủ hoặc không đúng quy định xử lý.';
          case 429:
            return 'Hệ thống đang nhận nhiều lượt truy cập cùng lúc. Vui lòng đợi trong giây lát.';
          case 500:
          case 502:
          case 503:
          case 504:
            return 'Hệ thống đang tạm gián đoạn. Vui lòng thử lại sau ít phút.';
        }
      }

      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return 'Yêu cầu phản hồi quá lâu. Vui lòng thử lại sau ít phút.';
        case DioExceptionType.connectionError:
          return 'Không thể kết nối mạng. Vui lòng kiểm tra kết nối Internet và thử lại.';
        default:
          break;
      }
    }

    if (error is FormatException) {
      final fmtMsg = error.message.trim();
      if (fmtMsg.isNotEmpty && !_isTechnical(fmtMsg)) {
        return _sanitize(fmtMsg);
      }
    }

    final raw = error
        .toString()
        .replaceFirst('Exception: ', '')
        .replaceFirst('FormatException: ', '')
        .trim();
    if (raw.isNotEmpty && !_isTechnical(raw)) {
      return _sanitize(raw);
    }
    return defaultMessage;
  }

  static bool _isTechnical(String text) {
    final lower = text.toLowerCase();
    return lower.contains('internal server error') ||
        lower.contains('content too large') ||
        lower.contains('payload too large') ||
        lower.contains('bad request') ||
        lower.contains('unauthorized') ||
        lower.contains('forbidden') ||
        lower.contains('not found') ||
        lower.contains('status code') ||
        lower.contains('exception') ||
        lower.contains('failed to connect') ||
        lower.contains('socketexception') ||
        lower.contains('nullpointer') ||
        lower.contains('org.springframework') ||
        lower.contains('java.');
  }

  static String _sanitize(String msg) {
    final cleaned = msg
        .replaceAll(RegExp(r'\(?[Mm]ã\s*lỗi\s*[:=]?\s*\d+\)?'), '')
        .replaceAll(RegExp(r'\(?[Ll]ỗi\s*\d+\)?'), '')
        .replaceAll(RegExp(r'[Ss]tatus\s*[Cc]ode\s*[:=]?\s*\d+'), '')
        .replaceAll(RegExp(r'\bHTTP\s*\d{3}\b', caseSensitive: false), '')
        .trim();
    return cleaned.isEmpty
        ? 'Thao tác không thành công. Vui lòng thử lại sau ít phút.'
        : cleaned;
  }
}

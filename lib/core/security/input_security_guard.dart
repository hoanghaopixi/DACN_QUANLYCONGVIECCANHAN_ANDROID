import 'package:dio/dio.dart';

/// Tầng bảo vệ dữ liệu đầu vào phía Android Client (2 lớp phòng vệ chống SQL Injection,
/// Path Traversal, Control Character Injection và Unsafe URI Scheme).
///
/// - Lớp 1 (Network/Interceptor): Kiểm tra toàn bộ query parameters & path segments
///   trước khi rời khỏi thiết bị trong [ApiClient].
/// - Lớp 2 (Service/Domain): Làm sạch từ khóa tìm kiếm, mã mời/chia sẻ, giới hạn phân trang
///   và xác thực liên kết ngoài (`http://` / `https://`) trước khi gọi API hoặc mở trình duyệt.
class InputSecurityGuard {
  InputSecurityGuard._();

  static const int maxSearchLength = 150;
  static const int maxCodeLength = 128;
  static const int maxQueryParamLength = 500;
  static const int maxUrlLength = 2048;
  static const int maxInlineImageBytes = 5 * 1024 * 1024;
  static final _imageHeader = RegExp(
    r'^data:image/(png|jpe?g|webp|gif);base64,', caseSensitive: false,
  );
  static final _base64Body = RegExp(r'^[A-Za-z0-9+/]+={0,2}$');

  static final RegExp _controlCharsPattern =
      RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]');
  static final RegExp _pathTraversalPattern = RegExp(
    r'(\.\.[\\/])|(%2e%2e)|(%252e%252e)|(\x00)',
    caseSensitive: false,
  );
  static final RegExp _sqlInjectionPattern = RegExp(
    r"(?:"
    r"(\bunion\b\s+(all\s+)?\bselect\b)"
    r"|(\bselect\b\s+.+\s+\bfrom\b)"
    r"|(\b(drop|truncate|alter)\b\s+\b(table|database|schema|index)\b)"
    r"|(\b(insert\s+into|delete\s+from|update\s+\w+\s+set)\b)"
    r"|(;\s*(select|insert|update|delete|drop|alter|create|exec|execute)\b)"
    r"|(['\x22]\s*(or|and)\s+['\x22]?\w+['\x22]?\s*=\s*['\x22]?\w+)"
    r"|(\bor\b\s+\d+\s*=\s*\d+)"
    r"|(\band\b\s+\d+\s*=\s*\d+)"
    r"|(--\s|/\*[\s\S]*?\*/)"
    r"|(\b(pg_sleep|sleep|benchmark|waitfor\s+delay|xp_cmdshell)\s*\()"
    r"|(\binformation_schema\b|\bpg_catalog\b)"
    r")",
    caseSensitive: false,
  );
  static final RegExp _dangerousSchemePattern = RegExp(
    r'^\s*(javascript|vbscript|file|content|intent|tel|sms|mailto|data\s*:\s*text/html)\s*:',
    caseSensitive: false,
  );
  static final RegExp _safeCodePattern = RegExp(r'^[A-Za-z0-9_\-\.=+/]{1,128}$');

  /// Loại bỏ null-byte và các ký tự điều khiển không in được.
  static String stripControlChars(String raw) {
    if (raw.isEmpty) return raw;
    return raw.replaceAll(_controlCharsPattern, '');
  }

  /// Kiểm tra chuỗi có chứa dấu hiệu tấn công SQL Injection rõ ràng hay không.
  static bool containsSqlInjectionSignature(String raw) {
    if (raw.isEmpty) return false;
    final cleaned = stripControlChars(raw);
    return _sqlInjectionPattern.hasMatch(cleaned);
  }

  /// Kiểm tra đường dẫn có chứa dấu hiệu Path Traversal (`../`, `%2e%2e`, null-byte).
  static bool containsPathTraversal(String raw) {
    if (raw.isEmpty) return false;
    return _pathTraversalPattern.hasMatch(raw);
  }

  /// Làm sạch từ khóa tìm kiếm ở tầng Service (cắt độ dài, bỏ control chars, chặn payload SQLi).
  /// Trả về `null` nếu từ khóa rỗng sau khi làm sạch.
  static String? sanitizeSearchKeyword(
    String? raw, {
    int maxLength = maxSearchLength,
  }) {
    if (raw == null) return null;
    var cleaned = stripControlChars(raw).trim();
    if (cleaned.isEmpty) return null;
    if (cleaned.length > maxLength) {
      cleaned = cleaned.substring(0, maxLength).trim();
    }
    if (containsSqlInjectionSignature(cleaned)) {
      throw FormatException(
        'Từ khóa tìm kiếm chứa ký tự hoặc cú pháp không hợp lệ.',
      );
    }
    return cleaned.isEmpty ? null : cleaned;
  }

  /// Làm sạch mã mời nhóm / mã chia sẻ lịch trước khi đưa vào path parameter.
  static String sanitizeCodeToken(String raw) {
    final cleaned = stripControlChars(raw).trim();
    if (cleaned.isEmpty) return '';
    if (cleaned.length > maxCodeLength ||
        containsPathTraversal(cleaned) ||
        !_safeCodePattern.hasMatch(cleaned)) {
      throw FormatException(
        'Mã chia sẻ hoặc mã mời chứa ký tự không hợp lệ.',
      );
    }
    return cleaned;
  }

  /// Giới hạn số lượng bản ghi/limit an toàn để tránh tải quá mức.
  static int clampLimit(int value, {int min = 1, int max = 100}) {
    if (value < min) return min;
    if (value > max) return max;
    return value;
  }

  /// Xác thực URL mở ra ngoài (`url_launcher`) hoặc `mapUrl`: chỉ chấp nhận `http://` và `https://`.
  static Uri? parseSafeExternalUri(String? raw) {
    if (raw == null) return null;
    final cleaned = stripControlChars(raw).trim();
    if (cleaned.isEmpty || cleaned.length > maxUrlLength) return null;
    if (_dangerousSchemePattern.hasMatch(cleaned)) return null;
    final uri = Uri.tryParse(cleaned);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;
    if (uri.host.trim().isEmpty) return null;
    return uri;
  }

  /// Trả về URL hợp lệ (đã chuẩn hóa) cho `mapUrl` / link ngoài, hoặc `null` nếu không an toàn.
  static String? sanitizeExternalUrl(String? raw) {
    return parseSafeExternalUri(raw)?.toString();
  }

  /// Kiểm tra URL media không mang scheme độc hại (`javascript:`, `file:`, `data:text/html`).
  static bool isSafeMediaReference(String raw) {
    final trimmed = stripControlChars(raw).trim();
    // Data URI chứa cả ảnh, không áp giới hạn URL mạng lên phần Base64.
    final header = _imageHeader.firstMatch(trimmed);
    if (header != null) {
      final payload =
          trimmed.substring(header.end).replaceAll(RegExp(r'\s+'), '');
      final length = payload.length;
      if (length == 0 ||
          length > ((maxInlineImageBytes + 2) ~/ 3) * 4 ||
          length % 4 != 0) {
        return false;
      }
      final padding =
          payload.endsWith('==') ? 2 : (payload.endsWith('=') ? 1 : 0);
      return length ~/ 4 * 3 - padding <= maxInlineImageBytes &&
          _base64Body.hasMatch(payload);
    }
    if (trimmed.isEmpty || trimmed.length > maxUrlLength) return false;
    if (_dangerousSchemePattern.hasMatch(trimmed) || containsPathTraversal(trimmed)) return false;
    final uri = Uri.tryParse(trimmed);
    return uri != null && (!uri.hasScheme ||
        ((uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty));
  }

  /// Kiểm tra & làm sạch toàn bộ query parameters + path ở tầng Interceptor (Lớp 1).
  /// Trả về thông báo lỗi nếu phát hiện payload độc hại, hoặc `null` nếu hợp lệ.
  static String? inspectAndSanitizeRequest(RequestOptions options) {
    if (containsPathTraversal(options.path)) {
      return 'Đường dẫn yêu cầu không hợp lệ.';
    }
    if (options.queryParameters.isEmpty) return null;

    final sanitized = <String, dynamic>{};
    for (final entry in options.queryParameters.entries) {
      final key = stripControlChars(entry.key).trim();
      if (key.isEmpty || containsPathTraversal(key)) {
        return 'Tham số truy vấn không hợp lệ.';
      }
      final val = entry.value;
      if (val is String) {
        var cleanVal = stripControlChars(val);
        if (cleanVal.length > maxQueryParamLength) {
          cleanVal = cleanVal.substring(0, maxQueryParamLength);
        }
        if (containsPathTraversal(cleanVal) ||
            containsSqlInjectionSignature(cleanVal)) {
          return 'Nội dung truy vấn chứa ký tự hoặc cú pháp không được phép.';
        }
        sanitized[key] = cleanVal;
      } else if (val is List) {
        final cleanList = <dynamic>[];
        for (final item in val) {
          if (item is String) {
            var cleanItem = stripControlChars(item);
            if (cleanItem.length > maxQueryParamLength) {
              cleanItem = cleanItem.substring(0, maxQueryParamLength);
            }
            if (containsPathTraversal(cleanItem) ||
                containsSqlInjectionSignature(cleanItem)) {
              return 'Nội dung truy vấn chứa ký tự hoặc cú pháp không được phép.';
            }
            cleanList.add(cleanItem);
          } else {
            cleanList.add(item);
          }
        }
        sanitized[key] = cleanList;
      } else {
        sanitized[key] = val;
      }
    }
    options.queryParameters = sanitized;
    return null;
  }
}

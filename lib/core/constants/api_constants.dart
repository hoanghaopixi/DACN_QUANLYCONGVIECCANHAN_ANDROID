import '../security/input_security_guard.dart';

class ApiConstants {
  static const String defaultBaseUrl = 'http://10.0.2.2:8085/api';
  static const String googleServerClientId =
      '465213819257-jqupte1qp12afa0bpngr44dsv49utdll.apps.googleusercontent.com';

  // SharedPreferences Keys
  static const String keyBaseUrl = 'smarttask_base_url';
  static const String keyToken = 'smarttask_jwt_token';
  static const String keyEmail = 'smarttask_user_email';
  static const String keyFullName = 'smarttask_user_name';
  static const String keyAvatar = 'smarttask_user_avatar';
  static const String keyPhone = 'smarttask_user_phone';
  static const String keyAuthProvider = 'smarttask_auth_provider';
  static const String keyHasPassword = 'smarttask_has_password';
  static const String keyEmailVerified = 'smarttask_email_verified';
  static const String keyRoles = 'smarttask_user_roles';
  static const String keyIsAdmin = 'smarttask_user_is_admin';
  static const String keyRememberLogin = 'smarttask_remember_login';
  static const String keyLoginHistory = 'smarttask_login_history';
  static const String keyTheme = 'smarttask_theme';
  static const String keyLanguage = 'smarttask_language';
  static const String keyAiAllowedWorkspaces = 'smarttask_ai_allowed_workspaces';
  static const String keyAutoAddAi = 'smarttask_auto_schedule';
  static const String keyCachedCoords = 'smarttask_user_coords_v1';

  // Endpoints
  static const String notes = '/notes';

  /// Resolves relative backend media paths (e.g. `/api/uploads/avatars/...`, `/uploads/...`)
  /// and rewrites loopback URLs (`http://localhost:8085/...`, `http://127.0.0.1:8085/...`)
  /// into reachable HTTP URLs matching the active [baseUrl].
  static String? resolveMediaUrl(String? url, {String baseUrl = defaultBaseUrl}) {
    if (url == null || url.trim().isEmpty) return null;
    final raw = InputSecurityGuard.stripControlChars(url).trim();
    if (raw.isEmpty || !InputSecurityGuard.isSafeMediaReference(raw)) {
      return null;
    }
    if (raw.length >= 5 && raw.substring(0, 5).toLowerCase() == 'data:') {
      final end = raw.indexOf(',') + 1;
      final header = raw.substring(0, end).toLowerCase();
      return raw.startsWith(header) ? raw : header + raw.substring(end);
    }

    final trimmed = raw.replaceAll('\\', '/');
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final origin = cleanBase.endsWith('/api')
        ? cleanBase.substring(0, cleanBase.length - 4)
        : cleanBase;
    final originUri = Uri.tryParse(origin);

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final parsed = Uri.tryParse(trimmed) ??
          Uri.tryParse(trimmed.replaceAll(' ', '%20'));
      if (parsed != null && originUri != null && originUri.host.isNotEmpty) {
        final host = parsed.host.toLowerCase();
        final isLoopback = host == 'localhost' ||
            host == '127.0.0.1' ||
            host == '0.0.0.0' ||
            host == '::1' ||
            (host == '10.0.2.2' && originUri.host.toLowerCase() != '10.0.2.2');
        if (isLoopback) {
          var rewrittenPath = parsed.path;
          if (rewrittenPath.startsWith('/uploads/') ||
              rewrittenPath.startsWith('/brand/')) {
            rewrittenPath = '/api$rewrittenPath';
          }
          final rewritten = Uri(
            scheme: originUri.scheme,
            userInfo: parsed.userInfo,
            host: originUri.host,
            port: originUri.hasPort ? originUri.port : null,
            path: rewrittenPath,
            query: parsed.hasQuery ? parsed.query : null,
            fragment: parsed.hasFragment ? parsed.fragment : null,
          );
          return rewritten.toString();
        }
      }
      return trimmed.contains(' ') ? trimmed.replaceAll(' ', '%20') : trimmed;
    }

    String relativePath;
    if (trimmed.startsWith('/api/')) {
      relativePath = trimmed;
    } else if (trimmed.startsWith('/uploads/') ||
        trimmed.startsWith('/brand/')) {
      relativePath = '/api$trimmed';
    } else if (trimmed.startsWith('uploads/') ||
        trimmed.startsWith('brand/')) {
      relativePath = '/api/$trimmed';
    } else if (trimmed.startsWith('/')) {
      relativePath = '/api$trimmed';
    } else {
      relativePath = '/api/$trimmed';
    }

    final safePath = relativePath.contains(' ')
        ? relativePath.replaceAll(' ', '%20')
        : relativePath;
    return '$origin$safePath';
  }
}

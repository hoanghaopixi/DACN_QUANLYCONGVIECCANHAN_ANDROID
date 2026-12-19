import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/api_constants.dart';
import '../models/auth_models.dart';
import 'api_client.dart';

class AuthService {
  final Dio _dio = ApiClient.instance.dio;

  Future<AuthResponse> login(String email, String password) async {
    final res = await _dio.post('/auth/login', data: {
      'email': email.trim(),
      'password': password,
    });
    return AuthResponse.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<Map<String, dynamic>> sendRegisterOtp({
    required String fullName,
    required String email,
  }) async {
    final res = await _dio.post('/auth/register/send-otp', data: {
      'fullName': fullName.trim(),
      'email': email.trim(),
    });
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<AuthResponse> register({
    required String fullName,
    required String email,
    required String password,
    required String otp,
  }) async {
    final res = await _dio.post('/auth/register', data: {
      'fullName': fullName.trim(),
      'email': email.trim(),
      'password': password,
      'otp': otp.trim(),
    });
    return AuthResponse.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<AuthResponse> loginWithGoogle({
    required String accessToken,
  }) async {
    final res = await _dio.post('/auth/google', data: {
      'accessToken': accessToken,
    });
    return AuthResponse.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<Map<String, dynamic>> forgotPassword(String email) async {
    final res = await _dio.post('/auth/forgot-password', data: {
      'email': email.trim(),
    });
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> verifyOtp(String email, String otp) async {
    final res = await _dio.post('/auth/verify-otp', data: {
      'email': email.trim(),
      'otp': otp.trim(),
    });
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final res = await _dio.post('/auth/reset-password', data: {
      'email': email.trim(),
      'otp': otp.trim(),
      'newPassword': newPassword,
    });
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<AuthResponse> getProfile({String? savedToken}) async {
    final res = await _dio.get('/auth/me', options: savedToken == null
        ? null
        : Options(headers: {'Authorization': 'Bearer $savedToken'}));
    return AuthResponse.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<AuthResponse> updateProfile({
    String? fullName,
    String? phone,
    String? avatarUrl,
  }) async {
    final res = await _dio.put('/auth/profile', data: {
      if (fullName != null) 'fullName': fullName.trim(),
      if (phone != null) 'phone': phone.trim(),
      'avatarUrl': ?avatarUrl,
    });
    return AuthResponse.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _dio.post('/auth/change-password', data: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
  }

  Future<AuthResponse> setInitialPassword({
    required String username,
    required String newPassword,
  }) async {
    final res = await _dio.post('/auth/set-password', data: {
      'username': username.trim(),
      'newPassword': newPassword,
    });
    return AuthResponse.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  static const String adminEmail = 'admin@gmail.com';

  Future<bool> verifyPassword(String password) async {
    await _dio.post('/auth/verify-password', data: {'password': password});
    return true;
  }

  /// Verifies the password for `admin@gmail.com` without altering the current
  /// user's session, stored token, or triggering global 401 logout handling.
  Future<void> verifyAdminPassword(
    String password, {
    String? currentEmail,
  }) async {
    if (currentEmail != null &&
        currentEmail.trim().toLowerCase() == adminEmail) {
      try {
        await verifyPassword(password);
        return;
      } on DioException catch (e) {
        // If current session token expired (401), fall back to credential check.
        if (e.response?.statusCode != 401) rethrow;
      }
    }

    await ApiClient.instance.ensureReachableLocalBaseUrl();

    final probe = Dio(
      BaseOptions(
        baseUrl: ApiClient.instance.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        sendTimeout: const Duration(seconds: 15),
        contentType: Headers.jsonContentType,
        headers: const {'Accept': 'application/json'},
      ),
    );
    var closeAfterLogout = false;
    try {
      final res = await probe.post('/auth/login', data: {
        'email': adminEmail,
        'password': password,
      });
      final data = res.data is Map
          ? Map<String, dynamic>.from(res.data as Map)
          : null;
      final tempToken = data?['token']?.toString().trim();
      if (tempToken == null || tempToken.isEmpty) {
        throw DioException(
          requestOptions: res.requestOptions,
          response: res,
          type: DioExceptionType.badResponse,
        );
      }
      closeAfterLogout = true;
      unawaited(
        probe
            .post(
              '/auth/logout',
              options:
                  Options(headers: {'Authorization': 'Bearer $tempToken'}),
            )
            .then<void>((_) {}, onError: (Object _) {})
            .whenComplete(() => probe.close()),
      );
    } finally {
      if (!closeAfterLogout) {
        probe.close();
      }
    }
  }

  Future<Map<String, dynamic>> sendEmailVerificationOtp() async {
    final res = await _dio.post('/auth/email-verification/send-otp');
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<AuthResponse> verifyAccountEmail(String otp) async {
    final res = await _dio.post('/auth/email-verification/verify', data: {
      'otp': otp.trim(),
    });
    return AuthResponse.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<String?> uploadAvatar(String filePath, String fileName) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        filename: fileName,
        contentType: inferUploadMediaType(fileName),
      ),
    });
    final res = await _dio.post(
      '/auth/upload-avatar',
      data: formData,
      options: Options(
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 60),
      ),
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return data['avatarUrl']?.toString();
  }

  Future<List<UserSessionItem>> getActiveSessions() async {
    final res = await _dio.get('/auth/sessions');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => UserSessionItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> revokeSession(int sessionId) async {
    await _dio.delete('/auth/sessions/$sessionId');
  }

  Future<void> revokeOtherSessions() async {
    await _dio.delete('/auth/sessions/others');
  }

  Future<void> logoutRemote() async {
    final token = ApiClient.instance.token;
    if (token == null || token.trim().isEmpty) return;
    try {
      await _dio.post(
        '/auth/logout',
        options: Options(headers: {'Authorization': 'Bearer ${token.trim()}'}),
      );
    } catch (_) {}
  }

  // Local persistence helpers
  Future<void> saveSession(AuthResponse auth, {bool remember = true}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(ApiConstants.keyRememberLogin, remember);
    if (auth.token != null && auth.token!.isNotEmpty) {
      ApiClient.instance.setToken(auth.token);
    }
    if (!remember) {
      // Không lưu token hay khóa phiên hoạt động xuống disk khi tắt "Ghi nhớ đăng nhập"
      // (chỉ giữ danh sách chọn tài khoản gần đây không kèm savedToken).
      await prefs.remove(ApiConstants.keyToken);
      await prefs.remove(ApiConstants.keyEmail);
      await prefs.remove(ApiConstants.keyFullName);
      await prefs.remove(ApiConstants.keyAvatar);
      await prefs.remove(ApiConstants.keyPhone);
      await prefs.remove(ApiConstants.keyAuthProvider);
      await prefs.remove(ApiConstants.keyHasPassword);
      await prefs.remove(ApiConstants.keyEmailVerified);
      await prefs.remove(ApiConstants.keyRoles);
      await prefs.remove(ApiConstants.keyIsAdmin);
    } else {
      if (auth.token != null && auth.token!.isNotEmpty) {
        await prefs.setString(ApiConstants.keyToken, auth.token!);
      }
      if (auth.email != null) {
        await prefs.setString(ApiConstants.keyEmail, auth.email!);
      }
      if (auth.fullName != null) {
        await prefs.setString(ApiConstants.keyFullName, auth.fullName!);
      }
      if (auth.avatarUrl != null && auth.avatarUrl!.trim().isNotEmpty) {
        await prefs.setString(ApiConstants.keyAvatar, auth.avatarUrl!.trim());
      } else {
        await prefs.remove(ApiConstants.keyAvatar);
      }
      if (auth.phone != null) {
        await prefs.setString(ApiConstants.keyPhone, auth.phone!);
      } else {
        await prefs.remove(ApiConstants.keyPhone);
      }
      if (auth.authProvider != null) {
        await prefs.setString(ApiConstants.keyAuthProvider, auth.authProvider!);
      }
      if (auth.hasPassword != null) {
        await prefs.setBool(ApiConstants.keyHasPassword, auth.hasPassword!);
      }
      if (auth.emailVerified != null) {
        await prefs.setBool(ApiConstants.keyEmailVerified, auth.emailVerified!);
      }
      await prefs.setStringList(ApiConstants.keyRoles, auth.roles);
      await prefs.setBool(ApiConstants.keyIsAdmin, auth.isAdmin);
    }

    if (auth.email != null && auth.email!.isNotEmpty) {
      await _upsertLoginHistory(
        LoginHistoryAccount(
          email: auth.email!,
          fullName: auth.fullName ?? auth.email!,
          avatarUrl: auth.avatarUrl,
          authProvider: auth.authProvider,
          lastLoginAt: DateTime.now().toIso8601String(),
          remembered: remember,
          savedToken: remember ? auth.token : null,
        ),
      );
    }
  }

  Future<AuthResponse?> loadSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(ApiConstants.keyRememberLogin) == false) return null;
    final token = prefs.getString(ApiConstants.keyToken);
    if (token == null || token.isEmpty) return null;
    ApiClient.instance.setToken(token);
    final savedRoles = prefs.getStringList(ApiConstants.keyRoles) ?? const [];
    final savedIsAdmin = prefs.getBool(ApiConstants.keyIsAdmin) ??
        savedRoles.any((r) =>
            r.toUpperCase() == 'ROLE_ADMIN' || r.toUpperCase() == 'ADMIN');
    return AuthResponse(
      token: token,
      email: prefs.getString(ApiConstants.keyEmail),
      fullName: prefs.getString(ApiConstants.keyFullName),
      roles: savedRoles,
      isAdmin: savedIsAdmin,
      avatarUrl: prefs.getString(ApiConstants.keyAvatar),
      phone: prefs.getString(ApiConstants.keyPhone),
      authProvider: prefs.getString(ApiConstants.keyAuthProvider),
      hasPassword: prefs.getBool(ApiConstants.keyHasPassword),
      emailVerified: prefs.getBool(ApiConstants.keyEmailVerified),
    );
  }

  Future<void> clearSession() async {
    ApiClient.instance.setToken(null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(ApiConstants.keyToken);
    await prefs.remove(ApiConstants.keyEmail);
    await prefs.remove(ApiConstants.keyFullName);
    await prefs.remove(ApiConstants.keyAvatar);
    await prefs.remove(ApiConstants.keyPhone);
    await prefs.remove(ApiConstants.keyAuthProvider);
    await prefs.remove(ApiConstants.keyHasPassword);
    await prefs.remove(ApiConstants.keyEmailVerified);
    await prefs.remove(ApiConstants.keyRoles);
    await prefs.remove(ApiConstants.keyIsAdmin);
    await prefs.remove(ApiConstants.keyCachedCoords);
  }

  Future<List<LoginHistoryAccount>> getLoginHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(ApiConstants.keyLoginHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((e) => LoginHistoryAccount.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.email.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _upsertLoginHistory(LoginHistoryAccount account) async {
    final list = await getLoginHistory();
    list.removeWhere(
        (e) => e.email.toLowerCase() == account.email.toLowerCase());
    list.insert(0, account);
    final trimmed = list.take(6).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      ApiConstants.keyLoginHistory,
      jsonEncode(trimmed.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> removeLoginHistory(String email) async {
    final list = await getLoginHistory();
    list.removeWhere((e) => e.email.toLowerCase() == email.toLowerCase());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      ApiConstants.keyLoginHistory,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
  }
}

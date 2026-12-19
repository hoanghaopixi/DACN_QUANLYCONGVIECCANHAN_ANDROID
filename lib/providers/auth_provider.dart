import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants/api_constants.dart';
import '../core/utils/api_error_parser.dart';
import '../data/models/auth_models.dart';
import '../data/services/api_client.dart';
import '../data/services/auth_service.dart';
import '../data/services/google_oauth_helper.dart';
import '../data/services/home_widget_sync_service.dart';
import '../data/services/realtime_service.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService = AuthService();

  bool _initialized = false;
  bool _isLoggedIn = false;
  bool _isLoading = false;
  bool _isLoggingOut = false;
  String? _errorMessage;
  String? _successMessage;

  AuthResponse? _currentUser;
  int _sessionEpoch = 0;
  int _profileRevision = 0;
  bool _rememberLogin = false;
  Future<void> _pendingWrite = Future.value();

  bool _isCurrent(int epoch) => epoch == _sessionEpoch && !_isLoggingOut;

  // Ghi tuần tự để thao tác đăng xuất luôn xóa sau lần ghi đang chạy.
  Future<bool> _saveUser(int epoch, AuthResponse user, {bool? remember}) async {
    if (!_isCurrent(epoch)) return false;
    final keep = remember ?? _rememberLogin;
    final write = _pendingWrite.then((_) async {
      if (_isCurrent(epoch)) {
        await _authService.saveSession(user, remember: keep);
      }
    });
    // Lỗi được trả cho nơi gọi, không làm hỏng hàng đợi cho lần tiếp theo.
    _pendingWrite = write.catchError((Object _) {});
    await write;
    if (!_isCurrent(epoch)) return false;
    _currentUser = user;
    _rememberLogin = keep;
    return true;
  }

  Future<bool> _finishLogin(int epoch, AuthResponse user, bool remember) async {
    if (!await _saveUser(epoch, user, remember: remember)) return false;
    final history = await _authService.getLoginHistory();
    if (!_isCurrent(epoch)) return false;
    _loginHistory = history;
    _isLoggedIn = true;
    _isLoading = false;
    notifyListeners();
    return true;
  }
  List<LoginHistoryAccount> _loginHistory = [];
  List<UserSessionItem> _activeSessions = [];
  bool _isLoadingSessions = false;

  // OTP countdown
  int _otpCountdown = 0;
  Timer? _otpTimer;

  // Forgot password state
  int _forgotStep = 1; // 1 = email, 2 = otp + new password
  String _forgotEmail = '';

  // Register state
  int _registerStep = 1; // 1 = info, 2 = otp + password
  String _registerName = '';
  String _registerEmail = '';

  StreamSubscription<void>? _unauthSub;
  final _sessionClearedController = StreamController<void>.broadcast();
  bool _handlingUnauthorized = false;

  Stream<void> get onSessionCleared => _sessionClearedController.stream;

  AuthProvider() {
    _unauthSub = ApiClient.instance.onUnauthorized.listen((_) async {
      if (_isLoggedIn && !_isLoggingOut && !_handlingUnauthorized) {
        _handlingUnauthorized = true;
        try {
          await logout(silent: true);
          _errorMessage = 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';
          notifyListeners();
        } finally {
          _handlingUnauthorized = false;
        }
      }
    });
  }

  bool get initialized => _initialized;
  bool get isLoggedIn => _isLoggedIn;
  bool get isLoading => _isLoading;
  bool get isLoggingOut => _isLoggingOut;
  String? get errorMessage => _errorMessage;
  String? get successMessage => _successMessage;
  AuthResponse? get currentUser => _currentUser;
  String? get userEmail => _currentUser?.email;
  String? get userName => _currentUser?.fullName;
  String? get userAvatarUrl =>
      ApiClient.instance.resolveMediaUrl(_currentUser?.avatarUrl);
  String? get userPhone => _currentUser?.phone;
  String? get authProvider => _currentUser?.authProvider;
  bool get hasPassword => _currentUser?.hasPassword ?? true;
  bool get emailVerified => _currentUser?.emailVerified ?? false;
  bool get isAdmin => _currentUser?.isAdmin ?? false;
  List<String> get userRoles => _currentUser?.roles ?? const [];
  List<LoginHistoryAccount> get loginHistory => _loginHistory;
  List<UserSessionItem> get activeSessions => _activeSessions;
  bool get isLoadingSessions => _isLoadingSessions;
  int get otpCountdown => _otpCountdown;
  int get forgotStep => _forgotStep;
  String get forgotEmail => _forgotEmail;
  int get registerStep => _registerStep;
  String get registerName => _registerName;
  String get registerEmail => _registerEmail;

  Future<void> init() async {
    await ApiClient.instance.init();
    _loginHistory = await _authService.getLoginHistory();
    final saved = await _authService.loadSavedSession();
    final prefs = await SharedPreferences.getInstance();
    final remember = prefs.getBool(ApiConstants.keyRememberLogin) ?? true;
    if (saved != null && saved.token != null && remember) {
      _currentUser = saved;
      _rememberLogin = remember;
      _isLoggedIn = true;
      // Silently verify & refresh profile in background
      refreshProfile(silent: true);
    } else if (!remember) {
      await _authService.clearSession();
    }
    _initialized = true;
    notifyListeners();
  }

  void clearMessages() {
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
  }

  Future<bool> login(String email, String password,
      {bool remember = true}) async {
    if (_isLoggingOut || _isLoading) return false;
    final epoch = ++_sessionEpoch;
    _isLoading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
    try {
      final res = await _authService.login(email, password);
      return await _finishLogin(epoch, res, remember);
    } catch (e) {
      if (!_isCurrent(epoch)) return false;
      _isLoading = false;
      _errorMessage = ApiErrorParser.parse(e,
          defaultMessage: 'Email hoặc mật khẩu không chính xác.');
      notifyListeners();
      return false;
    }
  }

  Future<bool> loginWithSavedAccount(LoginHistoryAccount account) async {
    if (_isLoggingOut || _isLoading) return false;
    if (account.savedToken == null || account.savedToken!.isEmpty) {
      _errorMessage =
          'Phiên đã lưu không còn khả dụng. Vui lòng nhập mật khẩu hoặc đăng nhập Google.';
      notifyListeners();
      return false;
    }
    final epoch = ++_sessionEpoch;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final profile = await _authService.getProfile(savedToken: account.savedToken);
      final resolvedToken =
          (profile.token != null && profile.token!.isNotEmpty)
              ? profile.token
              : account.savedToken;
      final merged = AuthResponse(
        token: resolvedToken,
        email: profile.email ?? account.email,
        fullName: profile.fullName ?? account.fullName,
        role: profile.role,
        roles: profile.roles,
        isAdmin: profile.isAdmin,
        avatarUrl: profile.avatarUrl ?? account.avatarUrl,
        phone: profile.phone,
        authProvider: profile.authProvider ?? account.authProvider,
        hasPassword: profile.hasPassword,
        emailVerified: profile.emailVerified,
      );
      return await _finishLogin(epoch, merged, true);
    } catch (e) {
      if (!_isCurrent(epoch)) return false;
      _isLoading = false;
      _errorMessage =
          'Phiên đã hết hạn cho tài khoản ${account.email}. Vui lòng đăng nhập lại.';
      notifyListeners();
      return false;
    }
  }

  Future<void> removeSavedHistoryAccount(String email) async {
    await _authService.removeLoginHistory(email);
    _loginHistory = await _authService.getLoginHistory();
    notifyListeners();
  }

  Future<bool> loginWithGoogle({bool remember = true, String? loginHint}) async {
    if (_isLoggingOut || _isLoading) return false;
    final epoch = ++_sessionEpoch;
    _isLoading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();

    String? resolvedHint = loginHint;

    try {
      AuthResponse? res;

      // 1. Ưu tiên gọi API đăng nhập Google native của Android (Google Play Services).
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final googleSignIn = GoogleSignIn(
          scopes: const ['openid', 'email', 'profile'],
          serverClientId: ApiConstants.googleServerClientId,
        );
        try {
          await googleSignIn.signOut().catchError((_) => null);
          final account = await googleSignIn.signIn();
          if (account == null) {
            // Người dùng chủ động hủy hộp thoại chọn tài khoản Google của Android.
            _isLoading = false;
            notifyListeners();
            return false;
          }
          resolvedHint = account.email;
          final googleAuth = await account.authentication;
          final nativeAccessToken = googleAuth.accessToken;

          if (nativeAccessToken != null && nativeAccessToken.isNotEmpty) {
            try {
              res = await _authService.loginWithGoogle(
                accessToken: nativeAccessToken,
              );
            } on DioException catch (e) {
              final status = e.response?.statusCode;
              // Nếu backend chỉ xác thực access_token của Web Client ID (400/401/403),
              // tự động chuyển mượt sang OAuth Web Client ID với email vừa chọn.
              if (status != 400 && status != 401 && status != 403) {
                rethrow;
              }
            }
          }
        } on PlatformException catch (e) {
          // ApiException: 10 (DEVELOPER_ERROR) / 12500: chưa cấu hình Android OAuth Client (SHA-1)
          // trên Google Cloud Console -> tự fallback sang OAuth Web Client ID.
          final msg = '${e.code} ${e.message ?? ''}'.toLowerCase();
          final isConfigError = msg.contains('sign_in_failed') ||
              msg.contains('apiexception: 10') ||
              msg.contains('12500') ||
              msg.contains('developer_error');
          if (!isConfigError) {
            rethrow;
          }
        }
      }

      // 2. Fallback an toàn khi Android OAuth SHA-1 chưa đăng ký trên Google Cloud Console
      // hoặc backend chỉ chấp nhận access_token thuộc Web Client ID.
      if (res == null) {
        final accessToken =
            await GoogleOAuthHelper.signIn(loginHint: resolvedHint);
        if (accessToken == null || accessToken.isEmpty) {
          _isLoading = false;
          notifyListeners();
          return false;
        }
        res = await _authService.loginWithGoogle(accessToken: accessToken);
      }

      return await _finishLogin(epoch, res, remember);
    } catch (e) {
      if (!_isCurrent(epoch)) return false;
      _isLoading = false;
      _errorMessage = ApiErrorParser.parse(e,
          defaultMessage: 'Đăng nhập Google không thành công.');
      notifyListeners();
      return false;
    }
  }

  // Register 2-step OTP
  Future<bool> sendRegisterOtp(String fullName, String email) async {
    _isLoading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
    try {
      await _authService.sendRegisterOtp(fullName: fullName, email: email);
      _registerName = fullName.trim();
      _registerEmail = email.trim();
      _registerStep = 2;
      _startOtpTimer(60);
      _successMessage = 'Mã OTP xác thực đã được gửi tới $_registerEmail';
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> completeRegister({
    required String otp,
    required String password,
    bool remember = true,
  }) async {
    if (_isLoggingOut || _isLoading) return false;
    final epoch = ++_sessionEpoch;
    _isLoading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
    try {
      final res = await _authService.register(
        fullName: _registerName,
        email: _registerEmail,
        password: password,
        otp: otp,
      );
      if (!_isCurrent(epoch)) return false;
      _registerStep = 1;
      _stopOtpTimer();
      return await _finishLogin(epoch, res, remember);
    } catch (e) {
      if (!_isCurrent(epoch)) return false;
      _isLoading = false;
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }
  }

  void resetRegisterFlow() {
    _registerStep = 1;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
  }

  // Forgot Password 2-step OTP
  Future<bool> sendForgotOtp(String email) async {
    _isLoading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
    try {
      await _authService.forgotPassword(email);
      _forgotEmail = email.trim();
      _forgotStep = 2;
      _startOtpTimer(60);
      _successMessage = 'Mã OTP đặt lại mật khẩu đã được gửi tới $_forgotEmail';
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> resetPasswordWithOtp({
    required String otp,
    required String newPassword,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
    try {
      await _authService.verifyOtp(_forgotEmail, otp);
      await _authService.resetPassword(
        email: _forgotEmail,
        otp: otp,
        newPassword: newPassword,
      );
      _forgotStep = 1;
      _stopOtpTimer();
      _successMessage =
          'Đặt lại mật khẩu thành công! Vui lòng đăng nhập bằng mật khẩu mới.';
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }
  }

  void resetForgotFlow() {
    _forgotStep = 1;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
  }

  // Chỉ giữ quyền cũ nếu phản hồi hoàn toàn không có thông tin phân quyền.
  AuthResponse _mergeProfile(AuthResponse profile, {
    String? fullName, String? avatarUrl, String? phone,
    bool replaceContacts = false, bool? hasPassword, bool? emailVerified,
  }) {
    final current = _currentUser;
    return AuthResponse(
      token: profile.token?.isNotEmpty == true ? profile.token : current?.token,
      email: profile.email ?? current?.email,
      fullName: profile.fullName ?? fullName ?? current?.fullName,
      role: profile.hasRoleInfo ? profile.role : current?.role,
      roles: profile.hasRoleInfo ? profile.roles : (current?.roles ?? const []),
      isAdmin: profile.hasRoleInfo ? profile.isAdmin : (current?.isAdmin ?? false),
      avatarUrl: replaceContacts ? avatarUrl : profile.avatarUrl ?? current?.avatarUrl,
      phone: replaceContacts ? phone : profile.phone ?? current?.phone,
      authProvider: profile.authProvider ?? current?.authProvider,
      hasPassword: hasPassword ?? profile.hasPassword ?? current?.hasPassword,
      emailVerified: emailVerified ?? profile.emailVerified ?? current?.emailVerified,
    );
  }

  Future<void> refreshProfile({bool silent = false}) async {
    if (!_isLoggedIn || _isLoggingOut) return;
    final epoch = _sessionEpoch;
    final revision = ++_profileRevision;
    try {
      final profile = await _authService.getProfile();
      if (!_isCurrent(epoch) || revision != _profileRevision) return;
      final user = _mergeProfile(profile, replaceContacts: true,
          avatarUrl: profile.avatarUrl, phone: profile.phone);
      if (await _saveUser(epoch, user)) notifyListeners();
    } catch (_) {
      if (!silent && _isCurrent(epoch) && revision == _profileRevision) rethrow;
    }
  }

  Future<bool> updateProfile(
      {String? fullName, String? phone, String? avatarUrl}) async {
    final epoch = _sessionEpoch;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final updated = await _authService.updateProfile(
        fullName: fullName,
        phone: phone,
        avatarUrl: avatarUrl,
      );
      if (!_isCurrent(epoch)) return false;
      _profileRevision++;
      final clearedAvatar = avatarUrl != null && avatarUrl.trim().isEmpty;
      final resolvedAvatar = clearedAvatar
          ? null
          : (updated.avatarUrl ?? avatarUrl ?? _currentUser?.avatarUrl);
      final clearedPhone = phone != null && phone.trim().isEmpty;
      final resolvedPhone = clearedPhone
          ? null
          : (updated.phone ?? phone ?? _currentUser?.phone);
      final user = _mergeProfile(updated, fullName: fullName, replaceContacts: true,
          avatarUrl: resolvedAvatar, phone: resolvedPhone);
      if (!await _saveUser(epoch, user)) return false;
      _successMessage = 'Đã cập nhật hồ sơ thành công';
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      if (!_isCurrent(epoch)) return false;
      _isLoading = false;
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }
  }

  Future<String?> uploadAvatar(String filePath, String fileName) async {
    final epoch = _sessionEpoch;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final avatarUrl = await _authService.uploadAvatar(filePath, fileName);
      if (!_isCurrent(epoch)) return null;
      if (avatarUrl != null && _currentUser != null) {
        _profileRevision++;
        final user = _mergeProfile(_currentUser!, replaceContacts: true,
            avatarUrl: avatarUrl, phone: _currentUser!.phone);
        if (!await _saveUser(epoch, user)) return null;
      }
      _isLoading = false;
      notifyListeners();
      return avatarUrl;
    } catch (e) {
      if (!_isCurrent(epoch)) return null;
      _isLoading = false;
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return null;
    }
  }

  Future<bool> changePassword(
      String currentPassword, String newPassword) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _authService.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      _successMessage = 'Đổi mật khẩu thành công';
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> setInitialPassword(String username, String newPassword) async {
    final epoch = _sessionEpoch;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final updated = await _authService.setInitialPassword(
        username: username,
        newPassword: newPassword,
      );
      if (!_isCurrent(epoch)) return false;
      _profileRevision++;
      if (!await _saveUser(epoch, _mergeProfile(updated, hasPassword: true))) return false;
      _successMessage = 'Đã thiết lập mật khẩu đăng nhập thành công';
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      if (!_isCurrent(epoch)) return false;
      _isLoading = false;
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> verifyPassword(String password) async {
    final epoch = _sessionEpoch;
    final verified = await _authService.verifyPassword(password);
    return verified && _isCurrent(epoch) && _isLoggedIn;
  }

  Future<bool> sendAccountVerificationOtp() async {
    try {
      await _authService.sendEmailVerificationOtp();
      _startOtpTimer(60);
      return true;
    } catch (e) {
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> verifyAccountEmail(String otp) async {
    final epoch = _sessionEpoch;
    try {
      final updated = await _authService.verifyAccountEmail(otp);
      if (!_isCurrent(epoch) || _currentUser == null) return false;
      _profileRevision++;
      if (!await _saveUser(epoch, _mergeProfile(updated, emailVerified: true))) return false;
      _stopOtpTimer();
      notifyListeners();
      return true;
    } catch (e) {
      if (!_isCurrent(epoch)) return false;
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }
  }

  Future<void> loadActiveSessions() async {
    final epoch = _sessionEpoch;
    _isLoadingSessions = true;
    notifyListeners();
    try {
      final sessions = await _authService.getActiveSessions();
      if (_isCurrent(epoch)) _activeSessions = sessions;
    } catch (e) {
      if (_isCurrent(epoch)) _errorMessage = ApiErrorParser.parse(e);
    } finally {
      if (_isCurrent(epoch)) {
        _isLoadingSessions = false;
        notifyListeners();
      }
    }
  }

  Future<bool> revokeSession(int sessionId) async {
    try {
      await _authService.revokeSession(sessionId);
      _activeSessions.removeWhere((s) => s.id == sessionId);
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> revokeOtherSessions() async {
    try {
      await _authService.revokeOtherSessions();
      _activeSessions.removeWhere((s) => !s.current);
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = ApiErrorParser.parse(e);
      notifyListeners();
      return false;
    }
  }

  Future<void> logout({bool silent = false}) async {
    if (_isLoggingOut) return;
    _isLoggingOut = true;
    _sessionEpoch++;
    RealtimeService.instance.stop();
    try {
      await _pendingWrite;
      if (!silent) {
        notifyListeners();
        final startedAt = DateTime.now();
        final emailNorm = (_currentUser?.email ?? '').trim().toLowerCase();
        final isRememberedInHistory = emailNorm.isNotEmpty &&
            _loginHistory.any(
              (e) =>
                  e.email.trim().toLowerCase() == emailNorm &&
                  e.remembered &&
                  (e.savedToken != null && e.savedToken!.isNotEmpty),
            );
        if (!isRememberedInHistory) {
          await _authService.logoutRemote();
        }
        try {
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
            await GoogleSignIn().signOut();
          }
        } catch (_) {}
        final elapsed = DateTime.now().difference(startedAt);
        const minDelay = Duration(milliseconds: 500);
        if (elapsed < minDelay) {
          await Future.delayed(minDelay - elapsed);
        }
      } else {
        try {
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
            await GoogleSignIn().signOut();
          }
        } catch (_) {}
      }
      await _authService.clearSession();
    } finally {
      ApiClient.instance.setToken(null);
      _rememberLogin = false;
      _isLoading = false;
      _isLoadingSessions = false;
      _currentUser = null;
      _isLoggedIn = false;
      _isLoggingOut = false;
      _activeSessions = [];
      _stopOtpTimer();
      unawaited(HomeWidgetSyncService.clearWidget());
      unawaited(HomeWidgetSyncService.clearNoteWidget());
      if (!_sessionClearedController.isClosed) {
        _sessionClearedController.add(null);
      }
      notifyListeners();
    }
  }

  void _startOtpTimer(int seconds) {
    _stopOtpTimer();
    _otpCountdown = seconds;
    _otpTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_otpCountdown <= 1) {
        _otpCountdown = 0;
        timer.cancel();
      } else {
        _otpCountdown--;
      }
      notifyListeners();
    });
  }

  void _stopOtpTimer() {
    _otpTimer?.cancel();
    _otpTimer = null;
    _otpCountdown = 0;
  }

  @override
  void dispose() {
    _sessionEpoch++;
    _stopOtpTimer();
    _unauthSub?.cancel();
    _sessionClearedController.close();
    super.dispose();
  }
}

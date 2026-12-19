import 'dart:async';
import 'dart:io' show HttpClient, Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/api_constants.dart';
import '../../core/localization/app_strings.dart';
import '../../core/security/input_security_guard.dart';

/// Suy luận MIME type chính xác cho tệp upload (ảnh, video, tài liệu) để Spring Boot
/// nhận diện đúng Content-Type từng part trong multipart/form-data.
DioMediaType? inferUploadMediaType(String fileName) {
  final lower = fileName.trim().toLowerCase();
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
    return DioMediaType('image', 'jpeg');
  }
  if (lower.endsWith('.png')) return DioMediaType('image', 'png');
  if (lower.endsWith('.gif')) return DioMediaType('image', 'gif');
  if (lower.endsWith('.webp')) return DioMediaType('image', 'webp');
  if (lower.endsWith('.mp4')) return DioMediaType('video', 'mp4');
  if (lower.endsWith('.webm')) return DioMediaType('video', 'webm');
  if (lower.endsWith('.mov')) return DioMediaType('video', 'quicktime');
  if (lower.endsWith('.pdf')) return DioMediaType('application', 'pdf');
  if (lower.endsWith('.docx')) {
    return DioMediaType(
      'application',
      'vnd.openxmlformats-officedocument.wordprocessingml.document',
    );
  }
  if (lower.endsWith('.xlsx')) {
    return DioMediaType(
      'application',
      'vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }
  if (lower.endsWith('.txt')) return DioMediaType('text', 'plain');
  return null;
}

class ApiClient {
  ApiClient._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 60),
        contentType: Headers.jsonContentType,
        headers: {'Accept': 'application/json'},
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Lớp 1 bảo mật: Kiểm tra path traversal & SQL injection trên query parameters trước khi gửi đi
          final securityError = InputSecurityGuard.inspectAndSanitizeRequest(
            options,
          );
          if (securityError != null) {
            return handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 400,
                  data: {'message': securityError},
                ),
                message: securityError,
              ),
            );
          }

          options.headers['X-App-Language'] = _isEnglish ? 'en' : 'vi';
          final explicitAuth =
              (options.headers['Authorization'] ??
                      options.headers['authorization'])
                  ?.toString()
                  .trim();
          if (explicitAuth != null &&
              explicitAuth.toLowerCase().startsWith('bearer ')) {
            options.extra['_sentToken'] = explicitAuth.substring(7).trim();
          } else if (_token != null && _token!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $_token';
            options.extra['_sentToken'] = _token!.trim();
          }
          // Với FormData, xóa Content-Type mặc định (application/json) và để contentType = null
          // để Dio 5 tự động sinh `multipart/form-data; boundary=...` chuẩn xác.
          if (options.data is FormData) {
            options.headers.remove('Content-Type');
            options.headers.remove('content-type');
            options.contentType = null;
          }
          // Các endpoint AI và báo cáo năng suất có gọi Gemini cần timeout dài hơn (120s).
          if (options.path.contains('/ai/') ||
              options.path.contains('/productivity/')) {
            final currentReceive = options.receiveTimeout;
            if (currentReceive == null || currentReceive.inSeconds < 120) {
              options.receiveTimeout = const Duration(seconds: 120);
            }
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final req = error.requestOptions;
          final status = error.response?.statusCode;
          final isConnectionFailure =
              error.type == DioExceptionType.connectionError ||
              error.type == DioExceptionType.connectionTimeout;

          if (isConnectionFailure &&
              req.extra['_fallbackTried'] != true &&
              !kIsWeb &&
              Platform.isAndroid &&
              _isDefaultHttpAdapter()) {
            final switched = await _tryFallbackLocalBaseUrl();
            if (switched) {
              req.extra['_fallbackTried'] = true;
              req.baseUrl = _baseUrl;
              try {
                final retryRes = await _dio.fetch<dynamic>(req);
                return handler.resolve(retryRes);
              } on DioException catch (retryErr) {
                return handler.next(retryErr);
              }
            }
          }

          final isGet = req.method.toUpperCase() == 'GET';
          final alreadyRetried = req.extra['_retried'] == true;
          final isMaintenance =
              status == 503 &&
              error.response?.data is Map &&
              (error.response!.data as Map)['maintenanceMode'] == true;
          final isTransient =
              !isMaintenance &&
              (error.type == DioExceptionType.connectionError ||
                  error.type == DioExceptionType.receiveTimeout ||
                  status == 502 ||
                  status == 503 ||
                  status == 504);

          if (isGet && !alreadyRetried && isTransient) {
            req.extra['_retried'] = true;
            await Future<void>.delayed(const Duration(milliseconds: 400));
            try {
              final retryRes = await _dio.fetch<dynamic>(req);
              return handler.resolve(retryRes);
            } on DioException catch (retryErr) {
              return handler.next(retryErr);
            }
          }

          final path = req.path;
          final isAuthAttempt =
              path.contains('/auth/login') ||
              path.contains('/auth/logout') ||
              path.contains('/auth/register') ||
              path.contains('/auth/google') ||
              path.contains('/auth/forgot-password') ||
              path.contains('/auth/verify-otp') ||
              path.contains('/auth/reset-password') ||
              path.contains('/auth/verify-password') ||
              path.contains('/auth/change-password') ||
              path.contains('/auth/set-password') ||
              path.contains('/auth/email-verification') ||
              path.contains('/realtime/stream');
          if (status == 401 && !isAuthAttempt) {
            var sentToken = (req.extra['_sentToken'] ?? '').toString().trim();
            if (sentToken.isEmpty) {
              final rawAuth =
                  (req.headers['Authorization'] ??
                          req.headers['authorization'] ??
                          '')
                      .toString()
                      .trim();
              if (rawAuth.toLowerCase().startsWith('bearer ')) {
                sentToken = rawAuth.substring(7).trim();
              }
            }
            final activeToken = _token?.trim() ?? '';
            // Chỉ kích hoạt đăng xuất khi request bị 401 dùng đúng token hiện tại
            if (activeToken.isNotEmpty && sentToken == activeToken) {
              final now = DateTime.now();
              if (_lastUnauthorizedAt == null ||
                  now.difference(_lastUnauthorizedAt!).inMilliseconds > 1500) {
                _lastUnauthorizedAt = now;
                _unauthorizedController.add(null);
              }
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  static final ApiClient instance = ApiClient._internal();

  late final Dio _dio;
  String _baseUrl = ApiConstants.defaultBaseUrl;
  String? _token;
  bool _isEnglish = false;
  DateTime? _lastUnauthorizedAt;
  final _unauthorizedController = StreamController<void>.broadcast();
  final _baseUrlChangedController = StreamController<String>.broadcast();

  Dio get dio => _dio;
  String get baseUrl => _baseUrl;
  String? get token => _token;
  bool get isEnglish => _isEnglish;
  Stream<void> get onUnauthorized => _unauthorizedController.stream;
  Stream<String> get onBaseUrlChanged => _baseUrlChangedController.stream;

  static const String adbReverseBaseUrl = 'http://127.0.0.1:8085/api';

  bool _isDefaultHttpAdapter() {
    final adapterName = _dio.httpClientAdapter.runtimeType.toString();
    return adapterName.contains('IOHttpClientAdapter') ||
        adapterName.contains('BrowserHttpClientAdapter');
  }

  Future<bool> _isEndpointReachable(String host, int port) async {
    if (kIsWeb || !Platform.isAndroid) return false;
    final client = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 450);
    try {
      final req = await client
          .getUrl(Uri.parse('http://$host:$port/api/auth/me'))
          .timeout(const Duration(milliseconds: 500));
      final res = await req.close().timeout(const Duration(milliseconds: 500));
      await res.drain<void>();
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> _isLocalhostReverseAvailable() =>
      _isEndpointReachable('127.0.0.1', 8085);

  void _applyBaseUrl(String nextUrl) {
    final changed = _baseUrl != nextUrl;
    _baseUrl = nextUrl;
    _dio.options.baseUrl = nextUrl;
    if (changed && !_baseUrlChangedController.isClosed) {
      _baseUrlChangedController.add(nextUrl);
    }
  }

  Future<bool> _tryFallbackLocalBaseUrl() async {
    if (_baseUrl == ApiConstants.defaultBaseUrl) {
      if (await _isLocalhostReverseAvailable()) {
        _applyBaseUrl(adbReverseBaseUrl);
        return true;
      }
    } else if (_baseUrl == adbReverseBaseUrl) {
      if (!await _isLocalhostReverseAvailable() &&
          await _isEndpointReachable('10.0.2.2', 8085)) {
        _applyBaseUrl(ApiConstants.defaultBaseUrl);
        return true;
      }
    }
    return false;
  }

  /// Ensures local loopback/emulator URL (`127.0.0.1` vs `10.0.2.2`) matches
  /// whichever local path is currently reachable.
  Future<void> ensureReachableLocalBaseUrl() async {
    if (_baseUrl == ApiConstants.defaultBaseUrl ||
        _baseUrl == adbReverseBaseUrl) {
      await _tryFallbackLocalBaseUrl();
    }
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(ApiConstants.keyBaseUrl);
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      var normalized = _normalizeBaseUrl(savedUrl);
      if (normalized == ApiConstants.defaultBaseUrl &&
          await _isLocalhostReverseAvailable()) {
        normalized = adbReverseBaseUrl;
      } else if (normalized == adbReverseBaseUrl &&
          !await _isLocalhostReverseAvailable() &&
          await _isEndpointReachable('10.0.2.2', 8085)) {
        normalized = ApiConstants.defaultBaseUrl;
      }
      _applyBaseUrl(normalized);
    } else if (await _isLocalhostReverseAvailable()) {
      _applyBaseUrl(adbReverseBaseUrl);
    }
    setToken(
      prefs.getBool(ApiConstants.keyRememberLogin) == false
          ? null
          : prefs.getString(ApiConstants.keyToken),
    );
    _isEnglish = isEnglishLanguage(
      prefs.getString(ApiConstants.keyLanguage) ?? '',
    );
  }

  void setEnglishLanguage(bool isEnglish) {
    _isEnglish = isEnglish;
  }

  void setToken(String? token) {
    final next = (token != null && token.trim().isNotEmpty)
        ? token.trim()
        : null;
    if (_token != next) _lastUnauthorizedAt = null;
    _token = next;
  }

  Future<void> setBaseUrl(String rawUrl) async {
    final normalized = _normalizeBaseUrl(rawUrl);
    _applyBaseUrl(normalized);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(ApiConstants.keyBaseUrl, normalized);
  }

  Future<void> resetToDefault() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(ApiConstants.keyBaseUrl);
    final resolved = await _isLocalhostReverseAvailable()
        ? adbReverseBaseUrl
        : ApiConstants.defaultBaseUrl;
    _applyBaseUrl(resolved);
  }

  String _normalizeBaseUrl(String raw) {
    var trimmed = InputSecurityGuard.stripControlChars(raw).trim();
    if (trimmed.isEmpty) return ApiConstants.defaultBaseUrl;
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      if (trimmed.contains('://')) {
        return ApiConstants.defaultBaseUrl;
      }
      trimmed = 'http://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (!trimmed.endsWith('/api')) {
      trimmed = '$trimmed/api';
    }
    return trimmed;
  }

  String? resolveMediaUrl(String? url) {
    return ApiConstants.resolveMediaUrl(url, baseUrl: _baseUrl);
  }

  /// Checks whether the configured backend API server is reachable without triggering logout.
  Future<({bool reachable, bool authenticated, String message})>
  testConnection() async {
    final probe = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 6),
        validateStatus: (code) => code != null && code < 500,
        headers: {
          'Accept': 'application/json',
          if (_token != null && _token!.isNotEmpty)
            'Authorization': 'Bearer $_token',
        },
      ),
    );
    try {
      final res = await probe.get('/auth/me');
      final status = res.statusCode ?? 0;
      if (status == 200) {
        return (
          reachable: true,
          authenticated: true,
          message: 'Kết nối ổn định và phiên đăng nhập hợp lệ',
        );
      }
      if (status == 401 || status == 403) {
        return (
          reachable: true,
          authenticated: false,
          message:
              'Hệ thống đang hoạt động (chưa đăng nhập hoặc phiên hết hạn)',
        );
      }
      return (
        reachable: false,
        authenticated: false,
        message: 'Không thể kết nối lúc này. Vui lòng thử lại.',
      );
    } catch (_) {
      return (
        reachable: false,
        authenticated: false,
        message: 'Không thể kết nối tới $_baseUrl',
      );
    } finally {
      probe.close();
    }
  }
}

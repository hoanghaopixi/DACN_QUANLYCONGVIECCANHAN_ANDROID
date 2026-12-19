import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/api_constants.dart';
import '../../core/localization/app_strings.dart';

/// Kết quả lấy Google OAuth 2.0 Access Token thông qua Chrome Custom Tabs + Loopback,
/// đảm bảo `aud` / `azp` khớp 100% với Web Client ID và `scope` chứa `openid email profile`
/// như yêu cầu của `GoogleIdentityVerifier` trên Backend Spring Boot.
class GoogleOAuthHelper {
  static const int _loopbackPort = 5173;
  static const String _redirectUri = 'http://localhost:$_loopbackPort';

  static HttpServer? _activeServer;

  static String _generateState() {
    final rand = Random.secure();
    final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Mở trang đăng nhập Google trên Chrome Custom Tabs và trả về `access_token`.
  /// Trả về `null` nếu người dùng chủ động đóng cửa sổ hoặc bấm Hủy.
  static Future<String?> signIn({String? loginHint}) async {
    await _closeActiveServer();

    final prefs = await SharedPreferences.getInstance();
    final isEnglish = isEnglishLanguage(
      prefs.getString(ApiConstants.keyLanguage) ?? '',
    );
    final state = _generateState();
    final completer = Completer<String?>();
    HttpServer? server;
    _ResumeCancelObserver? observer;
    Timer? timeoutTimer;

    Future<void> cleanup() async {
      timeoutTimer?.cancel();
      if (observer != null) {
        WidgetsBinding.instance.removeObserver(observer!);
        observer = null;
      }
      if (server != null) {
        try {
          await server!.close(force: true);
        } catch (_) {}
        if (identical(_activeServer, server)) {
          _activeServer = null;
        }
        server = null;
      }
      try {
        await closeInAppWebView();
      } catch (_) {}
    }

    void completeWithValue(String? token) {
      if (!completer.isCompleted) {
        completer.complete(token);
      }
    }

    void completeWithError(Object err) {
      if (!completer.isCompleted) {
        completer.completeError(err);
      }
    }

    try {
      server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        _loopbackPort,
        shared: true,
      );
      _activeServer = server;

      server!.listen((HttpRequest req) async {
        try {
          final path = req.uri.path;
          if (path == '/__oauth_result') {
            final accessToken = req.uri.queryParameters['access_token'] ?? '';
            final returnedState = req.uri.queryParameters['state'] ?? '';
            final error = req.uri.queryParameters['error'] ?? '';

            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write('{"ok":true}');
            await req.response.close();

            if (error.isNotEmpty) {
              if (error == 'access_denied') {
                completeWithValue(null);
              } else {
                completeWithError(
                  Exception('Google từ chối đăng nhập ($error).'),
                );
              }
              return;
            }

            if (returnedState != state) {
              completeWithError(
                Exception(
                  'Phiên xác thực Google không khớp. Vui lòng thử lại.',
                ),
              );
              return;
            }

            if (accessToken.isEmpty) {
              completeWithError(
                Exception('Không nhận được mã xác thực từ Google.'),
              );
              return;
            }

            completeWithValue(accessToken);
            return;
          }

          // Google trả access_token trong URL fragment (#access_token=...)
          // nên trình duyệt gửi GET / về loopback server -> trả trang HTML rút token & quay lại app.
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.html
            ..write(_callbackBridgeHtml(isEnglish));
          await req.response.close();
        } catch (_) {
          try {
            req.response.statusCode = HttpStatus.internalServerError;
            await req.response.close();
          } catch (_) {}
        }
      });

      final params = <String, String>{
        'client_id': ApiConstants.googleServerClientId,
        'redirect_uri': _redirectUri,
        'response_type': 'token',
        'scope': 'email profile openid',
        'prompt': 'select_account',
        'state': state,
        if (loginHint != null && loginHint.trim().isNotEmpty)
          'login_hint': loginHint.trim(),
      };
      final authUri = Uri.https(
        'accounts.google.com',
        '/o/oauth2/v2/auth',
        params,
      );

      observer = _ResumeCancelObserver(
        onAppResumed: () {
          // Chờ ngắn để callback /__oauth_result hoàn tất nếu người dùng vừa đăng nhập xong.
          Future<void>.delayed(const Duration(milliseconds: 1400), () {
            if (!completer.isCompleted) {
              completeWithValue(null);
            }
          });
        },
      );
      WidgetsBinding.instance.addObserver(observer!);

      timeoutTimer = Timer(const Duration(minutes: 3), () {
        if (!completer.isCompleted) {
          completeWithError(
            Exception('Quá thời gian chờ đăng nhập Google. Vui lòng thử lại.'),
          );
        }
      });

      var launched = await launchUrl(
        authUri,
        mode: LaunchMode.inAppBrowserView,
      );
      if (!launched) {
        launched = await launchUrl(
          authUri,
          mode: LaunchMode.externalApplication,
        );
      }
      if (!launched) {
        throw Exception(
          'Không thể mở trình duyệt để đăng nhập Google trên thiết bị này.',
        );
      }

      return await completer.future;
    } finally {
      await cleanup();
    }
  }

  static Future<void> _closeActiveServer() async {
    if (_activeServer != null) {
      try {
        await _activeServer!.close(force: true);
      } catch (_) {}
      _activeServer = null;
    }
  }

  static String _callbackBridgeHtml(bool isEnglish) =>
      '''
<!DOCTYPE html>
<html lang="${isEnglish ? 'en' : 'vi'}">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>SmartTask - ${isEnglish ? 'Completing sign-in' : 'Đang hoàn tất đăng nhập'}</title>
  <style>
    body {
      margin: 0;
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      background: #f8fafc;
      color: #0f172a;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    }
    .card {
      background: #ffffff;
      border: 1px solid #e2e8f0;
      border-radius: 16px;
      padding: 28px 24px;
      max-width: 340px;
      width: calc(100% - 40px);
      text-align: center;
      box-shadow: 0 12px 30px rgba(15, 23, 42, 0.08);
    }
    .spinner {
      width: 32px;
      height: 32px;
      border: 3px solid #d1fae5;
      border-top-color: #10b981;
      border-radius: 50%;
      margin: 0 auto 14px;
      animation: spin 0.8s linear infinite;
    }
    @keyframes spin { to { transform: rotate(360deg); } }
    h2 { margin: 0 0 6px; font-size: 17px; }
    p { margin: 0; font-size: 13px; color: #64748b; line-height: 1.45; }
    .btn {
      display: inline-block;
      margin-top: 16px;
      padding: 10px 18px;
      border-radius: 10px;
      background: #10b981;
      color: #fff;
      text-decoration: none;
      font-weight: 600;
      font-size: 13px;
    }
  </style>
</head>
<body>
  <div class="card">
    <div class="spinner"></div>
    <h2 id="title">${isEnglish ? 'Verifying your Google account…' : 'Đang xác thực tài khoản Google...'}</h2>
    <p id="desc">${isEnglish ? 'Returning you to the SmartTask app.' : 'Đang đưa bạn quay lại ứng dụng SmartTask.'}</p>
    <a class="btn" href="smarttask://oauth-done">${isEnglish ? 'Back to SmartTask' : 'Quay lại SmartTask'}</a>
  </div>
  <script>
    (function () {
      var hash = window.location.hash ? window.location.hash.substring(1) : '';
      var query = window.location.search ? window.location.search.substring(1) : '';
      var params = new URLSearchParams(hash || query);
      var accessToken = params.get('access_token') || '';
      var state = params.get('state') || '';
      var error = params.get('error') || '';
      if (error) {
        document.getElementById('title').textContent = '${isEnglish ? 'Google sign-in canceled' : 'Đã hủy đăng nhập Google'}';
        document.getElementById('desc').textContent = '${isEnglish ? 'Returning to SmartTask…' : 'Đang quay lại ứng dụng SmartTask...'}';
      }
      var target = '/__oauth_result?access_token=' + encodeURIComponent(accessToken)
        + '&state=' + encodeURIComponent(state)
        + '&error=' + encodeURIComponent(error);
      fetch(target, { method: 'GET', keepalive: true })
        .catch(function () {})
        .finally(function () {
          setTimeout(function () {
            window.location.replace('smarttask://oauth-done');
          }, 90);
        });
    })();
  </script>
</body>
</html>
''';
}

class _ResumeCancelObserver with WidgetsBindingObserver {
  final VoidCallback onAppResumed;
  bool _hasPaused = false;

  _ResumeCancelObserver({required this.onAppResumed});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _hasPaused = true;
    } else if (state == AppLifecycleState.resumed && _hasPaused) {
      _hasPaused = false;
      onAppResumed();
    }
  }
}

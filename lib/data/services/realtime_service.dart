import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'api_client.dart';

class RealtimeSyncEvent {
  final String domain;
  final String action;
  final int? entityId;
  final int? workspaceId;
  final int timestamp;

  const RealtimeSyncEvent({
    required this.domain,
    required this.action,
    this.entityId,
    this.workspaceId,
    required this.timestamp,
  });

  factory RealtimeSyncEvent.fromJson(Map<String, dynamic> json) {
    return RealtimeSyncEvent(
      domain: (json['domain'] ?? '').toString().toUpperCase(),
      action: (json['action'] ?? 'UPDATED').toString().toUpperCase(),
      entityId: json['entityId'] is num ? (json['entityId'] as num).toInt() : null,
      workspaceId: json['workspaceId'] is num ? (json['workspaceId'] as num).toInt() : null,
      timestamp: json['timestamp'] is num
          ? (json['timestamp'] as num).toInt()
          : DateTime.now().millisecondsSinceEpoch,
    );
  }
}

/// Event-driven Realtime Sync Client (Server-Sent Events) cho Android.
/// Nhận sự kiện đẩy tức thì từ Backend (`/api/realtime/stream`) qua kết nối HTTP stream,
/// không cần vòng lặp polling thô cứng.
class RealtimeService {
  RealtimeService._internal();
  static final RealtimeService instance = RealtimeService._internal();

  final _controller = StreamController<RealtimeSyncEvent>.broadcast();
  Stream<RealtimeSyncEvent> get events => _controller.stream;

  bool _running = false;
  int _retryDelayMs = 1500;
  CancelToken? _cancelToken;
  Timer? _reconnectTimer;
  StreamSubscription<String>? _baseUrlSub;

  void start() {
    if (_running) return;
    final token = ApiClient.instance.token;
    if (token == null || token.trim().isEmpty) return;
    _running = true;
    _retryDelayMs = 1500;
    _baseUrlSub ??= ApiClient.instance.onBaseUrlChanged.listen((_) {
      if (_running) {
        stop();
        start();
      }
    });
    _connect();
  }

  void stop() {
    _running = false;
    _baseUrlSub?.cancel();
    _baseUrlSub = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (_cancelToken != null && !_cancelToken!.isCancelled) {
      _cancelToken!.cancel('Realtime stopped');
    }
    _cancelToken = null;
  }

  void _scheduleReconnect() {
    if (!_running) return;
    if (_reconnectTimer?.isActive == true) return;
    final delay = Duration(milliseconds: _retryDelayMs);
    _retryDelayMs = (_retryDelayMs * 2).clamp(1500, 15000);
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      if (_running) {
        _connect();
      }
    });
  }

  Future<void> _connect() async {
    if (!_running) return;
    final token = ApiClient.instance.token;
    if (token == null || token.trim().isEmpty) {
      stop();
      return;
    }

    final cancelToken = CancelToken();
    _cancelToken = cancelToken;

    try {
      final response = await ApiClient.instance.dio.get<ResponseBody>(
        '/realtime/stream',
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: Duration.zero,
          headers: {
            'Accept': 'text/event-stream',
            'Cache-Control': 'no-cache',
            'Authorization': 'Bearer $token',
          },
          extra: const {'_retried': true},
        ),
      );

      final body = response.data;
      if (body == null) {
        _scheduleReconnect();
        return;
      }

      // Kết nối thành công -> reset backoff
      _retryDelayMs = 1500;

      String currentEvent = '';
      final dataLines = <String>[];

      void flushFrame() {
        if (dataLines.isEmpty) {
          currentEvent = '';
          return;
        }
        final raw = dataLines.join('\n').trim();
        final eventName = currentEvent.isEmpty ? 'message' : currentEvent;
        currentEvent = '';
        dataLines.clear();

        if (raw.isEmpty || eventName == 'connected') return;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            final evt = RealtimeSyncEvent.fromJson(decoded);
            if (evt.domain.isNotEmpty && !_controller.isClosed) {
              _controller.add(evt);
            }
          }
        } catch (_) {
          // ignore malformed SSE JSON frame
        }
      }

      await for (final line in body.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        if (!_running) break;
        if (line.isEmpty) {
          flushFrame();
        } else if (line.startsWith(':')) {
          // heartbeat ping comment
        } else if (line.startsWith('event:')) {
          currentEvent = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          dataLines.add(line.substring(5).trimLeft());
        }
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e) || !_running) return;
      final status = e.response?.statusCode;
      if (status == 401 || status == 403) {
        stop();
        return;
      }
    } catch (_) {
      if (!_running) return;
    } finally {
      if (_cancelToken == cancelToken) {
        _cancelToken = null;
      }
    }

    if (_running) {
      _scheduleReconnect();
    }
  }
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/services/api_client.dart';

/// Kiểm tra nhanh URL có phải tệp video nền (.mp4, .webm, .mov, .m4v) hay không.
bool isVideoMediaUrl(String? url) {
  if (url == null || url.trim().isEmpty) return false;
  final clean = url.trim().split('?').first.split('#').first.toLowerCase();
  return clean.endsWith('.mp4') ||
      clean.endsWith('.webm') ||
      clean.endsWith('.mov') ||
      clean.endsWith('.m4v');
}

/// Bộ quản lý dùng chung 1 [VideoPlayerController] duy nhất cho mỗi URL video nền đang hiển thị.
/// Nhờ cơ chế chia sẻ GPU Texture của Flutter, cả `MainShell`, các trang con `AppBackground`
/// và ô xem trước trong `AppearancePage` đều hiển thị tức thì (0ms) mà không tạo nhiều bộ giải mã MediaCodec.
class _SharedVideoEntry {
  final String resolvedUrl;
  final ValueNotifier<int> notifier = ValueNotifier<int>(0);

  VideoPlayerController? controller;
  bool initialized = false;
  bool hasError = false;
  bool _initializing = false;
  bool _disposed = false;
  int refCount = 0;
  Timer? _disposeTimer;

  _SharedVideoEntry(this.resolvedUrl);

  void acquire() {
    _disposeTimer?.cancel();
    _disposeTimer = null;
    refCount++;
    if (controller == null && !_initializing && !hasError) {
      _init();
    } else if (initialized &&
        controller != null &&
        !_VideoPoolLifecycle.instance.isPaused &&
        !controller!.value.isPlaying) {
      controller!.play();
    }
  }

  void retry() {
    if (_disposed || _initializing) return;
    hasError = false;
    initialized = false;
    final old = controller;
    controller = null;
    if (old != null) {
      old.dispose();
    }
    notifier.value++;
    _init();
  }

  Future<void> _init() async {
    if (_initializing || _disposed) return;
    final uri = Uri.tryParse(resolvedUrl);
    if (uri == null || (!uri.hasScheme)) {
      hasError = true;
      if (!_disposed) notifier.value++;
      return;
    }

    _initializing = true;
    VideoPlayerController? ctrl;
    try {
      ctrl = VideoPlayerController.networkUrl(
        uri,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        httpHeaders: const <String, String>{
          'Accept': 'video/*,*/*;q=0.8',
        },
      );
      controller = ctrl;
      await ctrl.initialize();
      if (_disposed || !identical(controller, ctrl)) {
        await ctrl.dispose();
        return;
      }
      await ctrl.setVolume(0.0);
      await ctrl.setLooping(true);
      initialized = true;
      hasError = false;
      if (refCount > 0 && !_VideoPoolLifecycle.instance.isPaused) {
        await ctrl.play();
      }
    } catch (_) {
      hasError = true;
      initialized = false;
      if (ctrl != null) {
        try {
          await ctrl.dispose();
        } catch (_) {}
      }
      if (identical(controller, ctrl)) {
        controller = null;
      }
    } finally {
      _initializing = false;
      if (!_disposed) {
        notifier.value++;
      }
    }
  }

  void release(VoidCallback onEvict) {
    refCount = (refCount - 1).clamp(0, 1 << 20);
    if (refCount > 0) return;
    _disposeTimer?.cancel();
    // Giữ ấm 400ms để quá trình chuyển trang (push/pop 340ms) không phải hủy và tạo lại decoder.
    _disposeTimer = Timer(const Duration(milliseconds: 400), () {
      if (refCount <= 0 && !_disposed) {
        onEvict();
        disposeNow();
      }
    });
  }

  void onLifecyclePaused() {
    final ctrl = controller;
    if (initialized && ctrl != null && ctrl.value.isPlaying) {
      ctrl.pause();
    }
  }

  void onLifecycleResumed() {
    final ctrl = controller;
    if (refCount > 0 &&
        initialized &&
        ctrl != null &&
        !ctrl.value.isPlaying) {
      ctrl.play();
    }
  }

  void disposeNow() {
    if (_disposed) return;
    _disposed = true;
    _disposeTimer?.cancel();
    _disposeTimer = null;
    final ctrl = controller;
    controller = null;
    initialized = false;
    notifier.dispose();
    if (ctrl != null) {
      ctrl.dispose();
    }
  }
}

class _VideoPoolLifecycle with WidgetsBindingObserver {
  _VideoPoolLifecycle._();
  static final _VideoPoolLifecycle instance = _VideoPoolLifecycle._();

  final Map<String, _SharedVideoEntry> _entries =
      <String, _SharedVideoEntry>{};
  bool _observing = false;
  bool isPaused = false;

  _SharedVideoEntry acquire(String resolvedUrl) {
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    final entry = _entries.putIfAbsent(
      resolvedUrl,
      () => _SharedVideoEntry(resolvedUrl),
    );
    entry.acquire();
    return entry;
  }

  void release(_SharedVideoEntry entry) {
    entry.release(() {
      if (identical(_entries[entry.resolvedUrl], entry)) {
        _entries.remove(entry.resolvedUrl);
      }
      if (_entries.isEmpty && _observing) {
        WidgetsBinding.instance.removeObserver(this);
        _observing = false;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      isPaused = true;
      for (final e in _entries.values) {
        e.onLifecyclePaused();
      }
    } else if (state == AppLifecycleState.resumed) {
      isPaused = false;
      for (final e in _entries.values) {
        e.onLifecycleResumed();
      }
    }
  }
}

/// Widget phát video nền lặp vô tận, tắt tiếng, không chiếm quyền âm thanh hệ thống
/// và tự động chuẩn hóa URL từ máy chủ Backend (`localhost` -> `10.0.2.2` / IP LAN).
class SmartVideoBackground extends StatefulWidget {
  final String? videoUrl;
  final BoxFit fit;
  final bool showPreviewStatus;

  const SmartVideoBackground({
    super.key,
    required this.videoUrl,
    this.fit = BoxFit.cover,
    this.showPreviewStatus = false,
  });

  @override
  State<SmartVideoBackground> createState() => _SmartVideoBackgroundState();
}

class _SmartVideoBackgroundState extends State<SmartVideoBackground> {
  _SharedVideoEntry? _entry;
  String? _resolvedUrl;

  @override
  void initState() {
    super.initState();
    _bindController();
  }

  @override
  void didUpdateWidget(covariant SmartVideoBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextResolved = ApiClient.instance.resolveMediaUrl(widget.videoUrl);
    if (nextResolved != _resolvedUrl) {
      _unbindController();
      _bindController();
    }
  }

  void _bindController() {
    final resolved = ApiClient.instance.resolveMediaUrl(widget.videoUrl);
    _resolvedUrl = resolved;
    if (resolved != null && resolved.isNotEmpty) {
      _entry = _VideoPoolLifecycle.instance.acquire(resolved);
    }
  }

  void _unbindController() {
    final prev = _entry;
    _entry = null;
    if (prev != null) {
      _VideoPoolLifecycle.instance.release(prev);
    }
  }

  @override
  void dispose() {
    _unbindController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = _entry;
    if (entry == null) {
      return const SizedBox.shrink();
    }

    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: entry.notifier,
        builder: (context, _) {
          final ctrl = entry.controller;
          final ready =
              entry.initialized && ctrl != null && ctrl.value.isInitialized;
          final size = ready ? ctrl.value.size : Size.zero;
          final width = size.width > 0 ? size.width : 16.0;
          final height = size.height > 0 ? size.height : 9.0;

          return Stack(
            fit: StackFit.expand,
            children: [
              AnimatedOpacity(
                opacity: ready ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOut,
                child: ready
                    ? FittedBox(
                        fit: widget.fit,
                        clipBehavior: Clip.hardEdge,
                        child: SizedBox(
                          width: width,
                          height: height,
                          child: VideoPlayer(ctrl),
                        ),
                      )
                    : const SizedBox.expand(),
              ),
              if (widget.showPreviewStatus && !ready)
                Center(
                  child: entry.hasError
                      ? GestureDetector(
                          onTap: entry.retry,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.62),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.refresh_rounded,
                                    size: 16, color: Colors.white),
                                const SizedBox(width: 6),
                                Text(
                                  context.tr(
                                    'Không tải được video • Chạm để thử lại',
                                    'Could not load video • Tap to retry',
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: context.palette.primary,
                          ),
                        ),
                ),
            ],
          );
        },
      ),
    );
  }
}

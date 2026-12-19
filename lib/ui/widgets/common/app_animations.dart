import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';

/// Hàm dựng transition trượt ngang mượt mà (Right-to-Left khi mở, Left-to-Right khi quay lại)
/// kết hợp chiều sâu tinh tế và nền đặc (opaque) cho mọi màn hình con (PageRoute).
Widget buildSmartTaskPageTransition(
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  final enterCurve = CurvedAnimation(
    parent: animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  final exitCurve = CurvedAnimation(
    parent: secondaryAnimation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  return SlideTransition(
    position: Tween<Offset>(
      begin: const Offset(1.0, 0.0),
      end: Offset.zero,
    ).animate(enterCurve),
    child: SlideTransition(
      position: Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(-0.24, 0.0),
      ).animate(exitCurve),
      child: ScaleTransition(
        scale: Tween<double>(begin: 1.0, end: 0.96).animate(exitCurve),
        child: DecoratedBox(
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 24,
                offset: const Offset(-6, 0),
              ),
            ],
          ),
          child: child,
        ),
      ),
    ),
  );
}

/// Transition chuẩn cho mọi màn hình (Activity / PageRoute) trong SmartTask.
class SmartTaskPageTransitionsBuilder extends PageTransitionsBuilder {
  const SmartTaskPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final palette = context.palette;
    return buildSmartTaskPageTransition(
      animation,
      secondaryAnimation,
      DecoratedBox(
        decoration: BoxDecoration(gradient: palette.backgroundGradient),
        child: child,
      ),
    );
  }
}

/// Custom PageRoute luôn đảm bảo lớp nền đặc (opaque) theo đúng theme hiện tại,
/// ngăn chặn triệt để lỗi nền trong suốt khi trượt mở các màn hình con.
class SmartTaskPageRoute<T> extends PageRouteBuilder<T> {
  SmartTaskPageRoute({
    required WidgetBuilder builder,
    super.settings,
  }) : super(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 340),
          reverseTransitionDuration: const Duration(milliseconds: 270),
          pageBuilder: (context, animation, secondaryAnimation) {
            final palette = context.palette;
            return DecoratedBox(
              decoration: BoxDecoration(gradient: palette.backgroundGradient),
              child: builder(context),
            );
          },
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              buildSmartTaskPageTransition(
                  animation, secondaryAnimation, child),
        );
}

/// Điều hướng sang màn hình con với animation trượt ngang mượt mà và nền đặc chuẩn theme.
Future<T?> pushSmoothPage<T>(BuildContext context, Widget page) {
  return Navigator.of(context).push<T>(
    SmartTaskPageRoute<T>(builder: (_) => page),
  );
}

/// Hủy focus hiện tại và ẩn bàn phím mềm Android ngay lập tức
/// (tránh lỗi bàn phím vẫn hiện sau khi đóng modal/card hoặc nhấn nút X).
void dismissKeyboard([BuildContext? context]) {
  FocusManager.instance.primaryFocus?.unfocus();
  if (context != null) {
    FocusScope.of(context).unfocus();
  }
  SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
}

/// Truyền trạng thái bàn phím đang mở xuống các tab bên trong [MainShell]
/// (vì Scaffold cha đã tiêu thụ `viewInsets.bottom` khi resize body).
class KeyboardVisibilityScope extends InheritedWidget {
  final bool isKeyboardOpen;

  const KeyboardVisibilityScope({
    super.key,
    required this.isKeyboardOpen,
    required super.child,
  });

  static bool isOpen(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<KeyboardVisibilityScope>();
    if (scope != null) return scope.isKeyboardOpen;
    return MediaQuery.viewInsetsOf(context).bottom > 0;
  }

  @override
  bool updateShouldNotify(KeyboardVisibilityScope oldWidget) =>
      isKeyboardOpen != oldWidget.isKeyboardOpen;
}

/// Tự động ẩn bàn phím khi đóng hoặc mở bất kỳ route/dialog/bottom sheet nào.
class KeyboardDismissNavigatorObserver extends NavigatorObserver {
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    dismissKeyboard();
    super.didPop(route, previousRoute);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    dismissKeyboard();
    super.didPush(route, previousRoute);
  }
}

/// Hiển thị Dialog với hiệu ứng spring-zoom (0.80 -> 1.0) + trượt nhẹ + mờ vào/ra mượt mà.
Future<T?> showSmoothDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  String? barrierLabel,
}) {
  dismissKeyboard(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel ?? context.tr('Đóng hộp thoại', 'Close dialog'),
    barrierColor: Colors.black.withValues(alpha: 0.52),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (ctx, animation, secondaryAnimation) => builder(ctx),
    transitionBuilder: (ctx, animation, secondaryAnimation, child) {
      final scaleCurve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      );
      final fadeCurve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: fadeCurve,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.0, 0.05),
            end: Offset.zero,
          ).animate(fadeCurve),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.80, end: 1.0).animate(scaleCurve),
            child: child,
          ),
        ),
      );
    },
  ).whenComplete(() => dismissKeyboard());
}

/// Hiển thị BottomSheet với hiệu ứng trượt mượt mà một lần duy nhất
/// và tự động tránh thanh trạng thái + thanh điều hướng Android (`useSafeArea: true`).
Future<T?> showSmoothBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool isDismissible = true,
  bool enableDrag = true,
  Color backgroundColor = Colors.transparent,
}) {
  dismissKeyboard(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useSafeArea: true,
    backgroundColor: backgroundColor,
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 320),
      reverseDuration: Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ),
    builder: builder,
  ).whenComplete(() => dismissKeyboard());
}

/// Thay thế [IndexedStack] truyền thống: giữ nguyên state/scroll của từng tab,
/// đồng thời tạo hiệu ứng **trượt ngang trái/phải thực sự** theo đúng hướng chuyển tab:
/// - Chuyển sang tab bên phải (`newIndex > oldIndex`): tab mới trượt từ phải sang, tab cũ trượt sang trái.
/// - Chuyển sang tab bên trái (`newIndex < oldIndex`): tab mới trượt từ trái sang, tab cũ trượt sang phải.
/// - Giữ cấu trúc cây widget cố định (`FractionalTranslation -> Opacity`) trong suốt vòng đời
///   nên tab con **không bao giờ bị unmount/remount hay load UI 2 lần**.
class AnimatedIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  final Duration duration;

  const AnimatedIndexedStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = const Duration(milliseconds: 290),
  });

  @override
  State<AnimatedIndexedStack> createState() => _AnimatedIndexedStackState();
}

class _AnimatedIndexedStackState extends State<AnimatedIndexedStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;
  int? _previousIndex;
  bool _isForward = true;
  double _startProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutQuart,
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed &&
          _previousIndex != null &&
          mounted) {
        setState(() {
          _previousIndex = null;
          _startProgress = 0.0;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant AnimatedIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (oldWidget.index != widget.index) {
      if (_controller.isAnimating && widget.index == _previousIndex) {
        final currentVisual =
            _startProgress + (1.0 - _startProgress) * _curved.value;
        _startProgress = (1.0 - currentVisual).clamp(0.0, 0.98);
      } else {
        _startProgress = 0.0;
      }
      _previousIndex = oldWidget.index;
      _isForward = widget.index > oldWidget.index;
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedBuilder(
        animation: _curved,
        builder: (context, _) {
          final t = _startProgress + (1.0 - _startProgress) * _curved.value;
          final animating = _previousIndex != null && _controller.isAnimating;

          return Stack(
            fit: StackFit.expand,
            children: List.generate(widget.children.length, (i) {
              final isCurrent = i == widget.index;
              final isPrevious = animating && i == _previousIndex;
              final isVisible = isCurrent || isPrevious;

              Offset offset = Offset.zero;

              if (animating) {
                if (isCurrent) {
                  final startDx = _isForward ? 1.0 : -1.0;
                  offset = Offset(startDx * (1.0 - t), 0.0);
                } else if (isPrevious) {
                  final endDx = _isForward ? -1.0 : 1.0;
                  offset = Offset(endDx * t, 0.0);
                }
              }

              return Offstage(
                offstage: !isVisible,
                child: IgnorePointer(
                  ignoring: !isCurrent,
                  child: ExcludeSemantics(
                    excluding: !isCurrent,
                    child: TickerMode(
                      enabled: isVisible,
                      child: FractionalTranslation(
                        translation: offset,
                        transformHitTests: false,
                        child: ClipRect(
                          child: RepaintBoundary(
                            child: widget.children[i],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

/// AnimatedSwitcher trượt ngang trái/phải theo hướng [isForward]
/// giữ nguyên độ đục 100% và đồng bộ vận tốc vào/ra để hai màn hình trượt sát cạnh nhau.
class SmoothHorizontalSwitcher extends StatelessWidget {
  final Widget child;
  final bool isForward;
  final Duration duration;

  const SmoothHorizontalSwitcher({
    super.key,
    required this.child,
    required this.isForward,
    this.duration = const Duration(milliseconds: 290),
  });

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedSwitcher(
        duration: duration,
        reverseDuration: duration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (widget, animation) {
          final isIncoming = widget.key == child.key;
          final beginOffset = isIncoming
              ? Offset(isForward ? 1.0 : -1.0, 0.0)
              : Offset(isForward ? -1.0 : 1.0, 0.0);
          return SlideTransition(
            position: Tween<Offset>(
              begin: beginOffset,
              end: Offset.zero,
            ).animate(animation),
            child: ClipRect(child: widget),
          );
        },
        child: child,
      ),
    );
  }
}

/// AnimatedSwitcher với hiệu ứng Fade + Zoom + Slide mượt mà thống nhất toàn app (cả In và Out).
class SmoothAnimatedSwitcher extends StatelessWidget {
  final Widget child;
  final Duration duration;
  final Offset slideBegin;
  final AlignmentGeometry alignment;

  const SmoothAnimatedSwitcher({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 260),
    this.slideBegin = const Offset(0.0, 0.03),
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: duration,
      reverseDuration: duration,
      switchInCurve: Curves.easeOutQuart,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) {
        return Stack(
          alignment: alignment,
          children: <Widget>[
            ...previousChildren,
            ?currentChild,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: slideBegin,
              end: Offset.zero,
            ).animate(animation),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.94, end: 1.0).animate(animation),
              alignment: alignment as Alignment,
              child: child,
            ),
          ),
        );
      },
      child: child,
    );
  }
}

/// Hiệu ứng chuyển đổi danh sách khi lọc (In / Out) mượt mà chuẩn Material 3:
/// - Neo cố định ở đỉnh (`Alignment.topCenter`) để không bao giờ bị giật/nhảy vào giữa màn hình.
/// - Nội dung cũ mờ dần nhanh + dịch nhẹ lên (`-8px`) và không chặn chạm (`IgnorePointer`).
/// - Nội dung mới mờ dần vào + trượt mượt lên (`+12px -> 0px`) theo khoảng pixel cố định.
/// - Kết hợp [AnimatedSize] giúp vùng danh sách co giãn chiều cao mượt khi số lượng thẻ thay đổi.
class SmoothFilterListTransition extends StatelessWidget {
  final Widget child;
  final Duration duration;
  final Duration reverseDuration;

  const SmoothFilterListTransition({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 280),
    this.reverseDuration = const Duration(milliseconds: 190),
  });

  static const Curve _inFadeCurve =
      Interval(0.16, 1.0, curve: Curves.easeOutCubic);
  static const Curve _inMoveCurve =
      Interval(0.08, 1.0, curve: Curves.easeOutQuart);
  static const Curve _outFadeCurve =
      Interval(0.45, 1.0, curve: Curves.easeInCubic);
  static const Curve _outMoveCurve =
      Interval(0.35, 1.0, curve: Curves.easeInCubic);

  @override
  Widget build(BuildContext context) {
    final targetKey = child.key;
    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: duration,
        reverseDuration: reverseDuration,
        layoutBuilder: (currentChild, previousChildren) {
          return Stack(
            alignment: Alignment.topCenter,
            children: <Widget>[
              for (final prev in previousChildren)
                if (currentChild != null)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(child: prev),
                  )
                else
                  IgnorePointer(child: prev),
              ?currentChild,
            ],
          );
        },
        transitionBuilder: (widget, animation) {
          final isIncoming = widget.key == targetKey;
          return AnimatedBuilder(
            animation: animation,
            builder: (context, child) {
              final t = animation.value.clamp(0.0, 1.0);
              if (isIncoming) {
                final opacity = _inFadeCurve.transform(t);
                final dy = (1.0 - _inMoveCurve.transform(t)) * 12.0;
                return Opacity(
                  opacity: opacity,
                  child: Transform.translate(
                    offset: Offset(0, dy),
                    child: child,
                  ),
                );
              } else {
                final opacity = _outFadeCurve.transform(t);
                final dy = -(1.0 - _outMoveCurve.transform(t)) * 8.0;
                return Opacity(
                  opacity: opacity,
                  child: Transform.translate(
                    offset: Offset(0, dy),
                    child: child,
                  ),
                );
              }
            },
            child: widget,
          );
        },
        child: child,
      ),
    );
  }
}

/// Bọc mọi danh sách / thanh cuộn ngang (`SingleChildScrollView`, `ListView`, ...)
/// để tự động tạo hiệu ứng fade mờ mềm mại ở mép trái/phải khi còn nội dung có thể kéo ngang.
class HorizontalFadeEdge extends StatefulWidget {
  final Widget child;
  final double fadeWidth;

  const HorizontalFadeEdge({
    super.key,
    required this.child,
    this.fadeWidth = 28.0,
  });

  @override
  State<HorizontalFadeEdge> createState() => _HorizontalFadeEdgeState();
}

class _HorizontalFadeEdgeState extends State<HorizontalFadeEdge> {
  double _leftFade = 0.0;
  double _rightFade = 0.0;
  double _pendingLeftFade = 0.0;
  double _pendingRightFade = 0.0;
  bool _postFrameScheduled = false;

  void _syncFromMetrics(ScrollMetrics metrics) {
    if (metrics.axis != Axis.horizontal) return;
    if (!metrics.maxScrollExtent.isFinite || !metrics.pixels.isFinite) return;

    final fadeSpan = widget.fadeWidth > 0 ? widget.fadeWidth : 28.0;
    final maxExtent = metrics.maxScrollExtent;
    final pixels = metrics.pixels;

    final nextLeft =
        maxExtent <= 1.0 ? 0.0 : (pixels / fadeSpan).clamp(0.0, 1.0);
    final nextRight = maxExtent <= 1.0
        ? 0.0
        : ((maxExtent - pixels) / fadeSpan).clamp(0.0, 1.0);

    final leftChanged = (nextLeft - _leftFade).abs() > 0.04 ||
        (nextLeft == 0.0 && _leftFade != 0.0) ||
        (nextLeft == 1.0 && _leftFade != 1.0);
    final rightChanged = (nextRight - _rightFade).abs() > 0.04 ||
        (nextRight == 0.0 && _rightFade != 0.0) ||
        (nextRight == 1.0 && _rightFade != 1.0);

    if (!leftChanged && !rightChanged) return;

    _pendingLeftFade = nextLeft;
    _pendingRightFade = nextRight;

    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      if (mounted) {
        setState(() {
          _leftFade = _pendingLeftFade;
          _rightFade = _pendingRightFade;
        });
      }
    } else if (!_postFrameScheduled) {
      _postFrameScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _postFrameScheduled = false;
        if (!mounted) return;
        if (_leftFade != _pendingLeftFade || _rightFade != _pendingRightFade) {
          setState(() {
            _leftFade = _pendingLeftFade;
            _rightFade = _pendingRightFade;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        _syncFromMetrics(notification.metrics);
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0) {
            _syncFromMetrics(notification.metrics);
          }
          return false;
        },
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (Rect rect) {
            final w = rect.width;
            final stop =
                w > 0 ? (widget.fadeWidth / w).clamp(0.02, 0.24) : 0.08;
            final leftColor = Colors.black.withValues(alpha: 1.0 - _leftFade);
            final rightColor =
                Colors.black.withValues(alpha: 1.0 - _rightFade);
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                leftColor,
                Colors.black,
                Colors.black,
                rightColor,
              ],
              stops: [0.0, stop, 1.0 - stop, 1.0],
            ).createShader(rect);
          },
          child: widget.child,
        ),
      ),
    );
  }
}

/// Hiệu ứng chuyển cụm nút hành động trên thanh Header (neo sát cạnh phải, co giãn kích thước mượt,
/// triệt tiêu hoàn toàn hiện tượng nhảy/giật ngang khi số lượng nút thay đổi).
class SmoothHeaderActionsSwitcher extends StatelessWidget {
  final Widget child;
  final Duration duration;

  const SmoothHeaderActionsSwitcher({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 220),
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedSize(
        duration: duration,
        curve: Curves.easeOutCubic,
        alignment: Alignment.centerRight,
        child: AnimatedSwitcher(
          duration: duration,
          reverseDuration: const Duration(milliseconds: 170),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          layoutBuilder: (currentChild, previousChildren) {
            return Stack(
              alignment: Alignment.centerRight,
              children: <Widget>[
                ...previousChildren,
                ?currentChild,
              ],
            );
          },
          transitionBuilder: (widget, animation) {
            return FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.86, end: 1.0).animate(animation),
                alignment: Alignment.centerRight,
                child: widget,
              ),
            );
          },
          child: child,
        ),
      ),
    );
  }
}

/// Hiệu ứng đóng/mở (Expand / Collapse) mượt mà cho cả chiều hiện vào (IN) và ẩn đi (OUT):
/// giữ nguyên nội dung trong suốt quá trình thu gọn + mờ dần thay vì biến mất đột ngột.
class SmoothExpandable extends StatefulWidget {
  final bool expanded;
  final Widget child;
  final Duration duration;
  final Axis axis;

  const SmoothExpandable({
    super.key,
    required this.expanded,
    required this.child,
    this.duration = const Duration(milliseconds: 250),
    this.axis = Axis.vertical,
  });

  @override
  State<SmoothExpandable> createState() => _SmoothExpandableState();
}

class _SmoothExpandableState extends State<SmoothExpandable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _sizeFactor;
  late final Animation<double> _opacity;
  Widget? _cachedChild;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: widget.expanded ? 1.0 : 0.0,
    );
    _sizeFactor = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.15, 1.0, curve: Curves.easeOut),
      reverseCurve: const Interval(0.0, 0.85, curve: Curves.easeIn),
    );
    if (widget.expanded) {
      _cachedChild = widget.child;
    }
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted) {
        setState(() => _cachedChild = null);
      }
    });
  }

  @override
  void didUpdateWidget(covariant SmoothExpandable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (widget.expanded) {
      _cachedChild = widget.child;
      _controller.forward();
    } else if (oldWidget.expanded && !widget.expanded) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeChild = widget.expanded ? widget.child : _cachedChild;
    if (activeChild == null && _controller.isDismissed) {
      return const SizedBox.shrink();
    }
    return ClipRect(
      child: SizeTransition(
        axis: widget.axis,
        sizeFactor: _sizeFactor,
        alignment: widget.axis == Axis.vertical
            ? Alignment.topCenter
            : Alignment.centerLeft,
        child: FadeTransition(
          opacity: _opacity,
          child: activeChild,
        ),
      ),
    );
  }
}

/// Hiệu ứng hoán đổi Icon mượt mà (Scale + Fade In/Out) khi trạng thái nút thay đổi.
class SmoothIconSwap extends StatelessWidget {
  final Widget child;
  final Duration duration;

  const SmoothIconSwap({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 200),
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: duration,
      reverseDuration: duration,
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.72, end: 1.0).animate(anim),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Hiệu ứng xuất hiện lần lượt (Staggered Fade + Slide-up + Zoom) cho từng khối UI/thẻ.
class StaggeredEntrance extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration delayStep;
  final Duration duration;
  final double offsetY;

  const StaggeredEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.delayStep = const Duration(milliseconds: 45),
    this.duration = const Duration(milliseconds: 380),
    this.offsetY = 18.0,
  });

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  late final Animation<double> _translateY;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
    final curved = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutQuart);
    _fade = Tween<double>(begin: 0.0, end: 1.0).animate(curved);
    _scale = Tween<double>(begin: 0.92, end: 1.0).animate(curved);
    _translateY = Tween<double>(begin: widget.offsetY, end: 0.0).animate(curved);

    final delayMs = (widget.index.clamp(0, 10)) * widget.delayStep.inMilliseconds;
    if (delayMs == 0) {
      _ctrl.forward();
    } else {
      _delayTimer = Timer(Duration(milliseconds: delayMs), () {
        if (mounted) _ctrl.forward();
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        return Opacity(
          opacity: _fade.value,
          child: Transform.translate(
            offset: Offset(0, _translateY.value),
            child: Transform.scale(
              scale: _scale.value,
              child: child,
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Hiệu ứng thu phóng nhẹ khi nhấn/thả (Tactile Press Scale) cho nút bấm, thẻ & tab.
/// Dùng [Listener] nên hoạt động mượt mà ngay cả khi bọc bên ngoài [FilledButton],
/// [OutlinedButton], [ActionChip] hoặc [ListTile] mà không gây xung đột gesture.
class TapScaleEffect extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool enabled;
  final double pressedScale;
  final HitTestBehavior behavior;

  const TapScaleEffect({
    super.key,
    required this.child,
    this.onTap,
    this.enabled = true,
    this.pressedScale = 0.95,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<TapScaleEffect> createState() => _TapScaleEffectState();
}

class _TapScaleEffectState extends State<TapScaleEffect> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled;
    Widget content = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: active ? (_) => _setPressed(true) : null,
      onPointerUp: active ? (_) => _setPressed(false) : null,
      onPointerCancel: active ? (_) => _setPressed(false) : null,
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: Duration(milliseconds: _pressed ? 95 : 190),
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );

    if (widget.onTap != null) {
      content = GestureDetector(
        behavior: widget.behavior,
        onTap: active ? widget.onTap : null,
        child: content,
      );
    }
    return content;
  }
}

/// Kiểm tra định dạng email cơ bản.
bool isValidEmailFormat(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return false;
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed);
}

/// Công tắc Gạt On/Off mượt mà 60/120fps với lớp vẽ độc lập (RepaintBoundary),
/// hỗ trợ cả chạm và vuốt ngang, giãn nhẹ đầu nút khi nhấn giữ và không bao giờ bị khựng frame.
class SmoothSwitch extends StatefulWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeColor;
  final String? semanticLabel;

  const SmoothSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor,
    this.semanticLabel,
  });

  @override
  State<SmoothSwitch> createState() => _SmoothSwitchState();
}

class _SmoothSwitchState extends State<SmoothSwitch> {
  bool _pressed = false;
  double _dragDx = 0.0;

  void _handleTap() {
    final cb = widget.onChanged;
    if (cb == null) return;
    HapticFeedback.lightImpact();
    cb(!widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = widget.onChanged != null;
    final activeTrack = widget.activeColor ?? palette.primary;
    final inactiveTrack = palette.isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.12);

    final trackColor = widget.value
        ? (enabled ? activeTrack : activeTrack.withValues(alpha: 0.42))
        : (enabled ? inactiveTrack : inactiveTrack.withValues(alpha: 0.07));

    final thumbColor = widget.value
        ? (activeTrack.computeLuminance() > 0.52
            ? const Color(0xFF17252A)
            : Colors.white)
        : (palette.isDark ? const Color(0xFFE2E8F0) : Colors.white);

    return RepaintBoundary(
      child: Semantics(
        label: widget.semanticLabel,
        button: true,
        toggled: widget.value,
        enabled: enabled,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled
              ? (_) {
                  setState(() => _pressed = false);
                  _handleTap();
                }
              : null,
          onTapCancel:
              enabled ? () => setState(() => _pressed = false) : null,
          onHorizontalDragStart: enabled
              ? (_) => setState(() {
                    _pressed = true;
                    _dragDx = 0.0;
                  })
              : null,
          onHorizontalDragUpdate: enabled
              ? (details) => _dragDx += details.primaryDelta ?? 0.0
              : null,
          onHorizontalDragEnd: enabled
              ? (_) {
                  setState(() => _pressed = false);
                  if (_dragDx > 6 && !widget.value) {
                    HapticFeedback.lightImpact();
                    widget.onChanged?.call(true);
                  } else if (_dragDx < -6 && widget.value) {
                    HapticFeedback.lightImpact();
                    widget.onChanged?.call(false);
                  }
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: AnimatedOpacity(
              opacity: enabled ? 1.0 : 0.55,
              duration: const Duration(milliseconds: 160),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 210),
                curve: Curves.easeOutCubic,
                width: 48,
                height: 28,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: trackColor,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: widget.value
                        ? Colors.transparent
                        : palette.glassBorder.withValues(alpha: 0.9),
                    width: 1,
                  ),
                ),
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 210),
                  curve: Curves.easeOutCubic,
                  alignment: widget.value
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    curve: Curves.easeOutCubic,
                    width: _pressed ? 25.5 : 22.0,
                    height: 22.0,
                    decoration: BoxDecoration(
                      color: thumbColor,
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 4,
                          offset: const Offset(0, 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dòng cài đặt kèm công tắc [SmoothSwitch] mượt mà (thay thế `SwitchListTile.adaptive`).
class SmoothSwitchTile extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final Widget? secondary;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeColor;
  final EdgeInsetsGeometry contentPadding;
  final bool dense;
  final BorderRadius borderRadius;

  const SmoothSwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    this.secondary,
    required this.value,
    required this.onChanged,
    this.activeColor,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.dense = false,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onChanged != null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: borderRadius,
        onTap: enabled
            ? () {
                HapticFeedback.lightImpact();
                onChanged?.call(!value);
              }
            : null,
        child: Padding(
          padding: contentPadding,
          child: Row(
            children: [
              if (secondary != null) ...[
                secondary!,
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DefaultTextStyle.merge(
                      style: TextStyle(
                        color: enabled
                            ? palette.textPrimary
                            : palette.textSecondary,
                        fontSize: dense ? 12.8 : 14.2,
                        fontWeight: FontWeight.w600,
                      ),
                      child: title,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      DefaultTextStyle.merge(
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: dense ? 11.2 : 12.0,
                        ),
                        child: subtitle!,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SmoothSwitch(
                value: value,
                activeColor: activeColor,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Scope cung cấp chiều cao thanh điều hướng đáy hiện đang hiển thị (0 khi ẩn
/// bàn phím hoặc ở màn hình con không có bottom nav), giúp SnackBar luôn nổi
/// phía trên thanh điều hướng thay vì bị che khuất phía dưới.
class BottomNavInsetScope extends InheritedWidget {
  final double bottomNavClearance;

  const BottomNavInsetScope({
    super.key,
    required this.bottomNavClearance,
    required super.child,
  });

  static double clearanceOf(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<BottomNavInsetScope>();
    return scope?.bottomNavClearance ?? 0.0;
  }

  @override
  bool updateShouldNotify(BottomNavInsetScope oldWidget) =>
      bottomNavClearance != oldWidget.bottomNavClearance;
}

/// Thời lượng mặc định cho mọi thông báo SnackBar/Toast trong ứng dụng (5 giây).
const Duration kAppNotificationDuration = Duration(seconds: 5);

/// Bộ điều phối `ScaffoldMessenger` dùng chung ở cấp ứng dụng nhằm đảm bảo
/// tất cả thông báo (kể cả thông báo có nút `SnackBarAction` như Hoàn tác)
/// luôn tự động ẩn sau đúng [autoDismissDuration] (mặc định 5 giây).
class AutoDismissScaffoldMessenger extends ScaffoldMessenger {
  const AutoDismissScaffoldMessenger({
    super.key,
    required super.child,
    this.autoDismissDuration = kAppNotificationDuration,
  });

  final Duration autoDismissDuration;

  @override
  ScaffoldMessengerState createState() => _AutoDismissScaffoldMessengerState();
}

class _AutoDismissScaffoldMessengerState extends ScaffoldMessengerState {
  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) {
    final autoDuration =
        (widget as AutoDismissScaffoldMessenger).autoDismissDuration;
    final normalized = SnackBar(
      key: snackBar.key,
      content: snackBar.content,
      backgroundColor: snackBar.backgroundColor,
      elevation: snackBar.elevation,
      margin: snackBar.margin,
      padding: snackBar.padding,
      width: snackBar.width,
      shape: snackBar.shape,
      hitTestBehavior: snackBar.hitTestBehavior,
      behavior: snackBar.behavior,
      action: snackBar.action,
      actionOverflowThreshold: snackBar.actionOverflowThreshold,
      showCloseIcon: snackBar.showCloseIcon,
      closeIconColor: snackBar.closeIconColor,
      duration: autoDuration,
      persist: false,
      animation: snackBar.animation,
      onVisible: snackBar.onVisible,
      dismissDirection: snackBar.dismissDirection,
      clipBehavior: snackBar.clipBehavior,
    );
    return super.showSnackBar(
      normalized,
      snackBarAnimationStyle: snackBarAnimationStyle,
    );
  }
}

/// Hiển thị thông báo cảnh báo thiếu/sai dữ liệu rõ ràng ngay lập tức.
void showValidationSnackBar(
  BuildContext context,
  String message, {
  bool isError = true,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final navClearance = BottomNavInsetScope.clearanceOf(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: EdgeInsets.fromLTRB(16, 0, 16, 16 + navClearance),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor:
          isError ? const Color(0xFFBE123C) : AppColors.emeraldDark,
      duration: kAppNotificationDuration,
      persist: false,
      content: Row(
        children: [
          Icon(
            isError
                ? Icons.warning_amber_rounded
                : Icons.check_circle_outline_rounded,
            color: Colors.white,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Giải phóng an toàn các `TextEditingController` / `ScrollController` cục bộ
/// được tạo trong hộp thoại (`showSmoothDialog` / `showSmoothBottomSheet`) sau khi
/// hiệu ứng đóng (exit animation) kết thúc hoàn toàn, tránh cả rò rỉ bộ nhớ lẫn lỗi
/// `"used after being disposed"`.
void disposeAfterDialogTransition(Iterable<ChangeNotifier> controllers) {
  final snapshot = controllers.toList(growable: false);
  if (snapshot.isEmpty) return;
  Timer(const Duration(milliseconds: 350), () {
    for (final ctrl in snapshot) {
      try {
        ctrl.dispose();
      } catch (_) {}
    }
  });
}

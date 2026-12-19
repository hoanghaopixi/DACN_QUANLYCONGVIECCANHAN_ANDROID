import 'dart:math' as math;
import 'dart:ui' show lerpDouble;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import 'app_animations.dart';

class GlassNavTab {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final int badgeCount;
  final bool isAiCenter;

  const GlassNavTab({
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.badgeCount = 0,
    this.isAiCenter = false,
  });
}

class GlassmorphicBottomBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final ValueListenable<double>? pagePosition;
  final int unreadNotifications;
  final bool isEnglish;

  const GlassmorphicBottomBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.pagePosition,
    this.unreadNotifications = 0,
    this.isEnglish = false,
  });

  @override
  State<GlassmorphicBottomBar> createState() => _GlassmorphicBottomBarState();
}

class _GlassmorphicBottomBarState extends State<GlassmorphicBottomBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fallbackCtrl;
  Animation<double>? _fallbackAnim;
  late double _fallbackPos;

  @override
  void initState() {
    super.initState();
    _fallbackPos = widget.currentIndex.toDouble();
    _fallbackCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..addListener(() {
        if (_fallbackAnim != null) {
          setState(() => _fallbackPos = _fallbackAnim!.value);
        }
      });
  }

  @override
  void didUpdateWidget(covariant GlassmorphicBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pagePosition == null &&
        oldWidget.currentIndex != widget.currentIndex) {
      _fallbackAnim = Tween<double>(
        begin: _fallbackPos,
        end: widget.currentIndex.toDouble(),
      ).animate(
        CurvedAnimation(parent: _fallbackCtrl, curve: Curves.easeOutCubic),
      );
      _fallbackCtrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _fallbackCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tabs = [
      GlassNavTab(
        label: widget.isEnglish ? 'Calendar' : 'Lịch',
        icon: Icons.calendar_month_outlined,
        activeIcon: Icons.calendar_month_rounded,
      ),
      GlassNavTab(
        label: widget.isEnglish ? 'Tasks' : 'Công việc',
        icon: Icons.check_box_outlined,
        activeIcon: Icons.check_box_rounded,
      ),
      GlassNavTab(
        label: widget.isEnglish ? 'AI Assistant' : 'Trợ lý AI',
        icon: Icons.auto_awesome_outlined,
        activeIcon: Icons.auto_awesome_rounded,
        isAiCenter: true,
      ),
      GlassNavTab(
        label: widget.isEnglish ? 'Notes' : 'Ghi chú',
        icon: Icons.sticky_note_2_outlined,
        activeIcon: Icons.sticky_note_2_rounded,
      ),
      GlassNavTab(
        label: widget.isEnglish ? 'Settings' : 'Cài đặt',
        icon: Icons.settings_outlined,
        activeIcon: Icons.settings_rounded,
      ),
    ];

    Widget buildBarContent(double rawPos) {
      final pos = rawPos.clamp(0.0, (tabs.length - 1).toDouble());
      final aiIndex = tabs.indexWhere((t) => t.isAiCenter);
      final aiProximity =
          aiIndex >= 0 ? (1.0 - (pos - aiIndex).abs()).clamp(0.0, 1.0) : 0.0;

      return LayoutBuilder(
        builder: (context, constraints) {
          final maxW =
              constraints.maxWidth.isFinite && constraints.maxWidth > 0
                  ? constraints.maxWidth
                  : 0.0;
          final maxH =
              constraints.maxHeight.isFinite && constraints.maxHeight > 0
                  ? constraints.maxHeight
                  : 0.0;
          final slotWidth = maxW > 0 ? maxW / tabs.length : 0.0;
          final regularWidth = slotWidth <= 0
              ? 0.0
              : (slotWidth - 4).clamp(0.0, slotWidth);
          final orbDiameter = math.min(46.0, math.min(maxW, maxH));
          final indicatorWidth =
              lerpDouble(regularWidth, orbDiameter, aiProximity)!
                  .clamp(0.0, maxW);
          final indicatorHeight =
              lerpDouble(maxH, math.min(46.0, maxH), aiProximity)!
                  .clamp(0.0, maxH);
          final indicatorRadius =
              lerpDouble(20.0, orbDiameter / 2, aiProximity)!;
          final centerX = (pos + 0.5) * slotWidth;
          final maxLeft = math.max(0.0, maxW - indicatorWidth);
          final left = (centerX - indicatorWidth / 2).clamp(0.0, maxLeft);
          final top = (maxH - indicatorHeight) / 2;
          final maxRestingLeft = math.max(0.0, maxW - orbDiameter);
          final restingLeft = ((aiIndex + 0.5) * slotWidth - orbDiameter / 2)
              .clamp(0.0, maxRestingLeft)
              .toDouble();

          final indicatorBg = Color.lerp(
            palette.primary.withValues(alpha: 0.16),
            palette.primary,
            aiProximity,
          )!;

          return Stack(
            clipBehavior: Clip.none,
            children: [
              // Subtle resting ring behind AI center icon when another tab is active
              if (aiIndex >= 0 && aiProximity < 0.99)
                Positioned(
                  left: restingLeft,
                  top: (maxH - orbDiameter) / 2,
                  width: orbDiameter,
                  height: orbDiameter,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: (1.0 - aiProximity).clamp(0.0, 1.0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: palette.primary.withValues(alpha: 0.14),
                        ),
                      ),
                    ),
                  ),
                ),

              // Smooth sliding selection pill / morphing AI orb
              Positioned(
                key: const Key('bottom_nav_sliding_indicator'),
                left: left,
                top: top,
                width: indicatorWidth,
                height: indicatorHeight,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: indicatorBg,
                      borderRadius: BorderRadius.circular(indicatorRadius),
                      boxShadow: aiProximity > 0.15
                          ? [
                              BoxShadow(
                                color: palette.primary
                                    .withValues(alpha: 0.38 * aiProximity),
                                blurRadius: 14 * aiProximity,
                                offset: Offset(0, 3 * aiProximity),
                              ),
                            ]
                          : null,
                    ),
                  ),
                ),
              ),

              // Interactive tab buttons laid directly over the sliding pill
              Row(
                children: List.generate(tabs.length, (i) {
                  final tab = tabs[i];
                  final t = (1.0 - (pos - i).abs()).clamp(0.0, 1.0);
                  final isSelected = t > 0.5;

                  if (tab.isAiCenter) {
                    final iconColor = Color.lerp(
                      palette.primary,
                      palette.onPrimary,
                      t,
                    )!;
                    return Expanded(
                      child: TapScaleEffect(
                        pressedScale: 0.88,
                        onTap: () => widget.onTap(i),
                        child: SizedBox.expand(
                          child: Center(
                            child: Transform.scale(
                              scale: lerpDouble(1.0, 1.08, t)!,
                              child: Icon(
                                isSelected ? tab.activeIcon : tab.icon,
                                size: 22,
                                color: iconColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  final itemColor = Color.lerp(
                    palette.textSecondary,
                    palette.primary,
                    t,
                  )!;

                  return Expanded(
                    child: TapScaleEffect(
                      pressedScale: 0.90,
                      onTap: () => widget.onTap(i),
                      child: SizedBox.expand(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Transform.scale(
                              scale: lerpDouble(1.0, 1.10, t)!,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Icon(
                                    isSelected ? tab.activeIcon : tab.icon,
                                    size: 21,
                                    color: itemColor,
                                  ),
                                  if (tab.badgeCount > 0)
                                    Positioned(
                                      right: -8,
                                      top: -5,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 5, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: AppColors.dangerFill,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          tab.badgeCount > 99
                                              ? '99+'
                                              : '${tab.badgeCount}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tab.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: itemColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        top: false,
        child: RepaintBoundary(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Container(
              height: 68,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              decoration: BoxDecoration(
                color: palette.glassSurface
                    .withValues(alpha: palette.isDark ? 0.94 : 0.96),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: palette.glassBorder.withValues(alpha: 0.78),
                  width: 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black
                        .withValues(alpha: palette.isDark ? 0.36 : 0.10),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: widget.pagePosition != null
                  ? ValueListenableBuilder<double>(
                      valueListenable: widget.pagePosition!,
                      builder: (_, pos, _) => buildBarContent(pos),
                    )
                  : buildBarContent(_fallbackPos),
            ),
          ),
        ),
      ),
    );
  }
}

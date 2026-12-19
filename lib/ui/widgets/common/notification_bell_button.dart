import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/notification_provider.dart';
import '../../../ui/screens/notifications/notifications_screen.dart';
import 'app_animations.dart';

class NotificationBellButton extends StatelessWidget {
  final Color? iconColor;
  final bool boxed;
  final double size;

  const NotificationBellButton({
    super.key,
    this.iconColor,
    this.boxed = false,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final unread =
        context.select<NotificationProvider, int>((np) => np.unreadCount);

    final Widget button = boxed
        ? TapScaleEffect(
            pressedScale: 0.92,
            child: Tooltip(
              message: context.tr('Thông báo', 'Notifications'),
              child: Material(
                color: palette.glassSurface.withValues(alpha: 0.94),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: palette.glassBorder),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () =>
                      pushSmoothPage(context, const NotificationsScreen()),
                  child: SizedBox(
                    width: size,
                    height: size,
                    child: Center(
                      child: SmoothIconSwap(
                        child: Icon(
                          unread > 0
                              ? Icons.notifications_active_outlined
                              : Icons.notifications_outlined,
                          key: ValueKey<bool>(unread > 0),
                          color: iconColor ??
                              (unread > 0
                                  ? palette.primary
                                  : palette.textPrimary),
                          size: 19,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )
        : IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: context.tr('Thông báo', 'Notifications'),
            onPressed: () {
              pushSmoothPage(context, const NotificationsScreen());
            },
            icon: SmoothIconSwap(
              child: Icon(
                unread > 0
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_outlined,
                key: ValueKey<bool>(unread > 0),
                color: iconColor ?? palette.textPrimary,
                size: 21,
              ),
            ),
          );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        Positioned(
          right: boxed ? -3 : 4,
          top: boxed ? -3 : 4,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: anim,
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: unread <= 0
                  ? const SizedBox.shrink(key: ValueKey('no_unread'))
                  : Container(
                      key: ValueKey<int>(unread),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4.5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: AppColors.dangerFill,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: palette.glassSurface,
                          width: 1.2,
                        ),
                      ),
                      constraints:
                          const BoxConstraints(minWidth: 17, minHeight: 17),
                      child: Text(
                        unread > 99 ? '99+' : '$unread',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

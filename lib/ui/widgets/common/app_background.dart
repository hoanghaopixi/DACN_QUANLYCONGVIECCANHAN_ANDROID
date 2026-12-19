import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/task_provider.dart';
import 'smart_network_image.dart';
import 'smart_video_background.dart';

class AppBackground extends StatelessWidget {
  final Widget child;
  const AppBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final pref = context.select<TaskProvider,
        ({String backgroundType, String? backgroundUrl, int overlayDarkness})>(
      (tp) => (
        backgroundType: tp.preferences.backgroundType,
        backgroundUrl: tp.preferences.backgroundUrl,
        overlayDarkness: tp.preferences.overlayDarkness,
      ),
    );
    final bgUrl = pref.backgroundUrl;
    final hasBg = pref.backgroundType.toUpperCase() != 'NONE' &&
        bgUrl != null &&
        bgUrl.trim().isNotEmpty;
    final isVideoBg = hasBg &&
        (pref.backgroundType.toUpperCase() == 'VIDEO' ||
            isVideoMediaUrl(bgUrl));
    final overlayOpacity = (pref.overlayDarkness.clamp(0, 100)) / 100.0;

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final bgCacheWidth =
        (MediaQuery.sizeOf(context).width * dpr).round().clamp(480, 1440);

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(gradient: palette.backgroundGradient),
              ),
              if (hasBg) ...[
                if (isVideoBg)
                  SmartVideoBackground(
                    videoUrl: bgUrl,
                    fit: BoxFit.cover,
                  )
                else
                  SmartNetworkImage(
                    imageUrl: bgUrl,
                    fit: BoxFit.cover,
                    cacheWidth: bgCacheWidth,
                    filterQuality: FilterQuality.low,
                    showLoadingIndicator: false,
                    placeholder: const SizedBox.shrink(),
                    errorWidget: const SizedBox.shrink(),
                  ),
                IgnorePointer(
                  child: ColoredBox(
                    color: (palette.isDark ? Colors.black : Colors.white)
                        .withValues(alpha: overlayOpacity),
                  ),
                ),
              ],
            ],
          ),
        ),
        child,
      ],
    );
  }
}

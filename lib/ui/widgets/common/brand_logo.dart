import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

enum BrandLogoVariant { horizontal, stacked }

/// Logo thương hiệu SmartTask tự động chuyển đổi Light / Dark mode
/// tương đồng 1:1 với component `BrandLogo.tsx` trên Web App.
class BrandLogo extends StatelessWidget {
  final BrandLogoVariant variant;
  final double? height;
  final double? width;

  const BrandLogo({
    super.key,
    this.variant = BrandLogoVariant.horizontal,
    this.height,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.palette.isDark;
    final assetPath = switch (variant) {
      BrandLogoVariant.stacked => isDark
          ? 'assets/brand/logo-stacked-dark.png'
          : 'assets/brand/logo-stacked-light.png',
      BrandLogoVariant.horizontal => isDark
          ? 'assets/brand/logo-horizontal-dark.png'
          : 'assets/brand/logo-horizontal-light.png',
    };

    return Image.asset(
      assetPath,
      height: height ?? (variant == BrandLogoVariant.horizontal ? 30 : 72),
      width: width,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, _, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandFavicon(size: height ?? 28),
          const SizedBox(width: 8),
          Text(
            'SmartTask AI',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: context.palette.primary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Biểu tượng Favicon SmartTask (`/brand/favicon.png`) dùng trên header & badge.
class BrandFavicon extends StatelessWidget {
  final double size;
  final double borderRadius;

  const BrandFavicon({
    super.key,
    this.size = 26,
    this.borderRadius = 8,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.asset(
        'assets/brand/favicon.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, _, _) => Icon(
          Icons.check_box_rounded,
          size: size,
          color: context.palette.primary,
        ),
      ),
    );
  }
}

/// Icon Google chính thức từ asset `assets/brand/google.png`.
class GoogleMarkIcon extends StatelessWidget {
  final double size;

  const GoogleMarkIcon({super.key, this.size = 18});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/brand/google.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, _, _) => Icon(
        Icons.g_mobiledata_rounded,
        size: size,
        color: context.palette.primary,
      ),
    );
  }
}

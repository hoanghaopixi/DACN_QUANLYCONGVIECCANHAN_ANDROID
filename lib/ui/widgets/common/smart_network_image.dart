import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/security/input_security_guard.dart';
import '../../../data/services/api_client.dart';

/// Cache nhỏ giúp tránh decode base64 lặp đi lặp lại mỗi frame.
final Map<String, Uint8List> _base64MemoryCache = <String, Uint8List>{};

Uint8List? decodeSmartBase64Image(String dataUri) {
  final cached = _base64MemoryCache[dataUri];
  if (cached != null) return cached;
  try {
    final idx = dataUri.indexOf('base64,');
    if (idx == -1) return null;
    final raw = dataUri.substring(idx + 7).replaceAll(RegExp(r'\s+'), '');
    final bytes = base64Decode(raw);
    if (bytes.isEmpty || bytes.length > InputSecurityGuard.maxInlineImageBytes) return null;
    // Chỉ giữ ảnh nhỏ trong cache vì khóa đã chứa toàn bộ chuỗi Base64.
    if (bytes.length > 256 * 1024) return bytes;
    if (_base64MemoryCache.length >= 24) {
      _base64MemoryCache.remove(_base64MemoryCache.keys.first);
    }
    _base64MemoryCache[dataUri] = bytes;
    return bytes;
  } catch (_) {
    return null;
  }
}

/// Header chuẩn cho tải ảnh tĩnh (`/api/uploads/**`, Google Avatar...).
/// Không đính kèm `Authorization` vì `GET /uploads/**` là public `permitAll()` —
/// gửi JWT hết hạn lên filter bảo mật sẽ bị 401 làm hỏng hiển thị ảnh.
Map<String, String> _buildImageHeaders() => const <String, String>{
      'Accept': 'image/*,*/*;q=0.8',
    };

/// Widget hiển thị ảnh an toàn từ URL backend, URL ngoài (Google...), hoặc `data:image/...;base64,...`.
/// Tự động chuẩn hóa URL (`localhost` -> `10.0.2.2`, `/uploads/...` -> `/api/uploads/...`),
/// hỗ trợ `gaplessPlayback`, trạng thái đang tải và fallback gọn gàng không bao giờ văng lỗi đỏ.
class SmartNetworkImage extends StatelessWidget {
  final String? imageUrl;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final Widget? placeholder;
  final Widget? errorWidget;
  final bool showLoadingIndicator;
  final FilterQuality filterQuality;
  final int? cacheWidth;
  final int? cacheHeight;

  const SmartNetworkImage({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
    this.placeholder,
    this.errorWidget,
    this.showLoadingIndicator = true,
    this.filterQuality = FilterQuality.medium,
    this.cacheWidth,
    this.cacheHeight,
  });

  @override
  Widget build(BuildContext context) {
    final resolved = ApiClient.instance.resolveMediaUrl(imageUrl);
    final fallback =
        errorWidget ?? placeholder ?? SizedBox(width: width, height: height);

    if (resolved == null || resolved.isEmpty) {
      return _wrapClip(fallback);
    }

    if (resolved.startsWith('data:image')) {
      final bytes = decodeSmartBase64Image(resolved);
      if (bytes == null || bytes.isEmpty) {
        return _wrapClip(fallback);
      }
      return _wrapClip(
        Image.memory(
          bytes,
          width: width,
          height: height,
          cacheWidth: cacheWidth,
          cacheHeight: cacheHeight,
          fit: fit,
          gaplessPlayback: true,
          filterQuality: filterQuality,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }

    return _wrapClip(
      Image.network(
        resolved,
        width: width,
        height: height,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        fit: fit,
        gaplessPlayback: true,
        filterQuality: filterQuality,
        headers: _buildImageHeaders(),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          if (placeholder != null) return placeholder!;
          if (!showLoadingIndicator) {
            return SizedBox(width: width, height: height);
          }
          final palette = context.palette;
          return Container(
            width: width,
            height: height,
            color: palette.bgMid.withValues(alpha: 0.45),
            alignment: Alignment.center,
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: palette.primary,
                value: loadingProgress.expectedTotalBytes != null &&
                        loadingProgress.expectedTotalBytes! > 0
                    ? loadingProgress.cumulativeBytesLoaded /
                        loadingProgress.expectedTotalBytes!
                    : null,
              ),
            ),
          );
        },
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }

  Widget _wrapClip(Widget child) {
    if (borderRadius == null) return child;
    return ClipRRect(borderRadius: borderRadius!, child: child);
  }
}

/// Avatar hình tròn an toàn thay thế `CircleAvatar(backgroundImage: NetworkImage(...))`.
/// Không bao giờ văng `NetworkImageLoadException`; luôn hiện ảnh đầy đủ khi tải được và tự fallback về chữ cái đầu hoặc icon.
class SmartAvatar extends StatelessWidget {
  final String? imageUrl;
  final String? name;
  final double radius;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final IconData? fallbackIcon;
  final double? fontSize;
  final Border? border;

  const SmartAvatar({
    super.key,
    this.imageUrl,
    this.name,
    this.radius = 20,
    this.backgroundColor,
    this.foregroundColor,
    this.fallbackIcon,
    this.fontSize,
    this.border,
  });

  String _initial() {
    final trimmed = (name ?? '').trim();
    if (trimmed.isEmpty) return 'U';
    return trimmed.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final diameter = radius * 2;
    final bg = backgroundColor ?? palette.primaryBg;
    final fg = foregroundColor ?? palette.primary;

    final fallback = Container(
      width: diameter,
      height: diameter,
      color: bg,
      alignment: Alignment.center,
      child: fallbackIcon != null && (name == null || name!.trim().isEmpty)
          ? Icon(fallbackIcon, size: radius * 0.95, color: fg)
          : Text(
              _initial(),
              style: TextStyle(
                color: fg,
                fontSize: fontSize ?? (radius * 0.78).clamp(9.0, 24.0),
                fontWeight: FontWeight.w700,
              ),
            ),
    );

    final resolved = ApiClient.instance.resolveMediaUrl(imageUrl);

    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        border: border,
      ),
      clipBehavior: Clip.antiAlias,
      child: resolved == null || resolved.isEmpty
          ? fallback
          : SmartNetworkImage(
              imageUrl: resolved,
              width: diameter,
              height: diameter,
              cacheWidth: (diameter * MediaQuery.devicePixelRatioOf(context))
                  .round()
                  .clamp(48, 256),
              fit: BoxFit.cover,
              placeholder: fallback,
              errorWidget: fallback,
              showLoadingIndicator: false,
            ),
    );
  }
}

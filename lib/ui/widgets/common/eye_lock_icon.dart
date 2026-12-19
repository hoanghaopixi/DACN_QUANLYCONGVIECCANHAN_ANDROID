import 'package:flutter/material.dart';

/// Icon con mắt chuẩn Android Material Design cho trạng thái khóa/ẩn riêng tư.
/// - `locked = true`: con mắt gạch chéo (`Icons.visibility_off_outlined`).
/// - `locked = false`: con mắt mở (`Icons.visibility_outlined`).
class EyeLockIcon extends StatelessWidget {
  final bool locked;
  final double size;
  final Color? color;
  final double strokeWidth;

  const EyeLockIcon({
    super.key,
    this.locked = true,
    this.size = 18,
    this.color,
    this.strokeWidth = 2.0,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    return Icon(
      locked ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      size: size,
      color: effectiveColor,
    );
  }
}

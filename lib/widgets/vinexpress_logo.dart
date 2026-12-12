import 'package:flutter/material.dart';

/// Logo chính thức đồng bộ toàn hệ thống VinExpress (dùng cùng nguồn với icon app & phiếu in).
class VinExpressLogo extends StatelessWidget {
  const VinExpressLogo({
    super.key,
    this.size = 40,
    this.borderRadius,
    this.shadow = false,
  });

  final double size;
  final double? borderRadius;
  final bool shadow;

  static const String assetPath = 'assets/icons/vinexpress_logo.png';

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? (size * 0.24);
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.asset(
        assetPath,
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
      ),
    );
    if (!shadow) return image;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D9488).withValues(alpha: 0.24),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: image,
    );
  }
}

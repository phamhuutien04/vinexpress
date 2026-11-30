import 'package:flutter/material.dart';

/// Biểu tượng Google Maps thống nhất cho các nút mở chỉ đường bên ngoài app.
class GoogleMapsLauncherIcon extends StatelessWidget {
  const GoogleMapsLauncherIcon({super.key, this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/icons/google_maps_logo.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    errorBuilder: (_, __, ___) => Icon(
      Icons.map_outlined,
      color: const Color(0xFF1A73E8),
      size: size,
    ),
  );
}

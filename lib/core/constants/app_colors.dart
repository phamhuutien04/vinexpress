import 'package:flutter/material.dart';

/// Bảng màu VinExpress – phong cách "Cubox" (xem docs/DESIGN_PROMPT.md).
///
/// Tím‑xanh (indigo violet) là màu chủ đạo, vàng cam là màu nhấn cho kiện
/// hàng và huy hiệu. Nền dùng xám lavender rất nhạt để thẻ trắng nổi lên.
class AppColors {
  AppColors._();

  // === BRAND ===

  /// Tím chủ đạo – nút chính, liên kết, trạng thái đang chọn.
  static const Color primary = Color(0xFF5B4FE9);

  /// Tím đậm – header, pressed.
  static const Color primaryDark = Color(0xFF3F33C7);

  /// Tím rất đậm – nền thương hiệu tối.
  static const Color brandInk = Color(0xFF1E1A4D);

  /// Tím sáng – dùng trên nền tối.
  static const Color primaryLight = Color(0xFFB4AEFF);

  /// Nền nhạt của primary (chip chọn, icon tròn).
  static const Color primarySoft = Color(0xFFECEBFF);

  /// Xanh dừa nhạt – màu phụ.
  static const Color secondary = Color(0xFF6D7CFF);

  /// Vàng cam – kiện hàng, huy hiệu, điểm nhấn.
  static const Color accent = Color(0xFFFFB020);

  // === GRADIENTS (giữ cho tương thích; chỉ chuyển nhẹ trong cùng tông) ===

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF5B4FE9), Color(0xFF6D7CFF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient brandGradient = LinearGradient(
    colors: [Color(0xFF4A3FD6), Color(0xFF5B4FE9)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient accentGradient = LinearGradient(
    colors: [Color(0xFFFF9F1C), Color(0xFFFFB020)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // === NEUTRALS ===

  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);

  static const Color textPrimary = Color(0xFF16142E);
  static const Color textSecondary = Color(0xFF6B6985);
  static const Color textDisabled = Color(0xFFC9C7DB);

  /// Nền trang (sáng) – xám lavender.
  static const Color background = Color(0xFFF4F4FB);

  /// Viền / divider (sáng).
  static const Color border = Color(0xFFE6E5F2);

  // Dark mode
  static const Color darkBackground = Color(0xFF0F0E1A);
  static const Color darkSurface = Color(0xFF17162A);
  static const Color darkSurfaceHigh = Color(0xFF211F38);
  static const Color darkBorder = Color(0xFF2E2B4A);

  // === SEMANTIC ===

  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFDC2626);
  static const Color info = Color(0xFF2563EB);

  // === SHADOWS ===

  static Color get primaryShadow => primary.withValues(alpha: 0.25);
  static Color get secondaryShadow => secondary.withValues(alpha: 0.25);
  static Color get defaultShadow =>
      const Color(0xFF16142E).withValues(alpha: 0.08);

  /// Bóng rất nhẹ cho thẻ trắng.
  static List<BoxShadow> softShadow({double strength = 1}) => [
    BoxShadow(
      color: const Color(0xFF2A2463).withValues(alpha: 0.05 * strength),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ];

  // === OPACITY VARIANTS ===

  static Color get primary10 => primary.withValues(alpha: 0.1);
  static Color get primary20 => primary.withValues(alpha: 0.2);
  static Color get primary50 => primary.withValues(alpha: 0.5);
}

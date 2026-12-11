import 'package:flutter/material.dart';

/// Bảng màu VinExpress.
///
/// Teal đậm làm màu chủ đạo (đủ tương phản với chữ trắng), cyan cho gradient
/// và hổ phách làm màu nhấn. Màu trung tính dùng thang "slate" hơi ngả xanh
/// để giao diện sạch và hiện đại hơn xám thuần.
class AppColors {
  AppColors._();

  // === BRAND ===

  /// Teal chủ đạo – nút chính, liên kết, trạng thái đang chọn.
  static const Color primary = Color(0xFF0D9488);

  /// Teal đậm – nền thương hiệu, hover/pressed.
  static const Color primaryDark = Color(0xFF0F5F58);

  /// Teal rất đậm – nền hero / panel thương hiệu.
  static const Color brandInk = Color(0xFF062925);

  /// Teal sáng – dùng trên nền tối.
  static const Color primaryLight = Color(0xFF5EEAD4);

  /// Cyan phụ – gradient và điểm nhấn.
  static const Color secondary = Color(0xFF0891B2);

  /// Hổ phách – màu nhấn (huy hiệu, khuyến mãi, cảnh báo nhẹ).
  static const Color accent = Color(0xFFF59E0B);

  // === GRADIENTS ===

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF0D9488), Color(0xFF0891B2)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Gradient nền thương hiệu cho màn hình đăng nhập, hero, header.
  static const LinearGradient brandGradient = LinearGradient(
    colors: [Color(0xFF042F2C), Color(0xFF0B4D47), Color(0xFF0E6B63)],
    stops: [0, 0.55, 1],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient accentGradient = LinearGradient(
    colors: [Color(0xFFFB923C), Color(0xFFF59E0B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // === NEUTRALS (slate) ===

  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);

  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textDisabled = Color(0xFFCBD5E1);

  /// Nền trang (sáng).
  static const Color background = Color(0xFFF6F8FA);

  /// Đường viền / divider (sáng).
  static const Color border = Color(0xFFE2E8F0);

  // Bề mặt cho dark mode
  static const Color darkBackground = Color(0xFF0B1120);
  static const Color darkSurface = Color(0xFF111827);
  static const Color darkSurfaceHigh = Color(0xFF1B2433);
  static const Color darkBorder = Color(0xFF263244);

  // === SEMANTIC ===

  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFDC2626);
  static const Color info = Color(0xFF2563EB);

  // === SHADOWS ===

  static Color get primaryShadow => primary.withValues(alpha: 0.28);
  static Color get secondaryShadow => secondary.withValues(alpha: 0.28);
  static Color get defaultShadow =>
      const Color(0xFF0F172A).withValues(alpha: 0.08);

  /// Đổ bóng mềm nhiều lớp cho thẻ nổi.
  static List<BoxShadow> softShadow({double strength = 1}) => [
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.04 * strength),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.06 * strength),
      blurRadius: 24,
      offset: const Offset(0, 10),
    ),
  ];

  // === OPACITY VARIANTS ===

  static Color get primary10 => primary.withValues(alpha: 0.1);
  static Color get primary20 => primary.withValues(alpha: 0.2);
  static Color get primary50 => primary.withValues(alpha: 0.5);
}

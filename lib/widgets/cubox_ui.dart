import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';

/// Các thành phần giao diện dùng chung theo docs/DESIGN_PROMPT.md.

/// Icon minh hoạ màu từ bộ "Logistics | Flat" của Magnific trên Flaticon.
/// Giấy phép Flaticon miễn phí – BẮT BUỘC ghi nguồn (xem [FlaticonCredit]
/// và docs/CREDITS.md).
abstract final class AppIcons {
  static const String _dir = 'assets/icons/flaticon';
  static const String createOrder = '$_dir/create_order.png';
  static const String orders = '$_dir/orders.png';
  static const String wallet = '$_dir/wallet.png';
  static const String support = '$_dir/support.png';
  static const String waitingPickup = '$_dir/waiting_pickup.png';
  static const String inTransit = '$_dir/in_transit.png';
  static const String delivered = '$_dir/delivered.png';
  static const String tracking = '$_dir/tracking.png';
}

/// Dòng ghi nguồn icon theo yêu cầu giấy phép Flaticon.
class FlaticonCredit extends StatelessWidget {
  const FlaticonCredit({super.key});

  @override
  Widget build(BuildContext context) => Text(
    'Icon minh hoạ: Magnific – Flaticon (flaticon.com)',
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.labelSmall,
  );
}

/// Khối header màu tím bo tròn đáy, tự chừa khoảng status bar.
class BrandHeader extends StatelessWidget {
  const BrandHeader({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 28),
    this.includeTopInset = true,
    this.radius = 28,
  });

  final Widget child;
  final EdgeInsets padding;
  final bool includeTopInset;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final top = includeTopInset ? MediaQuery.paddingOf(context).top : 0.0;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: padding.copyWith(top: padding.top + top),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2A2366) : AppColors.primary,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(radius)),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: IconTheme.merge(
          data: const IconThemeData(color: Colors.white),
          child: child,
        ),
      ),
    );
  }
}

/// Minh hoạ kiện hàng dạng khối isometric, vẽ hoàn toàn bằng code.
class ParcelIllustration extends StatelessWidget {
  const ParcelIllustration({
    super.key,
    this.size = 120,
    this.onDark = false,
    this.showSpeedLines = true,
  });

  final double size;
  final bool onDark;
  final bool showSpeedLines;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _ParcelPainter(onDark: onDark, speedLines: showSpeedLines),
    ),
  );
}

class _ParcelPainter extends CustomPainter {
  _ParcelPainter({required this.onDark, required this.speedLines});

  final bool onDark;
  final bool speedLines;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final cx = s * 0.56;
    final a = s * 0.30; // nửa bề ngang mặt trên
    final b = s * 0.16; // nửa chiều cao mặt trên
    final h = s * 0.34; // chiều cao thân hộp
    final y0 = s * 0.18;

    final top = Offset(cx, y0);
    final right = Offset(cx + a, y0 + b);
    final front = Offset(cx, y0 + 2 * b);
    final left = Offset(cx - a, y0 + b);
    Offset down(Offset o) => o.translate(0, h);

    // Bóng đổ dưới đáy.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, down(front).dy + s * 0.04),
        width: a * 2.3,
        height: s * 0.09,
      ),
      Paint()
        ..color = (onDark ? Colors.black : const Color(0xFF2A2463)).withValues(
          alpha: onDark ? 0.22 : 0.10,
        ),
    );

    Path poly(List<Offset> pts) => Path()..addPolygon(pts, true);

    // Ba mặt hộp.
    canvas.drawPath(
      poly([left, front, down(front), down(left)]),
      Paint()..color = const Color(0xFFFFB020),
    );
    canvas.drawPath(
      poly([front, right, down(right), down(front)]),
      Paint()..color = const Color(0xFFE88E0C),
    );
    canvas.drawPath(
      poly([top, right, front, left]),
      Paint()..color = const Color(0xFFFFCF6B),
    );

    // Băng keo dọc giữa mặt trên và xuống mặt phải.
    final tape = Paint()..color = const Color(0xFFFFE7B3);
    final t = 0.13; // độ rộng băng keo theo tỉ lệ cạnh
    Offset lerp(Offset p, Offset q, double k) => Offset.lerp(p, q, k)!;
    final tl1 = lerp(left, top, 0.5 - t / 2);
    final tl2 = lerp(left, top, 0.5 + t / 2);
    final tr1 = lerp(front, right, 0.5 - t / 2);
    final tr2 = lerp(front, right, 0.5 + t / 2);
    canvas.drawPath(poly([tl1, tl2, tr2, tr1]), tape);
    canvas.drawPath(
      poly([
        tr1,
        tr2,
        down(tr2).translate(0, -h * 0.45),
        down(tr1).translate(0, -h * 0.45),
      ]),
      Paint()..color = const Color(0xFFF5D08A),
    );

    // Viền mảnh cho khối rõ nét.
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.008
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFB86A00).withValues(alpha: 0.35);
    canvas.drawPath(
      poly([top, right, down(right), down(front), down(left), left]),
      edge,
    );
    canvas.drawLine(left, front, edge);
    canvas.drawLine(front, right, edge);
    canvas.drawLine(front, down(front), edge);

    // Vạch tốc độ bên trái.
    if (speedLines) {
      final line = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = s * 0.035
        ..color = (onDark ? Colors.white : AppColors.primary).withValues(
          alpha: onDark ? 0.55 : 0.35,
        );
      final baseX = left.dx - s * 0.06;
      for (final (dy, len) in [(0.40, 0.20), (0.52, 0.28), (0.64, 0.16)]) {
        canvas.drawLine(
          Offset(baseX - s * len, s * dy),
          Offset(baseX, s * dy),
          line,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ParcelPainter old) =>
      old.onDark != onDark || old.speedLines != speedLines;
}

/// Nút chức năng: vòng tròn màu nhạt + icon + nhãn ngắn bên dưới.
class QuickAction extends StatelessWidget {
  const QuickAction({
    super.key,
    this.icon,
    this.image,
    required this.label,
    required this.onTap,
    this.color,
  }) : assert(icon != null || image != null);

  final IconData? icon;

  /// Đường dẫn asset ảnh (ưu tiên hơn [icon] nếu có).
  final String? image;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tint = color ?? colors.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              padding: EdgeInsets.all(image != null ? 12 : 0),
              child: image != null
                  ? Image.asset(image!, filterQuality: FilterQuality.medium)
                  : Icon(icon, color: tint, size: 24),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hai điểm Lấy hàng → Giao đến nối bằng đường nét đứt.
class RouteStops extends StatelessWidget {
  const RouteStops({
    super.key,
    required this.fromLabel,
    required this.fromValue,
    required this.toLabel,
    required this.toValue,
    this.onTap,
  });

  final String fromLabel;
  final String fromValue;
  final String toLabel;
  final String toValue;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget row(Color dot, String label, String value) => Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: dot, width: 3),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.labelSmall),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
      ],
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            row(AppColors.accent, fromLabel, fromValue),
            Padding(
              padding: const EdgeInsets.only(left: 5),
              child: Row(
                children: [
                  CustomPaint(
                    size: const Size(2, 28),
                    painter: _DashPainter(colors.outline),
                  ),
                  const SizedBox(width: 19),
                  Expanded(child: Divider(color: colors.outlineVariant)),
                ],
              ),
            ),
            row(colors.primary, toLabel, toValue),
          ],
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.width
      ..strokeCap = StrokeCap.round;
    for (var y = 3.0; y < size.height - 2; y += 6) {
      canvas.drawLine(Offset(1, y), Offset(1, y + 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.color != color;
}

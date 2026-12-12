import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

abstract final class ShipperUi {
  static const double maxContentWidth = 860;
  static const double cardRadius = 24;
  static const double controlRadius = 16;

  static const Color jadePrimary = Color(0xFF00796B);
  static const Color jadeDeep = Color(0xFF005B4F);
  static const Color jadeBright = Color(0xFF00BFA5);
  static const Color jadeTint = Color(0xFFE0F7F4);
  static const Color jadeBorder = Color(0xFFCBEAE5);
  static const Color surfaceSubtle = Color(0xFFF5F9F9);

  static const LinearGradient heroGradient = LinearGradient(
    colors: [jadeDeep, jadePrimary, jadeDeep],
    stops: [0.0, 0.52, 1.0],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient offlineGradient = LinearGradient(
    colors: [Color(0xFF37474F), Color(0xFF455A64)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static EdgeInsets pagePadding(double width, {double bottom = 32}) {
    final horizontal = width >= 900 ? 28.0 : (width < 380 ? 12.0 : 16.0);
    return EdgeInsets.fromLTRB(horizontal, 16, horizontal, bottom);
  }

  static String formatMoney(dynamic value) {
    final number = (value as num?)?.round() ?? 0;
    final formatted = number.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
    return '$formattedđ';
  }
}

class ShipperConstrained extends StatelessWidget {
  const ShipperConstrained({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: ShipperUi.maxContentWidth),
        child: child,
      ),
    );
  }
}

class ShipperSurfaceCard extends StatelessWidget {
  const ShipperSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin,
    this.borderColor,
    this.backgroundColor,
    this.radius = ShipperUi.cardRadius,
    this.elevated = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? borderColor;
  final Color? backgroundColor;
  final double radius;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color:
            backgroundColor ??
            (isDark ? const Color(0xFF111F1D) : Colors.white),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color:
              borderColor ??
              (isDark ? const Color(0xFF1F3834) : ShipperUi.jadeBorder),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: elevated
                  ? (isDark ? 0.28 : 0.08)
                  : (isDark ? 0.16 : 0.04),
            ),
            blurRadius: elevated ? 22 : 12,
            offset: Offset(0, elevated ? 8 : 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class ShipperStatusPill extends StatelessWidget {
  const ShipperStatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.showDot = false,
    this.filled = false,
    this.foregroundColor,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool showDot;
  final bool filled;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final fg = foregroundColor ?? (filled ? Colors.white : color);
    final bg = filled ? color : color.withValues(alpha: 0.12);
    final border = filled ? color : color.withValues(alpha: 0.28);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: fg,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ShipperSectionHeader extends StatelessWidget {
  const ShipperSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.countLabel,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final String? countLabel;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                  fontSize: 17,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null)
          trailing!
        else if (countLabel != null)
          ShipperStatusPill(label: countLabel!, color: AppColors.primary),
      ],
    );
  }
}

class ShipperRouteTimeline extends StatelessWidget {
  const ShipperRouteTimeline({
    super.key,
    required this.pickupTitle,
    required this.pickupAddress,
    required this.dropoffTitle,
    required this.dropoffAddress,
    this.compact = false,
  });

  final String pickupTitle;
  final String pickupAddress;
  final String dropoffTitle;
  final String dropoffAddress;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pickupColor = const Color(0xFF1976D2);
    final dropoffColor = AppColors.primary;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                const SizedBox(height: 3),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: pickupColor.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: pickupColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: CustomPaint(
                      size: const Size(2, double.infinity),
                      painter: _DashedLinePainter(
                        color: colors.outlineVariant.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: dropoffColor.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.location_on_rounded,
                    size: 13,
                    color: dropoffColor,
                  ),
                ),
                const SizedBox(height: 2),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _RoutePointText(
                  label: pickupTitle,
                  address: pickupAddress,
                  accentColor: pickupColor,
                  compact: compact,
                ),
                SizedBox(height: compact ? 10 : 14),
                _RoutePointText(
                  label: dropoffTitle,
                  address: dropoffAddress,
                  accentColor: dropoffColor,
                  compact: compact,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutePointText extends StatelessWidget {
  const _RoutePointText({
    required this.label,
    required this.address,
    required this.accentColor,
    required this.compact,
  });

  final String label;
  final String address;
  final Color accentColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: compact ? 12.5 : 13.5,
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          address,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.onSurfaceVariant,
            fontSize: compact ? 12.5 : 13,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    const dashHeight = 4.0;
    const dashSpace = 4.0;
    var y = 0.0;
    final x = size.width / 2;
    while (y < size.height) {
      final endY = (y + dashHeight).clamp(0.0, size.height);
      canvas.drawLine(Offset(x, y), Offset(x, endY), paint);
      y += dashHeight + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

class ShipperEmptyStateCard extends StatelessWidget {
  const ShipperEmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.accentColor = AppColors.primary,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color accentColor;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ShipperSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
              border: Border.all(
                color: accentColor.withValues(alpha: 0.22),
                width: 1.5,
              ),
            ),
            child: Center(
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 28, color: accentColor),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 18),
            FilledButton.tonalIcon(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: accentColor.withValues(alpha: 0.14),
                foregroundColor: accentColor,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: Icon(actionIcon ?? Icons.refresh_rounded, size: 18),
              label: Text(
                actionLabel!,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ShipperHeroBackdrop extends StatelessWidget {
  const ShipperHeroBackdrop({
    super.key,
    required this.child,
    this.gradient = ShipperUi.heroGradient,
    this.borderRadius = 24,
    this.padding = const EdgeInsets.all(20),
    this.shadowColor,
  });

  final Widget child;
  final Gradient gradient;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final Color? shadowColor;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: (shadowColor ?? AppColors.primary).withValues(alpha: 0.24),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Stack(
          children: [
            Positioned(
              right: -28,
              top: -32,
              child: Container(
                width: 136,
                height: 136,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.1),
                ),
              ),
            ),
            Positioned(
              right: 44,
              bottom: -48,
              child: Container(
                width: 108,
                height: 108,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.07),
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

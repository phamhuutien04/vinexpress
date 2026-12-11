import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

abstract final class DriverUi {
  static const double maxContentWidth = 1040;
  static const double cardRadius = 22;
  static const double controlRadius = 14;

  static const Color sidebarTop = Color(0xFF16123A);
  static const Color sidebarBottom = Color(0xFF221C52);
  static const Color blue = Color(0xFF0EA5E9);
  static const Color indigo = Color(0xFF6366F1);
  static const Color amber = Color(0xFFF59E0B);
  static const Color coral = Color(0xFFEF4444);

  static const LinearGradient heroGradient = LinearGradient(
    colors: [Color(0xFF5B4FE9), AppColors.primary, AppColors.secondary],
    stops: [0.0, 0.52, 1.0],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient accentGradient = LinearGradient(
    colors: [AppColors.primary, AppColors.secondary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static EdgeInsets pagePadding(double width, {double bottom = 32}) {
    final horizontal = width >= 960 ? 28.0 : (width < 380 ? 12.0 : 16.0);
    return EdgeInsets.fromLTRB(horizontal, 18, horizontal, bottom);
  }

  static String formatWeight(dynamic value) {
    final number = value is num ? value : num.tryParse('$value');
    if (number == null) return 'Chưa cập nhật';
    if (number >= 1000) {
      final tons = number / 1000;
      final formatted = tons.toStringAsFixed(tons % 1 == 0 ? 0 : 1);
      return '$formatted tấn (${number.toStringAsFixed(0)} kg)';
    }
    return '${number.toStringAsFixed(number % 1 == 0 ? 0 : 1)} kg';
  }

  static String vehicleStatusLabel(dynamic raw) => switch ('$raw') {
    'SAN_SANG' => 'Sẵn sàng',
    'DANG_CHAY' || 'DANG_VAN_CHUYEN' => 'Đang chạy tuyến',
    'CHO_CHANG_VE' => 'Chờ chặng quay về',
    'BAO_TRI' => 'Đang bảo trì',
    _ => '$raw'.trim().isEmpty || '$raw' == 'null' ? 'Chưa cập nhật' : '$raw',
  };

  static Color vehicleStatusColor(dynamic raw) => switch ('$raw') {
    'SAN_SANG' => AppColors.success,
    'DANG_CHAY' || 'DANG_VAN_CHUYEN' => blue,
    'CHO_CHANG_VE' => amber,
    'BAO_TRI' => coral,
    _ => AppColors.textSecondary,
  };

  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'TX';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}

class DriverConstrained extends StatelessWidget {
  const DriverConstrained({
    super.key,
    required this.child,
    this.maxWidth = DriverUi.maxContentWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

class DriverSurfaceCard extends StatelessWidget {
  const DriverSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin,
    this.borderColor,
    this.backgroundColor,
    this.radius = DriverUi.cardRadius,
    this.elevated = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? borderColor;
  final Color? backgroundColor;
  final double radius;
  final bool elevated;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final surface =
        backgroundColor ??
        (isDark ? colors.surfaceContainerLow : colors.surface);
    final inner = Padding(padding: padding, child: child);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color:
              borderColor ??
              colors.outlineVariant.withValues(alpha: isDark ? 0.48 : 0.72),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: elevated
                  ? (isDark ? 0.28 : 0.08)
                  : (isDark ? 0.16 : 0.035),
            ),
            blurRadius: elevated ? 22 : 14,
            offset: Offset(0, elevated ? 8 : 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: onTap == null
            ? inner
            : Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(radius),
                  child: inner,
                ),
              ),
      ),
    );
  }
}

class DriverHeroCard extends StatelessWidget {
  const DriverHeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.watermarkIcon = Icons.local_shipping_rounded,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final IconData watermarkIcon;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: DriverUi.heroGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.24),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Positioned(
              right: -36,
              top: -42,
              child: Container(
                width: 156,
                height: 156,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              ),
            ),
            Positioned(
              right: -18,
              bottom: -32,
              child: Icon(
                watermarkIcon,
                size: 148,
                color: Colors.white.withValues(alpha: 0.11),
              ),
            ),
            Positioned(
              left: -28,
              bottom: -48,
              child: Container(
                width: 118,
                height: 118,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.10),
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

class DriverStatusBadge extends StatelessWidget {
  const DriverStatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.showDot = false,
    this.filled = false,
    this.onDark = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool showDot;
  final bool filled;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final fg = onDark
        ? Colors.white
        : filled
        ? Colors.white
        : color;
    final bg = onDark
        ? Colors.white.withValues(alpha: 0.16)
        : filled
        ? color
        : color.withValues(alpha: 0.12);
    final border = onDark
        ? Colors.white.withValues(alpha: 0.24)
        : filled
        ? color
        : color.withValues(alpha: 0.28);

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
                color: onDark ? color : fg,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 13.5, color: fg),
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
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DriverLicensePlateBadge extends StatelessWidget {
  const DriverLicensePlateBadge({super.key, required this.plate});

  final String? plate;

  @override
  Widget build(BuildContext context) {
    final assigned = plate != null && plate!.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: assigned
            ? const Color(0xFFFFF8E1)
            : Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: assigned ? const Color(0xFF1F2937) : Colors.white30,
          width: 1.5,
        ),
        boxShadow: assigned
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.local_shipping_rounded,
            size: 15,
            color: assigned ? const Color(0xFF1F2937) : Colors.white70,
          ),
          const SizedBox(width: 6),
          Text(
            assigned ? plate!.trim().toUpperCase() : 'CHƯA GÁN XE',
            style: TextStyle(
              color: assigned ? const Color(0xFF111827) : Colors.white,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.0,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }
}

class DriverSectionHeader extends StatelessWidget {
  const DriverSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 4,
          height: 22,
          decoration: BoxDecoration(
            gradient: DriverUi.accentGradient,
            borderRadius: BorderRadius.circular(99),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: 16.5,
                  letterSpacing: -0.2,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 1),
                Text(
                  subtitle!,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 10), trailing!],
      ],
    );
  }
}

class DriverMetricTile extends StatelessWidget {
  const DriverMetricTile({
    super.key,
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DriverSurfaceCard(
      padding: const EdgeInsets.all(14),
      radius: 18,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              const Spacer(),
              if (onTap != null)
                Icon(
                  Icons.arrow_outward_rounded,
                  size: 15,
                  color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              height: 1.05,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class DriverEmptyState extends StatelessWidget {
  const DriverEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.accentColor = AppColors.primary,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DriverSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.11),
              shape: BoxShape.circle,
              border: Border.all(
                color: accentColor.withValues(alpha: 0.24),
                width: 1.5,
              ),
            ),
            child: Icon(icon, size: 30, color: accentColor),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class DriverLoadingSkeleton extends StatefulWidget {
  const DriverLoadingSkeleton({super.key});

  @override
  State<DriverLoadingSkeleton> createState() => _DriverLoadingSkeletonState();
}

class _DriverLoadingSkeletonState extends State<DriverLoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final shimmer = Color.lerp(
          isDark
              ? colors.surfaceContainerLow
              : colors.surfaceContainerHighest.withValues(alpha: 0.45),
          isDark
              ? colors.surfaceContainerHigh
              : colors.surfaceContainerHighest.withValues(alpha: 0.85),
          _controller.value,
        )!;
        Widget box(double h) => Container(
          height: h,
          decoration: BoxDecoration(
            color: shimmer,
            borderRadius: BorderRadius.circular(20),
          ),
        );
        return LayoutBuilder(
          builder: (context, constraints) => ListView(
            padding: DriverUi.pagePadding(constraints.maxWidth),
            children: [
              DriverConstrained(
                child: Column(
                  children: [
                    box(156),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(child: box(96)),
                        const SizedBox(width: 10),
                        Expanded(child: box(96)),
                        const SizedBox(width: 10),
                        Expanded(child: box(96)),
                      ],
                    ),
                    const SizedBox(height: 22),
                    box(290),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

abstract final class WhStaffUi {
  static const double maxContentWidth = 1040;
  static const double cardRadius = 22;
  static const double controlRadius = 14;

  static const Color blue = Color(0xFF0EA5E9);
  static const Color indigo = Color(0xFF6366F1);
  static const Color amber = Color(0xFFF59E0B);
  static const Color coral = Color(0xFFEF4444);

  static const LinearGradient heroGradient = LinearGradient(
    colors: [Color(0xFF3F33C7), AppColors.primary, AppColors.secondary],
    stops: [0.0, 0.56, 1.0],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient deepHeroGradient = LinearGradient(
    colors: [Color(0xFF1A1544), Color(0xFF2A2270), Color(0xFF4A3FD6)],
    stops: [0.0, 0.55, 1.0],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static EdgeInsets pagePadding(double width, {double bottom = 32}) {
    final horizontal = width >= 960 ? 28.0 : (width < 380 ? 12.0 : 16.0);
    return EdgeInsets.fromLTRB(horizontal, 18, horizontal, bottom);
  }

  static Color statusColor(String status) => switch (status) {
    'DA_GIAO_HANG' || 'HOAN_THANH' => AppColors.success,
    'DA_LAY_HANG' => amber,
    'DA_XEP_HANG' || 'DANG_VAN_CHUYEN' => blue,
    'DEN_KHO_TRUNG_CHUYEN' => indigo,
    'DEN_KHO_DICH' => AppColors.primary,
    'GIAO_HANG_THAT_BAI' || 'HOAN_HANG' || 'DA_HUY' => coral,
    _ => const Color(0xFF64748B),
  };

  static String statusLabel(String status) => switch (status) {
    'CHO_XAC_NHAN' => 'Chờ xác nhận',
    'CHO_LAY_HANG' => 'Chờ lấy hàng',
    'DA_LAY_HANG' => 'Đang mang về kho',
    'DA_XEP_HANG' => 'Đã xếp lên xe',
    'DANG_VAN_CHUYEN' => 'Đang vận chuyển',
    'DEN_KHO_TRUNG_CHUYEN' => 'Đến kho trung chuyển',
    'DEN_KHO_DICH' => 'Đến kho đích',
    'GIAO_CHO_SHIPPER' => 'Đã giao shipper',
    'DANG_GIAO_HANG' => 'Đang giao hàng',
    'DA_GIAO_HANG' || 'HOAN_THANH' => 'Đã giao hàng',
    'GIAO_HANG_THAT_BAI' => 'Giao thất bại',
    'HOAN_HANG' => 'Hoàn hàng',
    'DA_HUY' => 'Đã hủy',
    _ => status.isEmpty ? 'Chưa xác định' : status.replaceAll('_', ' '),
  };

  static IconData statusIcon(String status) => switch (status) {
    'DA_LAY_HANG' => Icons.downloading_rounded,
    'DA_XEP_HANG' => Icons.move_to_inbox_rounded,
    'DANG_VAN_CHUYEN' => Icons.local_shipping_rounded,
    'DEN_KHO_TRUNG_CHUYEN' => Icons.hub_rounded,
    'DEN_KHO_DICH' => Icons.warehouse_rounded,
    'DA_GIAO_HANG' || 'HOAN_THANH' => Icons.verified_rounded,
    'GIAO_HANG_THAT_BAI' || 'HOAN_HANG' || 'DA_HUY' => Icons.error_outline_rounded,
    _ => Icons.inventory_2_outlined,
  };
}

class WhConstrained extends StatelessWidget {
  const WhConstrained({
    super.key,
    required this.child,
    this.maxWidth = WhStaffUi.maxContentWidth,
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

class WhSurfaceCard extends StatelessWidget {
  const WhSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin,
    this.borderColor,
    this.backgroundColor,
    this.radius = WhStaffUi.cardRadius,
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

class WhHeroBackdrop extends StatelessWidget {
  const WhHeroBackdrop({
    super.key,
    required this.child,
    this.gradient = WhStaffUi.heroGradient,
    this.borderRadius = 24,
    this.padding = const EdgeInsets.all(22),
  });

  final Widget child;
  final Gradient gradient;
  final double borderRadius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.24),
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
              right: -34,
              top: -38,
              child: Container(
                width: 156,
                height: 156,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.1),
                ),
              ),
            ),
            Positioned(
              right: 52,
              bottom: -56,
              child: Container(
                width: 120,
                height: 120,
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

class WhStatusPill extends StatelessWidget {
  const WhStatusPill({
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
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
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
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class WhSectionHeader extends StatelessWidget {
  const WhSectionHeader({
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
                  fontSize: 17.5,
                  letterSpacing: -0.25,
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
        if (trailing != null) ...[
          const SizedBox(width: 10),
          trailing!,
        ] else if (countLabel != null) ...[
          const SizedBox(width: 10),
          WhStatusPill(label: countLabel!, color: AppColors.primary),
        ],
      ],
    );
  }
}

class WhKpiTile extends StatelessWidget {
  const WhKpiTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.subtitle,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return WhSurfaceCard(
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const Spacer(),
              if (onTap != null)
                Icon(
                  Icons.arrow_outward_rounded,
                  size: 16,
                  color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                ),
            ],
          ),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
                height: 1.05,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class WhEmptyState extends StatelessWidget {
  const WhEmptyState({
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

    return WhSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
              border: Border.all(
                color: accentColor.withValues(alpha: 0.24),
                width: 1.5,
              ),
            ),
            child: Center(
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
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

class WhLoadingSkeleton extends StatefulWidget {
  const WhLoadingSkeleton({super.key});

  @override
  State<WhLoadingSkeleton> createState() => _WhLoadingSkeletonState();
}

class _WhLoadingSkeletonState extends State<WhLoadingSkeleton>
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
        final fill = Color.lerp(
          isDark
              ? colors.surfaceContainerLow
              : colors.surfaceContainerHighest.withValues(alpha: 0.45),
          isDark
              ? colors.surfaceContainerHigh
              : colors.surfaceContainerHighest.withValues(alpha: 0.85),
          _controller.value,
        )!;

        Widget box(double height) => Container(
          height: height,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(20),
          ),
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 760;
            return ListView(
              padding: WhStaffUi.pagePadding(constraints.maxWidth),
              children: [
                WhConstrained(
                  child: Column(
                    children: [
                      box(164),
                      const SizedBox(height: 16),
                      if (wide)
                        Row(
                          children: [
                            Expanded(child: box(120)),
                            const SizedBox(width: 12),
                            Expanded(child: box(120)),
                            const SizedBox(width: 12),
                            Expanded(child: box(120)),
                          ],
                        )
                      else ...[
                        box(112),
                        const SizedBox(height: 12),
                        box(112),
                      ],
                      const SizedBox(height: 18),
                      box(92),
                      const SizedBox(height: 10),
                      box(92),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

abstract final class AdminUi {
  static const double maxContentWidth = 1360;
  static const double cardRadius = 20;
  static const double controlRadius = 13;

  static const Color sidebarTop = Color(0xFF0A1F22);
  static const Color sidebarBottom = Color(0xFF102E33);
  static const Color emerald = Color(0xFF00BFA5);
  static const Color cyan = Color(0xFF26C6DA);
  static const Color indigo = Color(0xFF6366F1);
  static const Color amber = Color(0xFFF59E0B);
  static const Color coral = Color(0xFFEF4444);
  static const Color blue = Color(0xFF0EA5E9);

  static const LinearGradient heroGradient = LinearGradient(
    colors: [Color(0xFF092226), Color(0xFF0D3A3E), Color(0xFF0F5E5B)],
    stops: [0.0, 0.55, 1.0],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient accentGradient = LinearGradient(
    colors: [AppColors.primary, AppColors.secondary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static EdgeInsets pagePadding(double width, {double bottom = 96}) {
    final horizontal = width >= 1100 ? 28.0 : (width >= 600 ? 20.0 : 14.0);
    return EdgeInsets.fromLTRB(horizontal, 20, horizontal, bottom);
  }

  static String formatMoney(dynamic value) {
    final amount = (value as num?)?.round() ?? 0;
    final formatted = amount.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
    return '$formattedđ';
  }

  static String formatCompactMoney(double value) {
    final abs = value.abs();
    final sign = value < 0 ? '-' : '';
    if (abs >= 1000000000) {
      return '$sign${(abs / 1000000000).toStringAsFixed(1)} tỷ';
    }
    if (abs >= 1000000) {
      final m = abs / 1000000;
      return '$sign${m >= 10 ? m.toStringAsFixed(0) : m.toStringAsFixed(1)}tr';
    }
    if (abs >= 1000) {
      return '$sign${(abs / 1000).toStringAsFixed(0)}k';
    }
    return '$sign${abs.round()}đ';
  }

  static String formatCompactNumber(num value) {
    final abs = value.abs();
    if (abs >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
    if (abs >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
    return value.round().toString();
  }
}

class AdminConstrained extends StatelessWidget {
  const AdminConstrained({
    super.key,
    required this.child,
    this.maxWidth = AdminUi.maxContentWidth,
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

class AdminSurfaceCard extends StatelessWidget {
  const AdminSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin,
    this.borderColor,
    this.backgroundColor,
    this.radius = AdminUi.cardRadius,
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

    final cardColor =
        backgroundColor ??
        (isDark ? colors.surfaceContainerLow : colors.surface);

    final content = Padding(padding: padding, child: child);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color:
              borderColor ??
              colors.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.72),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: elevated
                  ? (isDark ? 0.30 : 0.08)
                  : (isDark ? 0.16 : 0.035),
            ),
            blurRadius: elevated ? 26 : 16,
            offset: Offset(0, elevated ? 10 : 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: onTap == null
            ? content
            : Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(radius),
                  child: content,
                ),
              ),
      ),
    );
  }
}

class AdminSectionHeader extends StatelessWidget {
  const AdminSectionHeader({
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
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    );
  }
}

class AdminBadgePill extends StatelessWidget {
  const AdminBadgePill({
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
                fontSize: 11.5,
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

class AdminKpiCard extends StatefulWidget {
  const AdminKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.subtitle,
    this.trendLabel,
    this.trendPositive,
    this.sparkline = const [],
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? subtitle;
  final String? trendLabel;
  final bool? trendPositive;
  final List<double> sparkline;
  final VoidCallback? onTap;

  @override
  State<AdminKpiCard> createState() => _AdminKpiCardState();
}

class _AdminKpiCardState extends State<AdminKpiCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: isDark ? colors.surfaceContainerLow : colors.surface,
          borderRadius: BorderRadius.circular(AdminUi.cardRadius),
          border: Border.all(
            color: _hovered && widget.onTap != null
                ? widget.color.withValues(alpha: 0.55)
                : colors.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.72),
            width: _hovered && widget.onTap != null ? 1.3 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: (_hovered ? widget.color : Colors.black).withValues(
                alpha: _hovered
                    ? (isDark ? 0.22 : 0.10)
                    : (isDark ? 0.16 : 0.035),
              ),
              blurRadius: _hovered ? 22 : 14,
              offset: Offset(0, _hovered ? 8 : 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AdminUi.cardRadius),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.all(18),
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
                            gradient: LinearGradient(
                              colors: [
                                widget.color.withValues(alpha: 0.18),
                                widget.color.withValues(alpha: 0.08),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: widget.color.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Icon(
                            widget.icon,
                            color: widget.color,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (widget.onTap != null)
                          Icon(
                            Icons.arrow_outward_rounded,
                            size: 16,
                            color: _hovered
                                ? widget.color
                                : colors.onSurfaceVariant.withValues(
                                    alpha: 0.5,
                                  ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  widget.value,
                                  style: const TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.7,
                                    height: 1.05,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              if (widget.trendLabel != null ||
                                  widget.subtitle != null) ...[
                                const SizedBox(height: 7),
                                if (widget.trendLabel != null)
                                  AdminBadgePill(
                                    label: widget.trendLabel!,
                                    color: widget.trendPositive == null
                                        ? widget.color
                                        : widget.trendPositive!
                                        ? AppColors.success
                                        : AdminUi.coral,
                                    icon: widget.trendPositive == null
                                        ? null
                                        : widget.trendPositive!
                                        ? Icons.trending_up_rounded
                                        : Icons.trending_down_rounded,
                                  )
                                else if (widget.subtitle != null)
                                  Text(
                                    widget.subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colors.onSurfaceVariant,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                        if (widget.sparkline.length >= 2) ...[
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 72,
                            height: 36,
                            child: CustomPaint(
                              painter: _MiniSparklinePainter(
                                values: widget.sparkline,
                                color: widget.color,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniSparklinePainter extends CustomPainter {
  const _MiniSparklinePainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final minVal = values.reduce(math.min);
    final maxVal = values.reduce(math.max);
    final span = (maxVal - minVal).abs();

    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final normalized = span == 0 ? 0.5 : (values[i] - minVal) / span;
      final y = size.height - 4 - normalized * (size.height - 8);
      points.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          colors: [
            color.withValues(alpha: 0.28),
            color.withValues(alpha: 0.0),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.drawCircle(points.last, 3.2, Paint()..color = color);
    canvas.drawCircle(
      points.last,
      6.0,
      Paint()..color = color.withValues(alpha: 0.22),
    );
  }

  @override
  bool shouldRepaint(covariant _MiniSparklinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

class AdminEmptyState extends StatelessWidget {
  const AdminEmptyState({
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

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: AdminSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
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
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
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
        ),
      ),
    );
  }
}

class AdminLoadingSkeleton extends StatefulWidget {
  const AdminLoadingSkeleton({super.key});

  @override
  State<AdminLoadingSkeleton> createState() => _AdminLoadingSkeletonState();
}

class _AdminLoadingSkeletonState extends State<AdminLoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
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
        final shimmerColor = Color.lerp(
          isDark
              ? colors.surfaceContainerLow
              : colors.surfaceContainerHighest.withValues(alpha: 0.5),
          isDark
              ? colors.surfaceContainerHigh
              : colors.surfaceContainerHighest.withValues(alpha: 0.9),
          _controller.value,
        )!;

        Widget box(double height) => Container(
          height: height,
          decoration: BoxDecoration(
            color: shimmerColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.3),
            ),
          ),
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            return ListView(
              padding: AdminUi.pagePadding(constraints.maxWidth),
              children: [
                AdminConstrained(
                  child: Column(
                    children: [
                      box(164),
                      const SizedBox(height: 18),
                      if (wide)
                        Row(
                          children: [
                            Expanded(child: box(122)),
                            const SizedBox(width: 14),
                            Expanded(child: box(122)),
                            const SizedBox(width: 14),
                            Expanded(child: box(122)),
                            const SizedBox(width: 14),
                            Expanded(child: box(122)),
                          ],
                        )
                      else ...[
                        box(112),
                        const SizedBox(height: 12),
                        box(112),
                      ],
                      const SizedBox(height: 20),
                      if (wide)
                        Row(
                          children: [
                            Expanded(flex: 7, child: box(340)),
                            const SizedBox(width: 16),
                            Expanded(flex: 5, child: box(340)),
                          ],
                        )
                      else
                        box(320),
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

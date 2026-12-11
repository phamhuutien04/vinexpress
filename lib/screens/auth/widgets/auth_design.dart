import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

/// Khung chung cho các màn hình đăng nhập / đăng ký / quên mật khẩu.
///
/// - Màn hình rộng (>= 1000px): panel thương hiệu gradient bên trái, thẻ
///   biểu mẫu nổi bên phải.
/// - Màn hình hẹp: header gradient có hoạ tiết, biểu mẫu trong tấm bo tròn
///   trượt lên phía trên header.
class AuthPageShell extends StatelessWidget {
  const AuthPageShell({
    super.key,
    required this.title,
    required this.subtitle,
    required this.form,
    this.showBackButton = false,
  });

  final String title;
  final String subtitle;
  final Widget form;
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: AppColors.brandInk,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 1000;
          if (!isWide) {
            return _MobileAuthLayout(
              title: title,
              subtitle: subtitle,
              form: form,
              showBackButton: showBackButton,
              availableHeight: constraints.maxHeight,
              compact: constraints.maxWidth < 360,
            );
          }

          return DecoratedBox(
            decoration: const BoxDecoration(gradient: AppColors.brandGradient),
            child: Stack(
              children: [
                const Positioned.fill(child: _BrandBackdrop()),
                SafeArea(
                  child: Row(
                    children: [
                      const Expanded(flex: 6, child: _AuthBrandPanel()),
                      Expanded(
                        flex: 5,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 32, 48, 32),
                          child: Center(
                            child: _FadeSlideIn(
                              child: Container(
                                width: double.infinity,
                                constraints: BoxConstraints(
                                  maxWidth: 540,
                                  maxHeight: constraints.maxHeight - 64,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surface,
                                  borderRadius: BorderRadius.circular(28),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.28,
                                      ),
                                      blurRadius: 60,
                                      offset: const Offset(0, 24),
                                    ),
                                  ],
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 44,
                                    vertical: 44,
                                  ),
                                  child: _FormContent(
                                    title: title,
                                    subtitle: subtitle,
                                    showBackButton: showBackButton,
                                    form: form,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ============================================================================
// MOBILE
// ============================================================================

class _MobileAuthLayout extends StatelessWidget {
  const _MobileAuthLayout({
    required this.title,
    required this.subtitle,
    required this.form,
    required this.showBackButton,
    required this.availableHeight,
    required this.compact,
  });

  final String title;
  final String subtitle;
  final Widget form;
  final bool showBackButton;
  final double availableHeight;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final topInset = MediaQuery.paddingOf(context).top;
    final horizontalPadding = compact ? 18.0 : 24.0;
    const overlap = 28.0;
    final headerHeight = topInset + (showBackButton ? 250.0 : 236.0);
    final minimumFormHeight = (availableHeight - headerHeight + overlap).clamp(
      0.0,
      double.infinity,
    );

    return ColoredBox(
      color: colors.surface,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ---------- Header gradient ----------
            Container(
              decoration: const BoxDecoration(
                gradient: AppColors.brandGradient,
              ),
              child: Stack(
                children: [
                  const Positioned.fill(child: _BrandBackdrop(dense: true)),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      topInset + 16,
                      horizontalPadding,
                      30 + overlap,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 600),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (showBackButton) ...[
                                  _GlassIconButton(
                                    icon: Icons.arrow_back_rounded,
                                    tooltip: 'Quay lại',
                                    onPressed: () =>
                                        Navigator.maybePop(context),
                                  ),
                                  const SizedBox(width: 12),
                                ],
                                const Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: AuthWordmark(
                                      onDark: true,
                                      compact: true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 34),
                            _FadeSlideIn(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.8,
                                      height: 1.15,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    subtitle,
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.72,
                                      ),
                                      fontSize: 15,
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ---------- Form sheet ----------
            Transform.translate(
              offset: const Offset(0, -overlap),
              child: Container(
                constraints: BoxConstraints(minHeight: minimumFormHeight),
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  32,
                  horizontalPadding,
                  32 + MediaQuery.paddingOf(context).bottom,
                ),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(30),
                  ),
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: _FadeSlideIn(
                      delay: const Duration(milliseconds: 80),
                      child: form,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// DESKTOP PIECES
// ============================================================================

class _FormContent extends StatelessWidget {
  const _FormContent({
    required this.title,
    required this.subtitle,
    required this.showBackButton,
    required this.form,
  });

  final String title;
  final String subtitle;
  final bool showBackButton;
  final Widget form;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showBackButton) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Quay lại'),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.onSurfaceVariant,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
          ),
          const SizedBox(height: 18),
        ],
        Text(
          title,
          style: theme.textTheme.displaySmall?.copyWith(
            fontSize: 30,
            letterSpacing: -0.9,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          subtitle,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 32),
        form,
      ],
    );
  }
}

class _AuthBrandPanel extends StatelessWidget {
  const _AuthBrandPanel();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(56, 44, 40, 40),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AuthWordmark(onDark: true),
        const Spacer(),
        const _Pill(
          icon: Icons.bolt_rounded,
          text: 'Nền tảng giao nhận thế hệ mới',
        ),
        const SizedBox(height: 22),
        RichText(
          text: const TextSpan(
            style: TextStyle(
              fontFamily: 'NotoSans',
              color: Colors.white,
              fontSize: 46,
              height: 1.1,
              letterSpacing: -1.6,
              fontWeight: FontWeight.w800,
            ),
            children: [
              TextSpan(text: 'Giao hàng rõ ràng,\n'),
              TextSpan(
                text: 'từng chặng an tâm.',
                style: TextStyle(color: AppColors.primaryLight),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Text(
            'Tạo đơn, theo dõi hành trình và quản lý thanh toán trong một '
            'ứng dụng duy nhất — dành cho khách hàng, tài xế và kho vận.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 16.5,
              height: 1.55,
            ),
          ),
        ),
        const SizedBox(height: 36),
        const Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            _FeatureCard(
              icon: Icons.route_rounded,
              title: 'Theo dõi realtime',
              text: 'Cập nhật từng chặng',
            ),
            _FeatureCard(
              icon: Icons.verified_user_rounded,
              title: 'Minh chứng rõ ràng',
              text: 'Ảnh & chữ ký giao nhận',
            ),
            _FeatureCard(
              icon: Icons.account_balance_wallet_rounded,
              title: 'Thanh toán nhanh',
              text: 'Ví & đối soát tự động',
            ),
          ],
        ),
        const Spacer(),
        Row(
          children: [
            Icon(
              Icons.shield_moon_outlined,
              size: 16,
              color: Colors.white.withValues(alpha: 0.5),
            ),
            const SizedBox(width: 8),
            Text(
              'Giao nhanh, an tâm mọi hành trình',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.5),
                fontSize: 13,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: 190,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: AppColors.primaryLight.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppColors.primaryLight, size: 20),
        ),
        const SizedBox(height: 14),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 14.5,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          text,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.6),
            fontSize: 12.5,
          ),
        ),
      ],
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.accent),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.88),
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

// ============================================================================
// SHARED DECORATION
// ============================================================================

/// Hoạ tiết nền: các vòng tròn phát sáng mờ và lưới chấm nhẹ.
class _BrandBackdrop extends StatelessWidget {
  const _BrandBackdrop({this.dense = false});

  final bool dense;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ClipRect(
      child: CustomPaint(painter: _BackdropPainter(dense: dense)),
    ),
  );
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter({required this.dense});

  final bool dense;

  @override
  void paint(Canvas canvas, Size size) {
    void glow(Offset center, double radius, Color color) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    glow(
      Offset(size.width * 0.92, size.height * (dense ? 0.05 : 0.1)),
      size.shortestSide * (dense ? 0.9 : 0.55),
      const Color(0xFF2DD4BF).withValues(alpha: 0.30),
    );
    glow(
      Offset(size.width * 0.05, size.height * 0.95),
      size.shortestSide * (dense ? 0.7 : 0.5),
      const Color(0xFF0891B2).withValues(alpha: 0.28),
    );

    // Vòng tròn đồng tâm mảnh, gợi hình "hành trình".
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.06);
    final ringCenter = Offset(size.width * 0.95, size.height * 0.02);
    for (var i = 1; i <= 5; i++) {
      canvas.drawCircle(ringCenter, i * (dense ? 46.0 : 90.0), ring);
    }

    // Lưới chấm.
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.05);
    const gap = 26.0;
    for (var x = gap / 2; x < size.width; x += gap) {
      for (var y = gap / 2; y < size.height; y += gap) {
        canvas.drawCircle(Offset(x, y), 1, dot);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BackdropPainter oldDelegate) =>
      oldDelegate.dense != dense;
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: 0.12),
      foregroundColor: Colors.white,
      side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
    ),
    icon: Icon(icon),
  );
}

/// Hiệu ứng xuất hiện nhẹ: mờ dần + trượt lên.
class _FadeSlideIn extends StatelessWidget {
  const _FadeSlideIn({required this.child, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final total = const Duration(milliseconds: 520) + delay;
    final start = delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 18),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

// ============================================================================
// PUBLIC COMPONENTS
// ============================================================================

class AuthWordmark extends StatelessWidget {
  const AuthWordmark({super.key, this.onDark = false, this.compact = false});

  final bool onDark;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 40.0 : 46.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2DD4BF), Color(0xFF0891B2)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(size * 0.32),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2DD4BF).withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Icon(
            Icons.local_shipping_rounded,
            color: Colors.white,
            size: size * 0.52,
          ),
        ),
        const SizedBox(width: 12),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Vin'),
              TextSpan(
                text: 'Express',
                style: TextStyle(
                  color: onDark
                      ? AppColors.primaryLight
                      : Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
          ),
          style: TextStyle(
            color: onDark
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
            fontSize: compact ? 22 : 25,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.7,
          ),
        ),
      ],
    );
  }
}

class AuthField extends StatelessWidget {
  const AuthField({
    super.key,
    required this.label,
    required this.controller,
    required this.icon,
    this.hint,
    this.keyboardType,
    this.textInputAction,
    this.validator,
    this.onFieldSubmitted,
    this.obscureText = false,
    this.suffixIcon,
    this.maxLines = 1,
    this.autofillHints,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final String? hint;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onFieldSubmitted;
  final bool obscureText;
  final Widget? suffixIcon;
  final int maxLines;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          validator: validator,
          onFieldSubmitted: onFieldSubmitted,
          obscureText: obscureText,
          maxLines: obscureText ? 1 : maxLines,
          autofillHints: autofillHints,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Icon(icon, size: 21),
            ),
            suffixIcon: suffixIcon,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 17,
            ),
          ),
        ),
      ],
    );
  }
}

class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon = Icons.arrow_forward_rounded,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final enabled = !loading && onPressed != null;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled || loading ? 1 : 0.55,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(14),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.35),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: double.infinity,
              height: 54,
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: loading
                      ? const SizedBox(
                          key: ValueKey('loading'),
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : Row(
                          key: const ValueKey('label'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              label,
                              maxLines: 1,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.1,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Icon(icon, size: 20, color: Colors.white),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthInfoStrip extends StatelessWidget {
  const AuthInfoStrip({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 17, color: colors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                text,
                style: TextStyle(color: colors.onSurfaceVariant, height: 1.4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

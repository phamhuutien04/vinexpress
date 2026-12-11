import 'package:flutter/material.dart';

/// Màn hình chờ khi ứng dụng đang khôi phục phiên đăng nhập.
class BrandSplash extends StatelessWidget {
  const BrandSplash({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/icons/vinexpress_logo.png',
              width: 112,
              height: 112,
              filterQuality: FilterQuality.medium,
            ),
            const SizedBox(height: 32),
            SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

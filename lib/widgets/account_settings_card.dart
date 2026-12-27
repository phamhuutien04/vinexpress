import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/constants/app_colors.dart';
import '../core/theme/theme_provider.dart';
import '../services/customer_auth_service.dart';

/// Ô cài đặt chuyển đổi giao diện Sáng / Tối dùng chung trong mục Tài khoản.
class AccountThemeSettingTile extends StatelessWidget {
  const AccountThemeSettingTile({super.key, this.padding});

  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDark =
        themeProvider.isDarkMode ||
        (themeProvider.isSystemMode &&
            Theme.of(context).brightness == Brightness.dark);
    final colors = Theme.of(context).colorScheme;

    return InkWell(
      onTap: () =>
          themeProvider.setThemeMode(isDark ? ThemeMode.light : ThemeMode.dark),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding:
            padding ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF00796B).withValues(alpha: .22)
                    : const Color(0xFFE0F7F4),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                color: isDark
                    ? const Color(0xFF00BFA5)
                    : const Color(0xFF005B4F),
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Giao diện tối',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isDark ? 'Đang dùng chế độ Tối' : 'Đang dùng chế độ Sáng',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: isDark,
              activeThumbColor: Colors.white,
              activeTrackColor: const Color(0xFF00796B),
              inactiveThumbColor: const Color(0xFF005B4F),
              inactiveTrackColor: const Color(0xFFE0F7F4),
              trackOutlineColor: WidgetStatePropertyAll(
                isDark ? const Color(0xFF00796B) : const Color(0xFFCBEAE5),
              ),
              onChanged: (value) => themeProvider.setThemeMode(
                value ? ThemeMode.dark : ThemeMode.light,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ô liên kết tài khoản Google dùng chung cho mọi vai trò trong mục Tài khoản.
class AccountGoogleLinkTile extends StatefulWidget {
  const AccountGoogleLinkTile({super.key, this.padding});

  final EdgeInsetsGeometry? padding;

  @override
  State<AccountGoogleLinkTile> createState() => _AccountGoogleLinkTileState();
}

class _AccountGoogleLinkTileState extends State<AccountGoogleLinkTile> {
  StreamSubscription<AuthState>? _authSubscription;
  bool _linkingGoogle = false;

  bool get _googleLinked =>
      Supabase.instance.client.auth.currentUser?.identities?.any(
        (identity) => identity.provider == 'google',
      ) ??
      false;

  @override
  void initState() {
    super.initState();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (_) {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _linkGoogle() async {
    if (_linkingGoogle || _googleLinked) return;
    setState(() => _linkingGoogle = true);
    try {
      final redirectTo = kIsWeb
          ? Uri.base.origin
          : 'vinexpress://login-callback';
      await CustomerAuthService().linkGoogleIdentity(redirectTo: redirectTo);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(
          content: Text('Hãy chọn tài khoản Gmail để hoàn tất liên kết.'),
        ),
      );
    } on CustomerAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _linkingGoogle = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final linked = _googleLinked;

    return InkWell(
      onTap: _linkingGoogle || linked ? null : _linkGoogle,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding:
            widget.padding ??
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: (linked ? AppColors.primary : const Color(0xFF2563EB))
                    .withValues(alpha: .12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                linked ? Icons.verified_rounded : Icons.link_rounded,
                color: linked ? AppColors.primary : const Color(0xFF2563EB),
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    linked ? 'Google đã liên kết' : 'Liên kết tài khoản Google',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    linked
                        ? 'Bạn có thể đăng nhập nhanh bằng Google'
                        : 'Liên kết Gmail để đăng nhập nhanh',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            if (_linkingGoogle)
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (linked)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Đã liên kết',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            else
              Icon(
                Icons.chevron_right_rounded,
                color: colors.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

/// Khối cài đặt Tài khoản chuẩn gồm Giao diện Sáng/Tối & Liên kết Google.
class AccountSettingsCard extends StatelessWidget {
  const AccountSettingsCard({
    super.key,
    this.title = 'Cài đặt tài khoản',
    this.showTheme = true,
    this.showGoogleLink = true,
  });

  final String? title;
  final bool showTheme;
  final bool showGoogleLink;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? const Color(0xFF1F3834) : const Color(0xFFCBEAE5);
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null && title!.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title!,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ],
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            children: [
              if (showTheme) const AccountThemeSettingTile(),
              if (showTheme && showGoogleLink)
                Divider(
                  height: 1,
                  indent: 70,
                  color: border.withValues(alpha: 0.7),
                ),
              if (showGoogleLink) const AccountGoogleLinkTile(),
            ],
          ),
        ),
      ],
    );
  }
}

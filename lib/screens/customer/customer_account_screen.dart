import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../core/theme/theme_provider.dart';
import '../../services/customer_auth_service.dart';
import '../auth/login_screen.dart';
import '../shared/support_chat_screen.dart';
import '../wallet/bank_account_screen.dart';
import 'widgets/customer_design.dart';

class CustomerAccountScreen extends StatefulWidget {
  const CustomerAccountScreen({super.key});

  @override
  State<CustomerAccountScreen> createState() => _CustomerAccountScreenState();
}

class _CustomerAccountScreenState extends State<CustomerAccountScreen> {
  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTint = Color(0xFFE0F7F4);
  static const _jadeTintSoft = Color(0xFFF2FAFA);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _inkPrimary = Color(0xFF0F2421);
  static const _inkSecondary = Color(0xFF4A6360);
  static const _dangerInk = Color(0xFFB91C1C);
  static const _dangerBorder = Color(0xFFFECACA);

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

  @override
  Widget build(BuildContext context) {
    final customer = CustomerAuthService.currentCustomer ?? const {};
    final name = '${customer['ho_ten'] ?? 'Khách hàng'}';
    final email = '${customer['email'] ?? ''}'.trim();
    final phone = '${customer['so_dien_thoai'] ?? ''}'.trim();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final themeProvider = context.watch<ThemeProvider>();
    final darkEnabled = themeProvider.isDarkMode;

    final pageBg = isDark ? const Color(0xFF0A1413) : _jadeTintSoft;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark
        ? const Color(0xFF1F3834)
        : _jadeBorder.withValues(alpha: .8);
    final inkPrimary = isDark ? const Color(0xFFF1FAF9) : _inkPrimary;
    final inkSecondary = isDark ? const Color(0xFF93B3AE) : _inkSecondary;
    final jadeText = isDark ? _jadeBright : _jadePrimary;
    final iconTileBg = isDark
        ? _jadePrimary.withValues(alpha: .2)
        : _jadeTint;
    final topPad = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: pageBg,
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Jade Header
                    Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [_jadeDeep, _jadePrimary, _jadeDeep],
                        ),
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(28),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(28),
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              top: -40,
                              right: -40,
                              child: IgnorePointer(
                                child: Container(
                                  width: 160,
                                  height: 160,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _jadeBright.withValues(alpha: .15),
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                16,
                                topPad + 16,
                                16,
                                62,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Tài khoản',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _jadeDeep.withValues(alpha: .9),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: .25,
                                        ),
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.verified_rounded,
                                          size: 15,
                                          color: _jadeBright,
                                        ),
                                        SizedBox(width: 5),
                                        Text(
                                          'Đã xác minh',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Floating Profile Card
                    Padding(
                      padding: EdgeInsets.fromLTRB(16, topPad + 66, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: cardBorder),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.35 : 0.08,
                              ),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: _jadePrimary,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Icon(
                                Icons.person_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.1,
                                      color: inkPrimary,
                                    ),
                                  ),
                                  if (phone.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      phone,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: inkSecondary,
                                      ),
                                    ),
                                  ],
                                  if (email.isNotEmpty) ...[
                                    const SizedBox(height: 1),
                                    Text(
                                      email,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: jadeText,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Tooltip(
                              message: 'Xem hồ sơ',
                              child: Material(
                                color: iconTileBg,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  onTap: () => _showProfile(context, customer),
                                  customBorder: const CircleBorder(),
                                  child: SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                      color: jadeText,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // Settings Sections
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Thông tin tài khoản',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.1,
                          color: inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: cardBorder),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            _JadeAccountRow(
                              icon: Icons.person_outline_rounded,
                              iconBg: iconTileBg,
                              iconColor: jadeText,
                              title: 'Thông tin cá nhân',
                              subtitle: 'Tên, số điện thoại và địa chỉ',
                              inkPrimary: inkPrimary,
                              inkSecondary: inkSecondary,
                              onTap: () => _showProfile(context, customer),
                            ),
                            _rowDivider(cardBorder),
                            _JadeAccountRow(
                              icon: Icons.account_balance_outlined,
                              iconBg: iconTileBg,
                              iconColor: jadeText,
                              title: 'Tài khoản ngân hàng',
                              subtitle: 'Nhận tiền khi rút ví',
                              inkPrimary: inkPrimary,
                              inkSecondary: inkSecondary,
                              onTap: () => showBankAccountSheet(context),
                            ),
                            _rowDivider(cardBorder),
                            _JadeAccountRow(
                              icon: Icons.lock_outline_rounded,
                              iconBg: iconTileBg,
                              iconColor: jadeText,
                              title: 'Bảo mật tài khoản',
                              subtitle: 'Mật khẩu và phiên đăng nhập',
                              inkPrimary: inkPrimary,
                              inkSecondary: inkSecondary,
                              onTap: () => _notAvailable(context),
                            ),
                            _rowDivider(cardBorder),
                            _JadeAccountRow(
                              icon: darkEnabled
                                  ? Icons.dark_mode_outlined
                                  : Icons.light_mode_outlined,
                              iconBg: iconTileBg,
                              iconColor: jadeText,
                              title: 'Giao diện tối',
                              subtitle: darkEnabled
                                  ? 'Đang dùng chế độ Tối'
                                  : 'Đang dùng chế độ Sáng',
                              inkPrimary: inkPrimary,
                              inkSecondary: inkSecondary,
                              onTap: () => themeProvider.toggleTheme(),
                              trailing: Switch.adaptive(
                                value: darkEnabled,
                                activeTrackColor: _jadePrimary,
                                onChanged: (_) => themeProvider.toggleTheme(),
                              ),
                            ),
                            _rowDivider(cardBorder),
                            _JadeAccountRow(
                              icon: Icons.link_rounded,
                              iconBg: iconTileBg,
                              iconColor: jadeText,
                              title: _googleLinked
                                  ? 'Google đã liên kết'
                                  : 'Liên kết tài khoản Google',
                              subtitle: _googleLinked
                                  ? 'Bạn có thể đăng nhập bằng Google'
                                  : 'Đăng nhập nhanh bằng Gmail của bạn',
                              inkPrimary: inkPrimary,
                              inkSecondary: inkSecondary,
                              onTap: _linkingGoogle || _googleLinked
                                  ? null
                                  : _linkGoogle,
                              trailing: _linkingGoogle
                                  ? const SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      _googleLinked
                                          ? Icons.verified_rounded
                                          : Icons.chevron_right_rounded,
                                      size: _googleLinked ? 22 : 20,
                                      color: _googleLinked
                                          ? jadeText
                                          : inkSecondary,
                                    ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      Text(
                        'Trợ giúp và pháp lý',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.1,
                          color: inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: cardBorder),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            _JadeAccountRow(
                              icon: Icons.headset_mic_outlined,
                              iconBg: iconTileBg,
                              iconColor: jadeText,
                              title: 'Trung tâm trợ giúp (CSKH)',
                              subtitle:
                                  'Nhắn tin trực tiếp với chăm sóc khách hàng',
                              inkPrimary: inkPrimary,
                              inkSecondary: inkSecondary,
                              onTap: () => Navigator.of(context).push(
                                PageRouteBuilder<void>(
                                  transitionDuration: const Duration(
                                    milliseconds: 220,
                                  ),
                                  reverseTransitionDuration: const Duration(
                                    milliseconds: 180,
                                  ),
                                  pageBuilder: (_, _, _) =>
                                      const SupportChatScreen(),
                                  transitionsBuilder:
                                      (_, animation, _, child) =>
                                          FadeTransition(
                                            opacity: CurvedAnimation(
                                              parent: animation,
                                              curve: Curves.easeOut,
                                            ),
                                            child: child,
                                          ),
                                ),
                              ),
                            ),
                            _rowDivider(cardBorder),
                            _JadeAccountRow(
                              icon: Icons.description_outlined,
                              iconBg: iconTileBg,
                              iconColor: jadeText,
                              title: 'Điều khoản sử dụng',
                              inkPrimary: inkPrimary,
                              inkSecondary: inkSecondary,
                              onTap: () => _notAvailable(context),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Đăng xuất (Isolated pill button)
                      OutlinedButton.icon(
                        onPressed: () => _logout(context),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: cardBg,
                          foregroundColor: isDark
                              ? const Color(0xFFFCA5A5)
                              : _dangerInk,
                          side: BorderSide(
                            color: isDark
                                ? AppColors.error.withValues(alpha: .45)
                                : _dangerBorder,
                          ),
                          minimumSize: const Size.fromHeight(48),
                          shape: const StadiumBorder(),
                        ),
                        icon: const Icon(Icons.logout_rounded, size: 20),
                        label: const Text(
                          'Đăng xuất',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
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
    );
  }

  Widget _rowDivider(Color borderColor) =>
      Divider(height: 1, color: borderColor.withValues(alpha: .7));

  void _showProfile(BuildContext context, Map<String, dynamic> customer) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            24 + MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Thông tin cá nhân',
                style: Theme.of(
                  sheetContext,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 18),
              CustomerPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    _ProfileInfo(label: 'Họ và tên', value: customer['ho_ten']),
                    _ProfileInfo(
                      label: 'Số điện thoại',
                      value: customer['so_dien_thoai'],
                    ),
                    _ProfileInfo(label: 'Email', value: customer['email']),
                    _ProfileInfo(label: 'Địa chỉ', value: customer['dia_chi']),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _notAvailable(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Tính năng này đang được hoàn thiện.')),
    );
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
        const SnackBar(
          content: Text('Hãy chọn Gmail để hoàn tất liên kết.'),
        ),
      );
    } on CustomerAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _linkingGoogle = false);
    }
  }

  Future<void> _logout(BuildContext context) async {
    await CustomerAuthService().logout();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }
}

class _JadeAccountRow extends StatelessWidget {
  const _JadeAccountRow({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.inkPrimary,
    required this.inkSecondary,
    this.subtitle,
    this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Color inkPrimary;
  final Color inkSecondary;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: inkPrimary,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: inkSecondary),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing ??
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: inkSecondary,
                ),
          ],
        ),
      ),
    );
  }
}

class _ProfileInfo extends StatelessWidget {
  const _ProfileInfo({required this.label, required this.value});

  final String label;
  final dynamic value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 108,
          child: Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            '${value ?? 'Chưa cập nhật'}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

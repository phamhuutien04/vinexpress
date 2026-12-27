import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../services/customer_auth_service.dart';
import '../../widgets/vinexpress_logo.dart';
import '../admin/admin_home_screen.dart';
import '../admin/admin_authenticator_settings_screen.dart';
import '../customer/customer_home_screen.dart';
import '../employee/delivery_home_screen.dart';
import '../employee/employee_home_screen.dart';
import '../employee/last_mile_staff_screen.dart';
import '../transport/transport_driver_home_screen.dart';
import '../warehouse/warehouse_manager_home_screen.dart';
import '../shared/incoming_call_listener.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = CustomerAuthService();
  bool _obscurePassword = false;
  bool _isLoading = false;
  StreamSubscription<AuthState>? _authSubscription;
  bool _handlingGoogleResult = false;
  bool _googleFlowStarted = false;

  @override
  void initState() {
    super.initState();
    try {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange
          .listen((state) {
            if (_googleFlowStarted &&
                state.event == AuthChangeEvent.signedIn &&
                state.session != null) {
              _completeGoogleSignIn();
            }
          });
    } catch (_) {
      // Bỏ qua trong môi trường Widget Test độc lập chưa khởi tạo Supabase.
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      final result = await _authService.login(
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      _openHome(result);
    } on CustomerAuthException catch (error) {
      if (!mounted) return;
      if (error.isLocked) {
        _showLockedDialog(error.message);
      } else {
        _showError(error.message);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openHome(LoginResult result) {
    Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) {
            if (result.type == AccountType.customer) {
              return const IncomingCallListener(child: CustomerHomeScreen());
            }
            final role = result.profile['vai_tro'] as String?;
            if (role == 'ADMIN') {
              return const AdminMfaGate(
                forceChallenge: true,
                child: AdminHomeScreen(),
              );
            }
            if (role == 'SHIPPER') {
              return const IncomingCallListener(child: DeliveryHomeScreen());
            }
            if (role == 'NHAN_VIEN_LAY_HANG' || role == 'NHAN_VIEN_GIAO_HANG') {
              return const IncomingCallListener(child: LastMileStaffScreen());
            }
            if (role == 'VAN_CHUYEN') {
              return const TransportDriverHomeScreen();
            }
            if (role == 'QUAN_LY_KHO') {
              return const WarehouseManagerHomeScreen();
            }
            return const EmployeeHomeScreen();
          },
        ),
    );
  }

  Future<void> _signInWithGoogle() async {
    if (_isLoading) return;
    _googleFlowStarted = true;
    setState(() => _isLoading = true);
    try {
      final redirectTo = kIsWeb
          ? Uri.base.origin
          : 'vinexpress://login-callback';
      await _authService.signInWithGoogle(redirectTo: redirectTo);
    } on CustomerAuthException catch (error) {
      _googleFlowStarted = false;
      if (mounted) _showError(error.message);
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _completeGoogleSignIn() async {
    if (_handlingGoogleResult || !mounted) return;
    _handlingGoogleResult = true;
    if (!_isLoading) setState(() => _isLoading = true);
    try {
      final result = await _authService.restoreSession(rethrowAuthErrors: true);
      if (!mounted || result == null) {
        throw const CustomerAuthException(
          'Không thể hoàn tất đăng nhập Google. Vui lòng thử lại.',
        );
      }
      _openHome(result);
    } on CustomerAuthException catch (error) {
      if (!mounted) return;
      if (error.isLocked) {
        _showLockedDialog(error.message);
      } else {
        _showError(error.message);
      }
    } finally {
      _handlingGoogleResult = false;
      _googleFlowStarted = false;
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      AppSnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  void _showLockedDialog(String message) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.lock_person_rounded,
            color: AppColors.error,
            size: 28,
          ),
        ),
        title: const Text(
          'Tài khoản đã bị khóa',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(height: 1.45),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
            ),
            child: const Text(
              'Đã hiểu',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _surfaceSubtle = Color(0xFFF5F9F9);
  static const _inkPrimary = Color(0xFF0F2421);
  static const _inkSecondary = Color(0xFF4A6360);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF0A1413) : _surfaceSubtle;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final inputBg = isDark ? const Color(0xFF172926) : _surfaceSubtle;
    final inkPrimary = isDark ? const Color(0xFFF1FAF9) : _inkPrimary;
    final inkSecondary = isDark ? const Color(0xFF93B3AE) : _inkSecondary;
    final jadeText = isDark ? _jadeBright : _jadeDeep;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;
        if (isDesktop) {
          return Scaffold(
            backgroundColor: pageBg,
            body: Row(
              children: [
                // Left Brand & Delivery Showcase Panel
                Expanded(
                  child: _WebShowcasePanel(),
                ),
                // Right Login Form Panel
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 36,
                        vertical: 32,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Container(
                          padding: const EdgeInsets.all(32),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: cardBorder),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.3 : 0.05,
                                ),
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Đăng nhập tài khoản',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                  color: inkPrimary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Nhập email và mật khẩu để truy cập bảng điều khiển đơn hàng.',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: inkSecondary,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 24),
                              _buildLoginForm(
                                cardBg: cardBg,
                                cardBorder: cardBorder,
                                inputBg: inputBg,
                                inkPrimary: inkPrimary,
                                inkSecondary: inkSecondary,
                                jadeText: jadeText,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        // Mobile Layout: Top Jade Hero + Bottom Rounded White Sheet
        final topPad = MediaQuery.paddingOf(context).top;
        return Scaffold(
          backgroundColor: _jadeDeep,
          body: LayoutBuilder(
            builder: (context, mobileBox) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: mobileBox.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top Jade Brand Hero
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [_jadeDeep, _jadePrimary, _jadeDeep],
                          ),
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              right: -40,
                              top: -40,
                              child: IgnorePointer(
                                child: Container(
                                  width: 176,
                                  height: 176,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _jadeBright.withValues(alpha: .15),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 160,
                              bottom: -64,
                              child: IgnorePointer(
                                child: Container(
                                  width: 144,
                                  height: 144,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: .06),
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                24,
                                topPad + 28,
                                24,
                                32,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      VinExpressLogo(size: 44, shadow: true),
                                      SizedBox(width: 12),
                                      Text(
                                        'VinExpress',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 21,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 24),
                                  const Text(
                                    'Chào mừng trở lại',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Đăng nhập để tiếp tục quản lý hành trình giao hàng của bạn.',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: .92,
                                      ),
                                      fontSize: 14,
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Bottom Rounded Form Sheet
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(28),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: _jadeDeep.withValues(alpha: .16),
                                blurRadius: 24,
                                offset: const Offset(0, -8),
                              ),
                            ],
                          ),
                          child: SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                28,
                                24,
                                24,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildLoginForm(
                                    cardBg: cardBg,
                                    cardBorder: cardBorder,
                                    inputBg: inputBg,
                                    inkPrimary: inkPrimary,
                                    inkSecondary: inkSecondary,
                                    jadeText: jadeText,
                                  ),
                                  const Spacer(),
                                  const SizedBox(height: 24),
                                  Text(
                                    'VinExpress • Giao hàng xanh nhanh chóng',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: inkSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLoginForm({
    required Color cardBg,
    required Color cardBorder,
    required Color inputBg,
    required Color inkPrimary,
    required Color inkSecondary,
    required Color jadeText,
  }) {
    InputDecoration fieldDecoration({
      required String hint,
      required IconData icon,
      Widget? suffixIcon,
    }) => InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontSize: 14, color: inkSecondary),
      prefixIcon: Icon(icon, size: 20, color: jadeText),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: inputBg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _jadePrimary, width: 1.6),
      ),
    );

    return AutofillGroup(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Email',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: inkPrimary,
              ),
            ),
            const SizedBox(height: 7),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              style: TextStyle(fontSize: 14, color: inkPrimary),
              decoration: fieldDecoration(
                hint: 'tenban@email.com',
                icon: Icons.mail_outline_rounded,
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                  return 'Email không hợp lệ';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            Text(
              'Mật khẩu',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: inkPrimary,
              ),
            ),
            const SizedBox(height: 7),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _login(),
              style: TextStyle(fontSize: 14, color: inkPrimary),
              decoration: fieldDecoration(
                hint: 'Nhập mật khẩu',
                icon: Icons.lock_outline_rounded,
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                    color: inkSecondary,
                  ),
                ),
              ),
              validator: (value) {
                if (value == null || value.length < 6) {
                  return 'Mật khẩu phải có ít nhất 6 ký tự';
                }
                return null;
              },
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _isLoading ? null : _login,
              style: FilledButton.styleFrom(
                backgroundColor: _jadePrimary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
              ),
              child: _isLoading
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Đăng nhập',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: Divider(color: cardBorder)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'hoặc',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: inkSecondary,
                    ),
                  ),
                ),
                Expanded(child: Divider(color: cardBorder)),
              ],
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _isLoading ? null : _signInWithGoogle,
              icon: const _GoogleMark(),
              label: const Text('Tiếp tục với Google'),
              style: OutlinedButton.styleFrom(
                backgroundColor: cardBg,
                foregroundColor: jadeText,
                side: const BorderSide(color: _jadePrimary),
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Lần đầu dùng Google sẽ tạo tài khoản khách hàng.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: inkSecondary,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WebShowcasePanel extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: _LoginScreenState._jadeDeep,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: 0.35,
            child: Image.asset(
              'assets/customer/hero_courier.jpg',
              fit: BoxFit.cover,
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  _LoginScreenState._jadeDeep,
                  _LoginScreenState._jadeDeep.withValues(alpha: .86),
                  _LoginScreenState._jadePrimary.withValues(alpha: .80),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(44),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Brand Logo
                const Row(
                  children: [
                    VinExpressLogo(size: 48, shadow: true),
                    SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'VinExpress',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            height: 1.05,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Giao hàng xanh & thông minh',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // Center Hero Copy & 3 Highlights
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _LoginScreenState._jadeDeep.withValues(
                            alpha: .9,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .25),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 8,
                              height: 8,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: _LoginScreenState._jadeBright,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            SizedBox(width: 7),
                            Text(
                              'Nền tảng quản lý vận đơn trực tuyến',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Chào mừng trở lại với VinExpress',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          height: 1.18,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Đăng nhập để tiếp tục quản lý hành trình giao hàng của bạn, theo dõi tài xế trực tiếp và thanh toán nhanh qua Ví VinExpress.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .92),
                          fontSize: 15,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: 28),
                      const Row(
                        children: [
                          Expanded(
                            child: _ShowcaseFeatureCard(
                              icon: Icons.bolt_rounded,
                              title: 'Giao Siêu Tốc',
                              subtitle: 'Nhận đơn trong 30 phút',
                            ),
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: _ShowcaseFeatureCard(
                              icon: Icons.location_on_rounded,
                              title: 'Theo dõi 24/7',
                              subtitle: 'Định vị hành trình thực',
                            ),
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: _ShowcaseFeatureCard(
                              icon: Icons.account_balance_wallet_rounded,
                              title: 'Ví & Voucher',
                              subtitle: 'Ưu đãi tự động áp dụng',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Footer
                Container(
                  padding: const EdgeInsets.only(top: 18),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: Colors.white.withValues(alpha: .16),
                      ),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Hotline hỗ trợ: 1900 6868',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                      Text(
                        '© 2026 VinExpress',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShowcaseFeatureCard extends StatelessWidget {
  const _ShowcaseFeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _LoginScreenState._jadeDeep.withValues(alpha: .9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: .2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: _LoginScreenState._jadeBright),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .88),
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 20,
    height: 20,
    child: CustomPaint(painter: _GoogleLogoPainter()),
  );
}

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.215;
    final radius = (s - stroke) / 2;
    final center = Offset(s / 2, s / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);

    Paint arcPaint(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = true;

    // Red top arc (-145° to -38°)
    canvas.drawArc(
      rect,
      -145 * math.pi / 180,
      107 * math.pi / 180,
      false,
      arcPaint(const Color(0xFFEA4335)),
    );
    // Yellow left arc (145° to 215°)
    canvas.drawArc(
      rect,
      145 * math.pi / 180,
      70 * math.pi / 180,
      false,
      arcPaint(const Color(0xFFFBBC05)),
    );
    // Green bottom arc (40° to 147°)
    canvas.drawArc(
      rect,
      40 * math.pi / 180,
      107 * math.pi / 180,
      false,
      arcPaint(const Color(0xFF34A853)),
    );
    // Blue right-bottom arc (-5° to 42°)
    canvas.drawArc(
      rect,
      -5 * math.pi / 180,
      47 * math.pi / 180,
      false,
      arcPaint(const Color(0xFF4285F4)),
    );

    // Blue horizontal crossbar of the "G"
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final barHeight = stroke * 0.96;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          center.dx - s * 0.02,
          center.dy - barHeight / 2,
          radius + stroke / 2 + s * 0.02,
          barHeight,
        ),
        Radius.circular(barHeight * 0.14),
      ),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

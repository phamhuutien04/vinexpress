import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../services/customer_auth_service.dart';
import '../admin/admin_home_screen.dart';
import '../admin/admin_authenticator_settings_screen.dart';
import '../customer/customer_home_screen.dart';
import '../employee/delivery_home_screen.dart';
import '../employee/employee_home_screen.dart';
import '../employee/last_mile_staff_screen.dart';
import '../transport/transport_driver_home_screen.dart';
import '../warehouse/warehouse_manager_home_screen.dart';
import '../shared/incoming_call_listener.dart';
import 'widgets/auth_design.dart';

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
  bool _obscurePassword = true;
  bool _isLoading = false;
  StreamSubscription<AuthState>? _authSubscription;
  bool _handlingGoogleResult = false;
  bool _googleFlowStarted = false;

  @override
  void initState() {
    super.initState();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      state,
    ) {
      if (_googleFlowStarted &&
          state.event == AuthChangeEvent.signedIn &&
          state.session != null) {
        _completeGoogleSignIn();
      }
    });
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
            return const LastMileStaffScreen();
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
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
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

  @override
  Widget build(BuildContext context) {
    return AuthPageShell(
      title: 'Chào mừng trở lại',
      subtitle: 'Đăng nhập để tiếp tục quản lý hành trình giao hàng của bạn.',
      form: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthField(
                label: 'Email',
                hint: 'tenban@email.com',
                controller: _emailController,
                icon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: (value) {
                  final email = value?.trim() ?? '';
                  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                    return 'Email không hợp lệ';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 18),
              AuthField(
                label: 'Mật khẩu',
                hint: 'Nhập mật khẩu',
                controller: _passwordController,
                icon: Icons.lock_outline_rounded,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _login(),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
                validator: (value) {
                  if (value == null || value.length < 6) {
                    return 'Mật khẩu phải có ít nhất 6 ký tự';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 28),
              AuthPrimaryButton(
                label: 'Đăng nhập',
                loading: _isLoading,
                onPressed: _login,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'hoặc',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const Expanded(child: Divider()),
                ],
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: _isLoading ? null : _signInWithGoogle,
                icon: const _GoogleMark(),
                label: const Text('Tiếp tục với Google'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    width: 1.4,
                  ),
                  textStyle: const TextStyle(
                    fontFamily: 'NotoSans',
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Lần đầu dùng Google sẽ tạo tài khoản khách hàng.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 26,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0xFFE2E8F0)),
    ),
    child: ShaderMask(
      shaderCallback: (bounds) => const SweepGradient(
        colors: [
          Color(0xFFEA4335),
          Color(0xFFFBBC05),
          Color(0xFF34A853),
          Color(0xFF4285F4),
          Color(0xFFEA4335),
        ],
        stops: [0, 0.25, 0.5, 0.75, 1],
      ).createShader(bounds),
      child: const Text(
        'G',
        style: TextStyle(
          color: Colors.white,
          fontSize: 16,
          height: 1,
          fontWeight: FontWeight.w900,
        ),
      ),
    ),
  );
}

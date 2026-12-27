import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../services/customer_auth_service.dart';
import '../../services/password_change_attributes.dart';
import '../../widgets/account_settings_card.dart';
import '../../widgets/account_avatar.dart';
import '../../widgets/dots_loading_indicator.dart';
import 'widgets/admin_design.dart';
import 'widgets/admin_account_card.dart';
import 'widgets/admin_change_password_dialog.dart';
import 'widgets/admin_authenticator_enrollment_dialog.dart';

/// Protects the admin area after the first sign-in factor has completed.
class AdminMfaGate extends StatefulWidget {
  const AdminMfaGate({
    super.key,
    required this.child,
    this.forceChallenge = false,
  });

  final Widget child;
  /// Set after an explicit password login so every new admin login requires
  /// a fresh code, even if a browser happens to retain an AAL2 token briefly.
  final bool forceChallenge;

  @override
  State<AdminMfaGate> createState() => _AdminMfaGateState();
}

class _AdminMfaGateState extends State<AdminMfaGate> {
  bool _loading = true;
  String? _factorId;
  String? _error;
  bool _verifiedInThisGate = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = Supabase.instance.client;
      final factors = await client.auth.mfa.listFactors();
      final aal = client.auth.mfa.getAuthenticatorAssuranceLevel();
      final factor = factors.totp.isEmpty ? null : factors.totp.first;
      if (!mounted) return;
      setState(() {
        _factorId = factor == null ||
                (_verifiedInThisGate ||
                    (!widget.forceChallenge &&
                        aal.currentLevel == AuthenticatorAssuranceLevels.aal2))
            ? null
            : factor.id;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể kiểm tra bảo mật Authenticator.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: DotsLoadingIndicator()));
    }
    if (_error != null) {
      return _MfaErrorScreen(message: _error!, onRetry: _check);
    }
    if (_factorId != null) {
      return _MfaVerificationScreen(
        factorId: _factorId!,
        onVerified: () async {
          _verifiedInThisGate = true;
          await _check();
        },
      );
    }
    return widget.child;
  }
}

class AdminAuthenticatorSettingsScreen extends StatefulWidget {
  const AdminAuthenticatorSettingsScreen({super.key});

  @override
  State<AdminAuthenticatorSettingsScreen> createState() =>
      _AdminAuthenticatorSettingsScreenState();
}

class _AdminAuthenticatorSettingsScreenState
    extends State<AdminAuthenticatorSettingsScreen> {
  bool _loading = true;
  bool _busy = false;
  List<Factor> _factors = const [];
  String? _error;

  SupabaseClient get _client => Supabase.instance.client;
  Factor? get _verifiedFactor =>
      _factors.where((factor) => factor.status == FactorStatus.verified).firstOrNull;

  @override
  void initState() {
    super.initState();
    _loadFactors();
  }

  Future<void> _loadFactors({bool silent = false}) async {
    setState(() {
      if (!silent) _loading = true;
      _error = null;
    });
    try {
      final factors = await _client.auth.mfa.listFactors();
      if (!mounted) return;
      setState(() => _factors = factors.totp);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải trạng thái Authenticator.');
      }
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _startEnrollment() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final existing = await _client.auth.mfa.listFactors();
      for (final factor in existing.all.where((factor) =>
          factor.factorType == FactorType.totp && factor.status == FactorStatus.unverified)) {
        await _client.auth.mfa.unenroll(factor.id);
      }
      final result = await _client.auth.mfa.enroll(
        factorType: FactorType.totp, issuer: 'VinExpress',
        friendlyName: 'Authenticator quản trị',
      );
      final uri = result.totp?.uri;
      if (uri == null || uri.isEmpty) {
        throw const FormatException('Không tạo được mã QR Authenticator.');
      }
      if (!mounted) return;
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AdminAuthenticatorEnrollmentDialog(
          uri: uri,
          secret: result.totp?.secret,
          onVerify: (code) async {
            await _client.auth.mfa.challengeAndVerify(factorId: result.id, code: code);
          },
          onCancel: () async {
            final factors = await _client.auth.mfa.listFactors();
            final pending = factors.all.where((factor) => factor.id == result.id).firstOrNull;
            if (pending == null) return false;
            // Cancel only this unfinished setup. Never unenroll an enabled factor.
            if (pending.status == FactorStatus.verified) return true;
            await _client.auth.mfa.unenroll(result.id);
            return false;
          },
        ),
      );
      if (mounted) await _loadFactors(silent: true);
    } on AuthException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Không thể tạo mã Authenticator. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disable() async {
    final factor = _verifiedFactor;
    if (factor == null) return;
    final code = await _askCode(
      context,
      title: 'Tắt Authenticator',
      description: 'Nhập mã hiện trên ứng dụng Authenticator để xác nhận.',
      confirmLabel: 'Tắt bảo vệ',
    );
    if (code == null || !RegExp(r'^\d{6}$').hasMatch(code) || !mounted) return;
    setState(() => _busy = true);
    try {
      await _client.auth.mfa.challengeAndVerify(
        factorId: factor.id,
        code: code,
      );
      await _client.auth.mfa.unenroll(factor.id);
      if (!mounted) return;
      await _loadFactors();
      if (mounted) {
        AppNotice.show(context,
          AppSnackBar(content: Text('Đã tắt Authenticator.')),
        );
      }
    } on AuthException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Không thể tắt Authenticator. Kiểm tra lại mã xác thực.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    AppNotice.show(context,
      AppSnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: DotsLoadingIndicator());
    final factor = _verifiedFactor;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;
        final horizontalPadding = isDesktop ? 44.0 : 24.0;
        final authenticatorPanel = _SettingsPanel(
          icon: Icons.verified_user_rounded,
          title: 'Authenticator',
          description:
              'Dùng Google Authenticator, Microsoft Authenticator hoặc ứng dụng TOTP tương thích.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SecurityStatusCard(enabled: factor != null),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AppColors.error)),
              ],
              const SizedBox(height: 18),
              if (factor == null)
                FilledButton.icon(
                  onPressed: _busy ? null : _startEnrollment,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: DotsLoadingIndicator(size: 20),
                        )
                      : const Icon(Icons.shield_outlined),
                  label: const Text('Thiết lập Authenticator'),
                )
              else ...[
                Text(
                  'Thiết bị: ${factor.friendlyName ?? 'Authenticator'}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _disable,
                  icon: const Icon(Icons.shield_outlined),
                  label: const Text('Tắt Authenticator'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                  ),
                ),
              ],
            ],
          ),
        );
        final passwordPanel = _SettingsPanel(
          icon: Icons.password_rounded,
          title: 'Mật khẩu',
          description: 'Đổi mật khẩu đăng nhập của tài khoản quản trị.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Text(
                'Nên dùng mật khẩu riêng, đủ mạnh và không chia sẻ với người khác.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: _busy ? null : _showChangePassword,
                icon: const Icon(Icons.password_rounded),
                label: const Text('Đổi mật khẩu'),
              ),
            ],
          ),
        );
        return ListView(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            28,
            horizontalPadding,
            48,
          ),
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bảo mật quản trị',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Quản lý xác thực hai lớp và mật khẩu cho tài khoản quản trị.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: AdminAccountCard(
                      name: '${CustomerAuthService.currentEmployee?['ho_ten'] ?? ''}',
                      email: '${CustomerAuthService.currentEmployee?['email'] ?? _client.auth.currentUser?.email ?? ''}',
                      phone: '${CustomerAuthService.currentEmployee?['so_dien_thoai'] ?? ''}',
                      avatar: const AccountAvatar(size: 64),
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (isDesktop)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: authenticatorPanel),
                          const SizedBox(width: 22),
                          Expanded(child: passwordPanel),
                        ],
                      ),
                    )
                  else
                    Column(
                      children: [
                        authenticatorPanel,
                        const SizedBox(height: 18),
                        passwordPanel,
                      ],
                    ),
                  const SizedBox(height: 22),
                  const AccountSettingsCard(
                    title: 'Giao diện & Liên kết tài khoản',
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showChangePassword() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final changed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AdminChangePasswordDialog(onSubmit: (current, next) async {
          await _client.auth.updateUser(PasswordChangeAttributes(currentPassword: current, newPassword: next));
        }),
      );
      if (!mounted || changed != true) return;
      AppNotice.show(context,
        AppSnackBar(content: Text('Đã đổi mật khẩu quản trị.')),
      );
    } on AuthException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Không thể đổi mật khẩu. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({
    required this.icon,
    required this.title,
    required this.description,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) => AdminSurfaceCard(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            gradient: AdminUi.accentGradient,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.25),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white),
        ),
        const SizedBox(height: 18),
        Text(
          title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          description,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 22),
        child,
      ],
    ),
  );
}

class _SecurityStatusCard extends StatelessWidget {
  const _SecurityStatusCard({required this.enabled});
  final bool enabled;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: (enabled ? AppColors.success : AppColors.warning).withValues(alpha: .1),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: (enabled ? AppColors.success : AppColors.warning).withValues(alpha: .35),
      ),
    ),
    child: Row(
      children: [
        Icon(
          enabled ? Icons.verified_user_rounded : Icons.shield_outlined,
          color: enabled ? AppColors.success : AppColors.warning,
          size: 30,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            enabled
                ? 'Authenticator đang bật. Lần đăng nhập sau cần mã sáu số.'
                : 'Authenticator chưa được bật cho tài khoản admin này.',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}


class _MfaVerificationScreen extends StatelessWidget {
  const _MfaVerificationScreen({
    required this.factorId,
    required this.onVerified,
  });
  final String factorId;
  final Future<void> Function() onVerified;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _MfaCodeForm(factorId: factorId, onVerified: onVerified),
          ),
        ),
      ),
    ),
  );
}

class _MfaCodeForm extends StatefulWidget {
  const _MfaCodeForm({required this.factorId, required this.onVerified});
  final String factorId;
  final Future<void> Function() onVerified;

  @override
  State<_MfaCodeForm> createState() => _MfaCodeFormState();
}

class _MfaCodeFormState extends State<_MfaCodeForm> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.auth.mfa.challengeAndVerify(
        factorId: widget.factorId,
        code: _code.text.trim(),
      );
      await widget.onVerified();
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Mã không đúng hoặc đã hết hạn.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.security_rounded, size: 46, color: AppColors.primary),
      const SizedBox(height: 14),
      Text(
        'Xác thực quản trị',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 8),
      const Text(
        'Mở ứng dụng Authenticator và nhập mã sáu số để tiếp tục.',
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 18),
      TextField(
        controller: _code,
        autofocus: true,
        maxLength: 6,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(hintText: '000000', counterText: ''),
      ),
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(_error!, style: const TextStyle(color: AppColors.error)),
      ],
      const SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _busy || _code.text.trim().length != 6 ? null : _verify,
          child: _busy
              ? const SizedBox.square(
                  dimension: 22,
                  child: DotsLoadingIndicator(size: 22, color: Colors.white),
                )
              : const Text('Xác thực'),
        ),
      ),
    ],
  );
}

class _MfaErrorScreen extends StatelessWidget {
  const _MfaErrorScreen({required this.message, required this.onRetry});
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 44, color: AppColors.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<String?> _askCode(
  BuildContext context, {
  required String title,
  required String description,
  required String confirmLabel,
}) async {
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(description),
          const SizedBox(height: 14),
          TextField(
            controller: controller,
            autofocus: true,
            maxLength: 6,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(hintText: '000000', counterText: ''),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}


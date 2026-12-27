import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../widgets/account_settings_card.dart';
import '../../widgets/account_avatar.dart';
import '../../widgets/dots_loading_indicator.dart';
import 'widgets/admin_design.dart';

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
  String? _pendingFactorId;
  String? _pendingUri;
  String? _pendingSecret;
  String? _error;

  SupabaseClient get _client => Supabase.instance.client;
  Factor? get _verifiedFactor =>
      _factors.where((factor) => factor.status == FactorStatus.verified).firstOrNull;

  @override
  void initState() {
    super.initState();
    _loadFactors();
  }

  Future<void> _loadFactors() async {
    setState(() {
      _loading = true;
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
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _startEnrollment() async {
    setState(() => _busy = true);
    try {
      // A QR setup that was closed before its six-digit code was confirmed is
      // left as an unverified factor by Supabase. Remove it before creating a
      // fresh QR, otherwise Supabase rejects the duplicate friendly name.
      final existing = await _client.auth.mfa.listFactors();
      final unfinished = existing.all.where(
        (factor) =>
            factor.factorType == FactorType.totp &&
            factor.status == FactorStatus.unverified,
      );
      for (final factor in unfinished) {
        await _client.auth.mfa.unenroll(factor.id);
      }
      final result = await _client.auth.mfa.enroll(
        factorType: FactorType.totp,
        issuer: 'VinExpress',
        friendlyName: 'Authenticator quản trị',
      );
      final uri = result.totp?.uri;
      if (uri == null || uri.isEmpty) {
        throw const FormatException('Không tạo được mã QR Authenticator.');
      }
      final rawSecret = result.totp?.secret;
      final parsedSecret = Uri.tryParse(uri)?.queryParameters['secret'];
      final secret = (rawSecret != null && rawSecret.isNotEmpty)
          ? rawSecret
          : parsedSecret;
      if (!mounted) return;
      setState(() {
        _pendingFactorId = result.id;
        _pendingUri = uri;
        _pendingSecret = secret;
      });
    } on AuthException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Không thể tạo mã Authenticator. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyEnrollment(String code) async {
    final factorId = _pendingFactorId;
    if (factorId == null) return;
    setState(() => _busy = true);
    try {
      await _client.auth.mfa.challengeAndVerify(
        factorId: factorId,
        code: code,
      );
      if (!mounted) return;
      setState(() {
        _pendingFactorId = null;
        _pendingUri = null;
        _pendingSecret = null;
      });
      await _loadFactors();
    } on AuthException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Mã xác thực không đúng hoặc đã hết hạn.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelEnrollment() async {
    final factorId = _pendingFactorId;
    if (factorId == null) return;
    final code = await _askCode(
      context,
      title: 'Hủy thiết lập Authenticator',
      description:
          'Nhập mã 6 số từ ứng dụng Authenticator / 2fa.live để xác nhận hủy thiết lập.',
      confirmLabel: 'Xác nhận hủy',
    );
    if (code == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _client.auth.mfa.challengeAndVerify(
        factorId: factorId,
        code: code,
      );
      await _client.auth.mfa.unenroll(factorId);
      if (!mounted) return;
      setState(() {
        _pendingFactorId = null;
        _pendingUri = null;
        _pendingSecret = null;
      });
      await _loadFactors();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(content: Text('Đã hủy thiết lập Authenticator.')),
        );
      }
    } on AuthException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Mã xác thực không đúng hoặc đã hết hạn.');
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
    if (code == null || !mounted) return;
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
        ScaffoldMessenger.of(context).showSnackBar(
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
    ScaffoldMessenger.of(context).showSnackBar(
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
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Row(children: [
                      AccountAvatar(size: 64),
                      SizedBox(width: 16),
                      Expanded(child: Text('Bấm vào ảnh để đổi ảnh đại diện quản trị')),
                    ]),
                  ),
                  const SizedBox(height: 28),
                  if (_pendingUri != null)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: _EnrollmentCard(
                        uri: _pendingUri!,
                        secret: _pendingSecret,
                        busy: _busy,
                        onVerify: _verifyEnrollment,
                        onCancel: _cancelEnrollment,
                      ),
                    )
                  else if (isDesktop)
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
    final newPassword = await _askNewPassword(context);
    if (newPassword == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _client.auth.updateUser(UserAttributes(password: newPassword));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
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

class _EnrollmentCard extends StatefulWidget {
  const _EnrollmentCard({
    required this.uri,
    required this.busy,
    required this.onVerify,
    this.secret,
    this.onCancel,
  });
  final String uri;
  final String? secret;
  final bool busy;
  final ValueChanged<String> onVerify;
  final VoidCallback? onCancel;

  @override
  State<_EnrollmentCard> createState() => _EnrollmentCardState();
}

class _EnrollmentCardState extends State<_EnrollmentCard> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _copySecret(String secret) async {
    await Clipboard.setData(ClipboardData(text: secret));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      AppSnackBar(
        content: Text('Đã sao chép mã khóa 2FA (có thể dán vào 2fa.live).'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final secret = (widget.secret?.trim().isNotEmpty ?? false)
        ? widget.secret!.trim()
        : (Uri.tryParse(widget.uri)?.queryParameters['secret'] ?? '');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '1. Quét mã QR hoặc lấy mã khóa 2FA',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'Mở Google Authenticator / Microsoft Authenticator để quét QR, hoặc sao chép mã khóa bên dưới để lấy mã qua 2fa.live.',
            ),
            const SizedBox(height: 18),
            Center(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: .5),
                  ),
                ),
                padding: const EdgeInsets.all(12),
                child: QrImageView(data: widget.uri, size: 220),
              ),
            ),
            if (secret.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: .55),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: .35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mã khóa bí mật (nhập tay / 2fa.live)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            secret,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonalIcon(
                          onPressed: () => _copySecret(secret),
                          icon: const Icon(Icons.copy_rounded, size: 17),
                          label: const Text('Sao chép'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            const Text(
              '2. Nhập mã gồm 6 số',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: '000000',
                counterText: '',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: widget.busy || _code.text.trim().length != 6
                  ? null
                  : () => widget.onVerify(_code.text.trim()),
              child: widget.busy
                  ? const SizedBox.square(
                      dimension: 22,
                      child: DotsLoadingIndicator(
                        size: 22,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Xác nhận và bật bảo vệ'),
            ),
            if (widget.onCancel != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: widget.busy ? null : widget.onCancel,
                child: const Text('Hủy thiết lập'),
              ),
            ],
          ],
        ),
      ),
    );
  }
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

Future<String?> _askNewPassword(BuildContext context) async {
  final password = TextEditingController();
  final confirm = TextEditingController();
  String? error;
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Đổi mật khẩu quản trị'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: password,
              obscureText: false,
              decoration: const InputDecoration(
                labelText: 'Mật khẩu mới',
                helperText: 'Ít nhất 6 ký tự',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirm,
              obscureText: false,
              decoration: const InputDecoration(labelText: 'Nhập lại mật khẩu mới'),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: AppColors.error)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              final value = password.text;
              if (value.length < 6) {
                setDialogState(() => error = 'Mật khẩu cần ít nhất 6 ký tự.');
                return;
              }
              if (value != confirm.text) {
                setDialogState(() => error = 'Mật khẩu xác nhận chưa khớp.');
                return;
              }
              Navigator.pop(dialogContext, value);
            },
            child: const Text('Lưu mật khẩu'),
          ),
        ],
      ),
    ),
  );
  password.dispose();
  confirm.dispose();
  return result;
}

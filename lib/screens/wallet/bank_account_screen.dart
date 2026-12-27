import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_colors.dart';
import '../../services/wallet_service.dart';
import '../../widgets/dots_loading_indicator.dart';

/// Mở bảng thông tin tài khoản ngân hàng dạng BottomSheet đồng bộ với "Thông tin cá nhân".
Future<void> showBankAccountSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _BankAccountSheet(),
  );
}

class _BankAccountSheet extends StatefulWidget {
  const _BankAccountSheet();

  @override
  State<_BankAccountSheet> createState() => _BankAccountSheetState();
}

class _BankAccountSheetState extends State<_BankAccountSheet> {
  final _service = WalletService();
  final _formKey = GlobalKey<FormState>();
  final _bank = TextEditingController();
  final _accountNumber = TextEditingController();
  final _accountHolder = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _linked = false;
  bool _editing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _bank.dispose();
    _accountNumber.dispose();
    _accountHolder.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final account = await _service.getLinkedBankAccount();
      if (!mounted) return;
      if (account != null) {
        _bank.text = '${account['ngan_hang'] ?? ''}';
        _accountNumber.text = '${account['so_tai_khoan'] ?? ''}';
        _accountHolder.text = '${account['chu_tai_khoan'] ?? ''}';
      }
      setState(() {
        _linked = account != null;
        _editing = account == null;
      });
    } on WalletServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _service.linkBankAccount(
        bankName: _bank.text.trim(),
        accountNumber: _accountNumber.text.trim(),
        accountHolder: _accountHolder.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _linked = true;
        _editing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(content: Text('Đã lưu tài khoản ngân hàng.')),
      );
    } on WalletServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Không được để trống' : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tài khoản ngân hàng',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_linked && !_loading)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_rounded,
                          size: 14,
                          color: AppColors.success,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Đã liên kết',
                          style: TextStyle(
                            color: AppColors.success,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: DotsLoadingIndicator()),
              )
            else if (!_editing && _linked) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: .75),
                  ),
                ),
                child: Column(
                  children: [
                    _BankInfoRow(label: 'Ngân hàng', value: _bank.text),
                    _BankInfoRow(
                      label: 'Số tài khoản',
                      value: _accountNumber.text,
                    ),
                    _BankInfoRow(
                      label: 'Chủ tài khoản',
                      value: _accountHolder.text,
                      isLast: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => setState(() => _editing = true),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.edit_outlined, size: 19),
                label: const Text('Cập nhật tài khoản ngân hàng'),
              ),
            ] else ...[
              if (!_linked) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: AppColors.warning,
                        size: 20,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Liên kết ngân hàng để nhận tiền khi rút ví.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (_error != null) ...[
                Text(_error!, style: const TextStyle(color: AppColors.error)),
                const SizedBox(height: 12),
              ],
              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _bank,
                      validator: _required,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Ngân hàng',
                        hintText: 'Ví dụ: MBBANK',
                        prefixIcon: Icon(Icons.account_balance_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _accountNumber,
                      validator: _required,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Số tài khoản',
                        prefixIcon: Icon(Icons.numbers_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _accountHolder,
                      validator: _required,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Tên chủ tài khoản',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        if (_linked) ...[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _saving
                                  ? null
                                  : () => setState(() => _editing = false),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                              child: const Text('Hủy'),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: _saving ? null : _save,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                            icon: _saving
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.save_outlined, size: 19),
                            label: Text(
                              _linked ? 'Lưu thay đổi' : 'Liên kết ngân hàng',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BankInfoRow extends StatelessWidget {
  const _BankInfoRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = value.trim().isEmpty ? 'Chưa cập nhật' : value.trim();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13.5),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  text,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!isLast)
          Divider(
            height: 1,
            color: colors.outlineVariant.withValues(alpha: .55),
          ),
      ],
    );
  }
}

class BankAccountScreen extends StatefulWidget {
  const BankAccountScreen({
    super.key,
    this.onOpenMenu,
    this.embedded = false,
  });

  final VoidCallback? onOpenMenu;
  final bool embedded;

  @override
  State<BankAccountScreen> createState() => _BankAccountScreenState();
}

class _BankAccountScreenState extends State<BankAccountScreen> {
  static const _quickBanks = ['MBBANK', 'Vietcombank', 'Techcombank', 'ACB'];
  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _surfaceSubtle = Color(0xFFF5F9F9);

  final _service = WalletService();
  final _formKey = GlobalKey<FormState>();
  final _bank = TextEditingController();
  final _accountNumber = TextEditingController();
  final _accountHolder = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _linked = false;
  bool _copied = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _bank.dispose();
    _accountNumber.dispose();
    _accountHolder.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final account = await _service.getLinkedBankAccount();
      if (!mounted) return;
      if (account != null) {
        _bank.text = '${account['ngan_hang'] ?? ''}';
        _accountNumber.text = '${account['so_tai_khoan'] ?? ''}';
        _accountHolder.text = '${account['chu_tai_khoan'] ?? ''}';
      }
      setState(() => _linked = account != null);
    } on WalletServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _service.linkBankAccount(
        bankName: _bank.text.trim(),
        accountNumber: _accountNumber.text.trim(),
        accountHolder: _accountHolder.text.trim(),
      );
      if (!mounted) return;
      setState(() => _linked = true);
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(
          content: Text(
            'Đã cập nhật liên kết ${_bank.text.trim()} (${_accountNumber.text.trim()}) thành công.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on WalletServiceException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copyAccountNumber() async {
    final text = _accountNumber.text.trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      AppSnackBar(
        content: Text('Đã sao chép số tài khoản'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 1),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  String? _required(String? value) {
    return value == null || value.trim().isEmpty ? 'Không được để trống' : null;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final body = _loading
        ? const Center(child: DotsLoadingIndicator())
        : SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _formChildren(context),
                  ),
                ),
              ),
            ),
          );

    if (widget.embedded) return body;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A1413) : _surfaceSubtle,
      appBar: AppBar(
        title: const Text(
          'Tài khoản ngân hàng',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        automaticallyImplyLeading: widget.onOpenMenu == null,
        leading: widget.onOpenMenu == null
            ? null
            : IconButton(
                tooltip: 'Mở menu',
                icon: const Icon(Icons.menu_rounded),
                onPressed: widget.onOpenMenu,
              ),
      ),
      body: body,
    );
  }

  InputDecoration _inputDecoration({
    required BuildContext context,
    required IconData icon,
    required String hint,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final fill = isDark ? const Color(0xFF172926) : _surfaceSubtle;
    final iconColor = isDark ? _jadeBright : _jadeDeep;

    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: fill,
      prefixIcon: Icon(icon, size: 20, color: iconColor),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _jadePrimary, width: 1.6),
      ),
    );
  }

  List<Widget> _formChildren(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final border = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final subtleBg = isDark ? const Color(0xFF172926) : _surfaceSubtle;
    final accentText = isDark ? _jadeBright : _jadeDeep;

    final bankDisplay = _bank.text.trim().isEmpty
        ? 'CHƯA LIÊN KẾT'
        : _bank.text.trim().toUpperCase();
    final accDisplay = _accountNumber.text.trim().isEmpty
        ? '••••••••••'
        : _accountNumber.text.trim();
    final holderDisplay = _accountHolder.text.trim().isEmpty
        ? 'CHƯA CẬP NHẬT'
        : _accountHolder.text.trim().toUpperCase();

    return [
      // Virtual Linked Bank Card
      Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_jadeDeep, _jadePrimary, _jadeDeep],
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: _jadePrimary.withValues(alpha: 0.24),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            children: [
              Positioned(
                right: -36,
                top: -36,
                child: IgnorePointer(
                  child: Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _jadeBright.withValues(alpha: 0.16),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 90,
                bottom: -52,
                child: IgnorePointer(
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: _jadeDeep.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                            ),
                          ),
                          child: const Icon(
                            Icons.account_balance_rounded,
                            color: _jadeBright,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            bankDisplay,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _jadeDeep.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _linked
                                    ? Icons.verified_rounded
                                    : Icons.info_outline_rounded,
                                size: 13.5,
                                color: _linked
                                    ? _jadeBright
                                    : const Color(0xFFFDE68A),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _linked ? 'Đã liên kết ví' : 'Chưa liên kết',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SỐ TÀI KHOẢN NHẬN TIỀN',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.86),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.7,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                accDisplay,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontFamily: 'monospace',
                                  fontSize: 23,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_accountNumber.text.trim().isNotEmpty)
                          Material(
                            color: _jadeDeep.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              onTap: _copyAccountNumber,
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: Icon(
                                  _copied
                                      ? Icons.check_rounded
                                      : Icons.content_copy_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.only(top: 12),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Chủ tài khoản',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.82),
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  holderDisplay,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _jadeDeep.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.2),
                              ),
                            ),
                            child: const Text(
                              'Rút tiền 24/7',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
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
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),

      // Linked Status Banner
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _linked
              ? (isDark
                    ? const Color(0xFF14532D).withValues(alpha: 0.4)
                    : const Color(0xFFDCFCE7))
              : AppColors.warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _linked
                ? (isDark ? const Color(0xFF166534) : const Color(0xFFBBF7D0))
                : AppColors.warning.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF111F1D) : Colors.white,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                _linked
                    ? Icons.check_circle_rounded
                    : Icons.info_outline_rounded,
                size: 19,
                color: _linked
                    ? (isDark
                          ? const Color(0xFF86EFAC)
                          : const Color(0xFF166534))
                    : AppColors.warning,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _linked
                        ? 'Tài khoản đã được liên kết với ví.'
                        : 'Liên kết ngân hàng trước khi rút tiền.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: _linked
                          ? (isDark
                                ? const Color(0xFF86EFAC)
                                : const Color(0xFF166534))
                          : AppColors.warning,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _linked
                        ? 'Thu nhập giao hàng sẽ tự động đối soát về tài khoản này.'
                        : 'Thông tin chính chủ giúp duyệt rút tiền nhanh chóng hơn.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: _linked
                          ? (isDark
                                ? const Color(0xFFBBF7D0)
                                : const Color(0xFF166534))
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: const TextStyle(color: AppColors.error)),
      ],
      const SizedBox(height: 14),

      // Update Bank Link Form Card
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Thông tin tài khoản liên kết',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
                Text(
                  'Chính chủ',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accentText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _quickBanks.map((bank) {
                final selected =
                    _bank.text.trim().toLowerCase() == bank.toLowerCase();
                return Material(
                  color: selected ? _jadePrimary : subtleBg,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: () => setState(() => _bank.text = bank),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? _jadePrimary : border,
                        ),
                      ),
                      child: Text(
                        bank,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : colors.onSurface,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Text(
              'Ngân hàng',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _bank,
              validator: _required,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              decoration: _inputDecoration(
                context: context,
                icon: Icons.account_balance_outlined,
                hint: 'Ví dụ: MBBANK',
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Số tài khoản',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _accountNumber,
              validator: _required,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
              ),
              decoration: _inputDecoration(
                context: context,
                icon: Icons.tag_rounded,
                hint: 'Nhập số tài khoản',
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Tên chủ tài khoản',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _accountHolder,
              validator: _required,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              decoration: _inputDecoration(
                context: context,
                icon: Icons.person_outline_rounded,
                hint: 'NGUYEN VAN A',
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: _jadePrimary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_outlined, size: 19),
              label: Text(
                _linked ? 'Cập nhật liên kết' : 'Liên kết ngân hàng',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.shield_outlined, size: 16, color: accentText),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Thông tin tài khoản ngân hàng được mã hóa và chỉ dùng để đối soát rút tiền về ví chính chủ.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }
}

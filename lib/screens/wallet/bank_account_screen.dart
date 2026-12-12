import 'package:flutter/material.dart';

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
        const SnackBar(content: Text('Đã lưu tài khoản ngân hàng.')),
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
  final _service = WalletService();
  final _formKey = GlobalKey<FormState>();
  final _bank = TextEditingController();
  final _accountNumber = TextEditingController();
  final _accountHolder = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _linked = false;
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
    setState(() => _saving = true);
    try {
      await _service.linkBankAccount(
        bankName: _bank.text.trim(),
        accountNumber: _accountNumber.text.trim(),
        accountHolder: _accountHolder.text.trim(),
      );
      if (!mounted) return;
      setState(() => _linked = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu tài khoản ngân hàng.')),
      );
    } on WalletServiceException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? value) {
    return value == null || value.trim().isEmpty ? 'Không được để trống' : null;
  }

  @override
  Widget build(BuildContext context) {
    final body = _loading
        ? const Center(child: DotsLoadingIndicator())
        : Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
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
      appBar: AppBar(
        title: const Text('Tài khoản ngân hàng'),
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

  List<Widget> _formChildren(BuildContext context) => [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color:
                                (_linked
                                        ? AppColors.success
                                        : AppColors.warning)
                                    .withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _linked
                                    ? Icons.verified_rounded
                                    : Icons.info_outline_rounded,
                                color: _linked
                                    ? AppColors.success
                                    : AppColors.warning,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  _linked
                                      ? 'Tài khoản đã được liên kết với ví.'
                                      : 'Liên kết ngân hàng trước khi rút tiền.',
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            style: const TextStyle(color: AppColors.error),
                          ),
                        ],
                        const SizedBox(height: 22),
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
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _accountNumber,
                          validator: _required,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Số tài khoản',
                            prefixIcon: Icon(Icons.numbers_rounded),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _accountHolder,
                          validator: _required,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Tên chủ tài khoản',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 22),
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: Text(
                            _linked
                                ? 'Cập nhật liên kết'
                                : 'Liên kết ngân hàng',
                          ),
                        ),
                      ];
}

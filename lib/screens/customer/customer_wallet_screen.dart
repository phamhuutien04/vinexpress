import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/currency_input_formatter.dart';
import '../../services/payos_service.dart';
import '../../services/wallet_service.dart';
import '../../widgets/wallet_withdrawal_sheet.dart';
import 'widgets/customer_design.dart';

class CustomerWalletScreen extends StatefulWidget {
  const CustomerWalletScreen({super.key, required this.isActive});

  final bool isActive;

  @override
  State<CustomerWalletScreen> createState() => _CustomerWalletScreenState();
}

class _CustomerWalletScreenState extends State<CustomerWalletScreen> {
  final _service = WalletService();
  final _payosService = PayosService();
  Map<String, dynamic> _wallet = {};
  List<Map<String, dynamic>> _transactions = [];
  bool _loading = true;
  bool _refreshing = false;
  bool _creatingTopUp = false;
  String? _error;
  String _txFilter = 'all'; // 'all' | 'in' | 'out'
  RealtimeChannel? _walletChannel;
  Timer? _realtimeDebounce;

  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTintSoft = Color(0xFFF2FAFA);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _inkPrimary = Color(0xFF0F2421);
  static const _inkSecondary = Color(0xFF4A6360);

  double get _balance => (_wallet['so_du'] as num?)?.toDouble() ?? 0;
  double get _pendingWithdrawal =>
      (_wallet['tong_cho_rut'] as num?)?.toDouble() ?? 0;

  List<Map<String, dynamic>> get _filteredTransactions {
    if (_txFilter == 'all') return _transactions;
    return _transactions.where((item) {
      final isCredit = _isWalletCredit(item['loai']);
      return _txFilter == 'in' ? isCredit : !isCredit;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    final cachedWallet = WalletService.cachedWalletInfo;
    final cachedTx = WalletService.cachedTransactions;
    if (cachedWallet != null && cachedTx != null) {
      _wallet = cachedWallet;
      _transactions = cachedTx;
      _loading = false;
    }
    if (widget.isActive) _load(silent: cachedWallet != null);
    _subscribeWalletRealtime();
  }

  @override
  void didUpdateWidget(covariant CustomerWalletScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      unawaited(_load(silent: _wallet.isNotEmpty));
    }
  }

  void _subscribeWalletRealtime() {
    _walletChannel = Supabase.instance.client
        .channel(
          'customer-wallet-${Supabase.instance.client.auth.currentUser?.id}',
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'vi',
          callback: (_) => _scheduleRealtimeRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'giao_dich_vi',
          callback: (_) => _scheduleRealtimeRefresh(),
        )
        .subscribe();
  }

  void _scheduleRealtimeRefresh() {
    if (!widget.isActive) return;
    _realtimeDebounce?.cancel();
    _realtimeDebounce = Timer(
      const Duration(milliseconds: 250),
      _refreshSilently,
    );
  }

  Future<void> _refreshSilently() async {
    if (!mounted || _refreshing || _loading) return;
    _refreshing = true;
    try {
      final results = await Future.wait([
        _service.getWalletInfo(forceRefresh: true),
        _service.getTransactions(forceRefresh: true),
      ]);
      if (!mounted) return;
      setState(() {
        _wallet = results[0] as Map<String, dynamic>;
        _transactions = results[1] as List<Map<String, dynamic>>;
        _error = null;
      });
    } on WalletServiceException {
      // Giữ dữ liệu đang thấy và lần sau sẽ thử lại.
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _realtimeDebounce?.cancel();
    final channel = _walletChannel;
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false, bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        _service.getWalletInfo(forceRefresh: forceRefresh),
        _service.getTransactions(forceRefresh: forceRefresh),
      ]);
      if (!mounted) return;
      setState(() {
        _wallet = results[0] as Map<String, dynamic>;
        _transactions = results[1] as List<Map<String, dynamic>>;
        _error = null;
      });
    } on WalletServiceException catch (error) {
      if (mounted && !silent) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _withdraw() async {
    final request = await showWalletWithdrawalSheet(context, balance: _balance);
    if (request == null) return;
    try {
      final id = await _service.requestWithdrawal(amount: request.amount);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(content: Text('Yêu cầu rút #$id đang chờ duyệt.')),
      );
      await _load();
    } on WalletServiceException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _topUpWithPayos() async {
    if (_creatingTopUp) return;
    final amount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (dialogContext) {
        return const _CustomerTopUpAmountSheet();
      },
    );
    if (amount == null || !mounted) return;

    setState(() => _creatingTopUp = true);
    try {
      final checkout = await _payosService.createWalletTopUp(amount: amount);
      if (!mounted) return;
      setState(() => _creatingTopUp = false);
      final paid = await _showPayosQr(checkout);
      if (paid && mounted) await _load(forceRefresh: true);
    } on PayosServiceException catch (error) {
      if (mounted) _message(error.message, error: true);
    } finally {
      if (mounted && _creatingTopUp) {
        setState(() => _creatingTopUp = false);
      }
    }
  }

  Future<bool> _showPayosQr(PayosCheckout checkout) async {
    final paid = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CustomerPayosQrDialog(checkout: checkout),
    );
    return paid == true;
  }

  void _message(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      AppSnackBar(
        content: Text(text),
        backgroundColor: error ? AppColors.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF0A1413) : _jadeTintSoft;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark
        ? const Color(0xFF1F3834)
        : _jadeBorder.withValues(alpha: .8);
    final inkPrimary = isDark ? const Color(0xFFF1FAF9) : _inkPrimary;
    final inkSecondary = isDark ? const Color(0xFF93B3AE) : _inkSecondary;
    final topPad = MediaQuery.paddingOf(context).top;
    final filtered = _filteredTransactions;
    final canWithdraw = !_loading && _balance >= 50000;

    return Scaffold(
      backgroundColor: pageBg,
      body: RefreshIndicator(
        color: _jadePrimary,
        onRefresh: () => _load(forceRefresh: true),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width >= 1100 ? 1100 : 680,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Jade Header & Balance Overview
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
                                top: -48,
                                right: -48,
                                child: IgnorePointer(
                                  child: Container(
                                    width: 192,
                                    height: 192,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _jadeBright.withValues(alpha: .15),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 8,
                                left: -40,
                                child: IgnorePointer(
                                  child: Container(
                                    width: 144,
                                    height: 144,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white.withValues(
                                        alpha: .10,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  16,
                                  topPad + 16,
                                  16,
                                  74,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text(
                                          'Ví của tôi',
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
                                            color: _jadeDeep.withValues(
                                              alpha: .9,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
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
                                                Icons
                                                    .account_balance_wallet_rounded,
                                                size: 16,
                                                color: _jadeBright,
                                              ),
                                              SizedBox(width: 6),
                                              Text(
                                                'Ví VinExpress',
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
                                    const SizedBox(height: 18),
                                    Text(
                                      'Số dư khả dụng',
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: .92,
                                        ),
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    if (_loading)
                                      Container(
                                        width: 150,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: .18,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      )
                                    else
                                      Text(
                                        _money(_balance),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 32,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.5,
                                          height: 1.15,
                                        ),
                                      ),
                                    if (!_loading &&
                                        _pendingWithdrawal > 0) ...[
                                      const SizedBox(height: 10),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _jadeDeep.withValues(
                                            alpha: .9,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          border: Border.all(
                                            color: Colors.white.withValues(
                                              alpha: .2,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.schedule_rounded,
                                              size: 15,
                                              color: _jadeBright,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              '${_money(_pendingWithdrawal)} đang chờ duyệt rút',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Floating Wallet Actions Card
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          topPad +
                              (!_loading && _pendingWithdrawal > 0 ? 186 : 154),
                          16,
                          0,
                        ),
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
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: _loading || _creatingTopUp
                                          ? null
                                          : _topUpWithPayos,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _jadePrimary,
                                        foregroundColor: Colors.white,
                                        minimumSize: const Size(0, 48),
                                        shape: const StadiumBorder(),
                                        elevation: 0,
                                      ),
                                      icon: _creatingTopUp
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.qr_code_2_rounded,
                                              size: 20,
                                            ),
                                      label: Text(
                                        _creatingTopUp
                                            ? 'Đang tạo QR...'
                                            : 'Nạp tiền',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: canWithdraw ? _withdraw : null,
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor: canWithdraw
                                            ? Colors.transparent
                                            : (isDark
                                                  ? const Color(0xFF172926)
                                                  : const Color(0xFFF5F9F9)),
                                        foregroundColor: canWithdraw
                                            ? (isDark
                                                  ? _jadeBright
                                                  : _jadePrimary)
                                            : inkSecondary,
                                        disabledForegroundColor: inkSecondary
                                            .withValues(alpha: .7),
                                        side: BorderSide(
                                          color: canWithdraw
                                              ? _jadePrimary.withValues(
                                                  alpha: .45,
                                                )
                                              : cardBorder,
                                        ),
                                        minimumSize: const Size(0, 48),
                                        shape: const StadiumBorder(),
                                      ),
                                      icon: const Icon(
                                        Icons.account_balance_outlined,
                                        size: 20,
                                      ),
                                      label: const Text(
                                        'Rút tiền',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Số tiền rút tối thiểu là 50.000đ',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  // Recent Transactions Section
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Giao dịch gần đây',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.1,
                                color: inkPrimary,
                              ),
                            ),
                            Text(
                              '${filtered.length} giao dịch',
                              style: TextStyle(
                                fontSize: 13,
                                color: inkSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Quick Filter Pills
                        Row(
                          children: [
                            _txFilterChip(
                              label: 'Tất cả',
                              value: 'all',
                              cardBg: cardBg,
                              cardBorder: cardBorder,
                              inkPrimary: inkPrimary,
                            ),
                            const SizedBox(width: 8),
                            _txFilterChip(
                              label: 'Tiền vào',
                              value: 'in',
                              cardBg: cardBg,
                              cardBorder: cardBorder,
                              inkPrimary: inkPrimary,
                            ),
                            const SizedBox(width: 8),
                            _txFilterChip(
                              label: 'Tiền ra',
                              value: 'out',
                              cardBg: cardBg,
                              cardBorder: cardBorder,
                              inkPrimary: inkPrimary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        if (_loading)
                          const Column(
                            children: [
                              CustomerSkeleton(height: 70),
                              SizedBox(height: 8),
                              CustomerSkeleton(height: 70),
                              SizedBox(height: 8),
                              CustomerSkeleton(height: 70),
                            ],
                          )
                        else if (_error != null)
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: cardBorder),
                            ),
                            child: CustomerEmptyState(
                              icon: Icons.cloud_off_outlined,
                              title: 'Chưa tải được ví',
                              message: _error!,
                              actionLabel: 'Thử lại',
                              onAction: _load,
                            ),
                          )
                        else if (filtered.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: cardBorder),
                            ),
                            child: CustomerEmptyState(
                              icon: Icons.account_balance_wallet_outlined,
                              title: _txFilter == 'all'
                                  ? 'Chưa có giao dịch'
                                  : 'Không có giao dịch phù hợp',
                              message: _txFilter == 'all'
                                  ? 'Các khoản tiền vào và ra sẽ xuất hiện tại đây.'
                                  : 'Thử chuyển sang mục Tất cả để xem toàn bộ lịch sử.',
                            ),
                          )
                        else
                          _TransactionList(
                            items: filtered,
                            cardBg: cardBg,
                            cardBorder: cardBorder,
                            inkPrimary: inkPrimary,
                            inkSecondary: inkSecondary,
                            isDark: isDark,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _txFilterChip({
    required String label,
    required String value,
    required Color cardBg,
    required Color cardBorder,
    required Color inkPrimary,
  }) {
    final active = _txFilter == value;
    return Material(
      color: active ? _jadePrimary : cardBg,
      shape: StadiumBorder(
        side: active ? BorderSide.none : BorderSide(color: cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _txFilter = value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : inkPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomerTopUpAmountSheet extends StatefulWidget {
  const _CustomerTopUpAmountSheet();

  @override
  State<_CustomerTopUpAmountSheet> createState() =>
      _CustomerTopUpAmountSheetState();
}

class _CustomerTopUpAmountSheetState extends State<_CustomerTopUpAmountSheet> {
  final _controller = TextEditingController();
  final _amountNotifier = ValueNotifier<int>(0);

  @override
  void dispose() {
    _controller.dispose();
    _amountNotifier.dispose();
    super.dispose();
  }

  void _setAmount(int amount) {
    final formatted = VndCurrencyInputFormatter.formatInt(amount);
    _controller.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
    _amountNotifier.value = amount;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.outlineVariant,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nạp tiền vào ví',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'Quét QR ngân hàng ngay trong ứng dụng',
                            style: TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                TextField(
                  controller: _controller,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  enableSuggestions: true,
                  autocorrect: false,
                  inputFormatters: const [VndCurrencyInputFormatter()],
                  onChanged: (value) {
                    _amountNotifier.value =
                        VndCurrencyInputFormatter.parseAmount(value);
                  },
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.payments_outlined),
                    labelText: 'Số tiền muốn nạp',
                    hintText: 'VD: 100.000',
                    suffixText: 'đ',
                    helperText: 'Từ 10.000đ đến 50.000.000đ',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<int>(
                  valueListenable: _amountNotifier,
                  builder: (context, amount, _) {
                    final valid = amount >= 10000 && amount <= 50000000;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [50000, 100000, 200000, 500000].map((val) {
                            final selected = amount == val;
                            return ChoiceChip(
                              label: Text(_money(val.toDouble())),
                              selected: selected,
                              onSelected: (_) => _setAmount(val),
                              selectedColor:
                                  AppColors.primary.withValues(alpha: .16),
                              side: BorderSide(
                                color: selected
                                    ? AppColors.primary
                                    : colors.outlineVariant,
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: valid
                              ? () => Navigator.pop(context, amount)
                              : null,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          icon: const Icon(Icons.qr_code_2_rounded),
                          label: const Text('Tạo mã QR'),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Hủy'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomerPayosQrDialog extends StatefulWidget {
  const _CustomerPayosQrDialog({required this.checkout});

  final PayosCheckout checkout;

  @override
  State<_CustomerPayosQrDialog> createState() => _CustomerPayosQrDialogState();
}

class _CustomerPayosQrDialogState extends State<_CustomerPayosQrDialog> {
  final _payosService = PayosService();
  Timer? _timer;
  bool _checking = false;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _checkPaid());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _checkPaid() async {
    if (_checking) return;
    _checking = true;
    try {
      final paid = await _payosService.isPaymentCompleted(
        widget.checkout.orderCode,
      );
      if (paid && mounted) Navigator.pop(context, true);
    } catch (_) {
      // PayOS có thể mất vài giây để gửi webhook xác nhận giao dịch.
    } finally {
      _checking = false;
    }
  }

  Future<void> _cancelPayment() async {
    if (_cancelling) return;
    setState(() => _cancelling = true);
    try {
      await _payosService.cancelWalletTopUp(widget.checkout.orderCode);
      if (mounted) Navigator.pop(context, false);
    } on PayosServiceException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final qrCode = widget.checkout.qrCode;
    final compact = MediaQuery.sizeOf(context).width < 420;
    final qrSize = compact ? 196.0 : 236.0;

    // Dùng Dialog thay vì AlertDialog để không bọc QrImageView (LayoutBuilder)
    // trong IntrinsicWidth gây ẩn hộp thoại trên bản Release điện thoại.
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430, maxHeight: 680),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.qr_code_scanner_rounded,
                      size: 15,
                      color: AppColors.primary,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'VIETQR TỰ ĐỘNG',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Quét QR để nạp ví',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Thanh toán ${_money(widget.checkout.amount)} qua ứng dụng ngân hàng.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 18),
              if (qrCode != null && qrCode.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.28),
                      width: 1.5,
                    ),
                  ),
                  child: SizedBox(
                    width: qrSize,
                    height: qrSize,
                    child: QrImageView(
                      data: qrCode,
                      version: QrVersions.auto,
                      size: qrSize,
                      errorCorrectionLevel: QrErrorCorrectLevel.M,
                    ),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Icon(Icons.qr_code_2_rounded, size: 96),
                ),
              const SizedBox(height: 14),
              Text(
                'QR sẽ tự đóng khi thanh toán thành công và ví được cộng tiền. Chọn “Hủy” sẽ hủy QR này.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _cancelling ? null : _cancelPayment,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: _cancelling
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Hủy'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _cancelling
                          ? null
                          : () async {
                              final opened = await launchUrl(
                                Uri.parse(widget.checkout.checkoutUrl),
                                mode: LaunchMode.externalApplication,
                              );
                              if (!context.mounted || opened) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                AppSnackBar(
                                  content: Text(
                                    'Không mở được trang thanh toán.',
                                  ),
                                ),
                              );
                            },
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('Mở thanh toán'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransactionList extends StatelessWidget {
  const _TransactionList({
    required this.items,
    required this.cardBg,
    required this.cardBorder,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.isDark,
  });

  final List<Map<String, dynamic>> items;
  final Color cardBg;
  final Color cardBorder;
  final Color inkPrimary;
  final Color inkSecondary;
  final bool isDark;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: cardBg,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: cardBorder),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var index = 0; index < items.length; index++) ...[
          _Transaction(
            item: items[index],
            inkPrimary: inkPrimary,
            inkSecondary: inkSecondary,
            isDark: isDark,
          ),
          if (index < items.length - 1)
            Divider(
              height: 1,
              color: cardBorder.withValues(alpha: 0.75),
            ),
        ],
      ],
    ),
  );
}

class _Transaction extends StatelessWidget {
  const _Transaction({
    required this.item,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.isDark,
  });

  final Map<String, dynamic> item;
  final Color inkPrimary;
  final Color inkSecondary;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final credit = _isWalletCredit(item['loai']);
    final iconBg = credit
        ? (isDark ? const Color(0xFF103322) : const Color(0xFFDCFCE7))
        : (isDark
              ? AppColors.error.withValues(alpha: .2)
              : const Color(0xFFFEE2E2));
    final fgColor = credit
        ? (isDark ? const Color(0xFF4ADE80) : const Color(0xFF166534))
        : (isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C));
    final subtitle = '${item['ma_van_don'] ?? item['noi_dung'] ?? ''}'.trim();

    return Padding(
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
            child: Icon(
              credit ? Icons.south_west_rounded : Icons.north_east_rounded,
              color: fgColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title(item['loai']),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: inkPrimary,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: inkSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${credit ? '+' : '-'}${_money(item['so_tien'])}',
            style: TextStyle(
              fontSize: 14,
              color: fgColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

bool _isWalletCredit(dynamic type) => const {
  'NAP_TIEN',
  'NHAN_COD',
  'HOAN_COD',
  'HOAN_RUT',
  'HOAN_THANH_TOAN_DON_HANG',
  'THU_NHAP_GIAO_HANG',
}.contains(type);

String _money(dynamic value) {
  final number = (value as num?)?.round() ?? 0;
  final formatted = number.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]}.',
  );
  return '$formattedđ';
}

String _title(dynamic type) => switch (type) {
  'NHAN_COD' => 'Nhận tiền COD',
  'NAP_TIEN' => 'Nạp tiền',
  'RUT_TIEN' => 'Rút tiền',
  'YEU_CAU_RUT' => 'Yêu cầu rút tiền',
  'HOAN_RUT' => 'Hoàn tiền rút bị từ chối',
  'HOAN_THANH_TOAN_DON_HANG' => 'Hoàn phí đơn hàng đã hủy',
  'TRU_COD' => 'Khấu trừ COD',
  'HOAN_COD' => 'Hoàn tiền COD',
  'THU_NHAP_GIAO_HANG' => 'Thu nhập giao hàng',
  _ => 'Điều chỉnh số dư',
};

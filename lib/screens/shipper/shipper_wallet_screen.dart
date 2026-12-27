import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/currency_input_formatter.dart';
import '../../services/payos_service.dart';
import '../../services/shipper_service.dart';
import '../../widgets/dots_loading_indicator.dart';
import '../../widgets/shipper_income_chart.dart';
import '../../widgets/wallet_withdrawal_sheet.dart';
import 'widgets/shipper_design.dart';

class ShipperWalletScreen extends StatefulWidget {
  const ShipperWalletScreen({super.key, required this.isActive});

  final bool isActive;

  @override
  State<ShipperWalletScreen> createState() => _ShipperWalletScreenState();
}

class _ShipperWalletScreenState extends State<ShipperWalletScreen> {
  final _service = ShipperService();
  final _payosService = PayosService();
  List<Map<String, dynamic>> _incomeEntries = [];
  List<Map<String, dynamic>> _transactions = [];
  Map<String, dynamic> _wallet = {};
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  RealtimeChannel? _walletChannel;
  Timer? _realtimeDebounce;

  double get _balance => (_wallet['so_du'] as num?)?.toDouble() ?? 0;
  double get _pendingWithdrawal =>
      (_wallet['tong_cho_rut'] as num?)?.toDouble() ?? 0;
  double get _pendingIncome => _sumIncome(paid: false);
  double get _paidIncome => _sumIncome(paid: true);
  double get _totalIncome => _pendingIncome + _paidIncome;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) _load();
    _subscribeWalletRealtime();
  }

  @override
  void didUpdateWidget(covariant ShipperWalletScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) unawaited(_load());
  }

  void _subscribeWalletRealtime() {
    _walletChannel = Supabase.instance.client
        .channel(
          'shipper-wallet-${Supabase.instance.client.auth.currentUser?.id}',
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'vi',
          callback: (_) => _scheduleRealtimeRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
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
    if (!mounted || _refreshing) return;
    _refreshing = true;
    try {
      final results = await Future.wait([
        _service.getDeliveredOrderHistory(),
        _service.getWalletInfo(),
        _service.getWalletTransactions(),
      ]);
      if (!mounted) return;
      setState(() {
        _incomeEntries = results[0] as List<Map<String, dynamic>>;
        _wallet = results[1] as Map<String, dynamic>;
        _transactions = results[2] as List<Map<String, dynamic>>;
        _error = null;
      });
    } on ShipperServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.getDeliveredOrderHistory(),
        _service.getWalletInfo(),
        _service.getWalletTransactions(),
      ]);
      if (!mounted) return;
      setState(() {
        _incomeEntries = results[0] as List<Map<String, dynamic>>;
        _wallet = results[1] as Map<String, dynamic>;
        _transactions = results[2] as List<Map<String, dynamic>>;
      });
    } on ShipperServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  double _sumIncome({required bool paid}) => _incomeEntries
      .where((entry) {
        return (entry['trang_thai_thanh_toan'] == 'DA_THANH_TOAN') == paid;
      })
      .fold(
        0,
        (total, entry) =>
            total + ((entry['tien_shipper'] as num?)?.toDouble() ?? 0),
      );

  Future<void> _showTopUpSheet() async {
    final amount = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _TopUpSheet(),
    );
    if (amount == null) return;

    try {
      final checkout = await _payosService.createWalletTopUp(
        amount: amount.round(),
      );
      if (!mounted) return;
      await _showPayosQr(checkout);
      if (!mounted) return;
    } on PayosServiceException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(
          content: Text(error.message),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<bool> _showPayosQr(PayosCheckout checkout) async {
    final paid = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PayosQrDialog(checkout: checkout),
    );
    if (paid == true) unawaited(_refreshSilently());
    return paid == true;
  }

  Future<void> _showWithdrawalSheet() async {
    final request = await showWalletWithdrawalSheet(context, balance: _balance);
    if (request == null) return;
    try {
      final id = await _service.requestWalletWithdrawal(amount: request.amount);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(
          content: Text('Yêu cầu rút #$id đang chờ admin duyệt.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _load();
    } on ShipperServiceException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: DotsLoadingIndicator());

    final colors = Theme.of(context).colorScheme;

    return RefreshIndicator(
      color: ShipperUi.jadePrimary,
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: ShipperUi.pagePadding(constraints.maxWidth, bottom: 32),
            children: [
              ShipperConstrained(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _WalletHero(
                      balance: _balance,
                      pendingWithdrawal: _pendingWithdrawal,
                      onTopUp: _showTopUpSheet,
                      onWithdraw: _showWithdrawalSheet,
                    ),
                    const SizedBox(height: 14),
                    _CodNotice(balance: _balance),
                    const SizedBox(height: 22),
                    const ShipperSectionHeader(
                      title: 'Thu nhập giao hàng',
                      subtitle: 'Tổng quan hiệu suất và biểu đồ thu nhập',
                    ),
                    const SizedBox(height: 12),
                    _IncomeGrid(
                      total: _totalIncome,
                      orderCount: _incomeEntries.length,
                    ),
                    const SizedBox(height: 14),
                    ShipperIncomeChart(
                      entries: _incomeEntries,
                      errorMessage: _error,
                    ),
                    const SizedBox(height: 24),
                    const ShipperSectionHeader(
                      title: 'Sao kê ví',
                      subtitle: 'Lịch sử biến động số dư gần đây',
                    ),
                    const SizedBox(height: 12),
                    if (_error != null)
                      ShipperEmptyStateCard(
                        icon: Icons.error_outline_rounded,
                        title: 'Không tải được sao kê ví',
                        message: _error!,
                        accentColor: AppColors.error,
                        actionLabel: 'Thử lại',
                        onAction: _load,
                      )
                    else if (_transactions.isEmpty)
                      const ShipperEmptyStateCard(
                        icon: Icons.receipt_long_outlined,
                        title: 'Chưa có giao dịch ví',
                        message:
                            'Các khoản nạp tiền, rút tiền và thu nhập giao hàng sẽ hiển thị tại đây.',
                      )
                    else
                      ShipperSurfaceCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (var i = 0; i < _transactions.length; i++) ...[
                              _TransactionTile(entry: _transactions[i]),
                              if (i < _transactions.length - 1)
                                Divider(
                                  height: 1,
                                  indent: 68,
                                  color: colors.outlineVariant.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _WalletHero extends StatelessWidget {
  const _WalletHero({
    required this.balance,
    required this.pendingWithdrawal,
    required this.onTopUp,
    required this.onWithdraw,
  });

  final double balance;
  final double pendingWithdrawal;
  final VoidCallback onTopUp;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    return ShipperHeroBackdrop(
      borderRadius: 24,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: ShipperUi.jadeDeep.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: ShipperUi.jadeBright,
                  size: 18,
                ),
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Text(
                  'VÍ HOẠT ĐỘNG',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              if (pendingWithdrawal > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: ShipperUi.jadeDeep.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    'Chờ rút ${ShipperUi.formatMoney(pendingWithdrawal)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Số dư khả dụng',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              ShipperUi.formatMoney(balance),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 34,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.7,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onTopUp,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: ShipperUi.jadeDeep,
                    minimumSize: const Size(0, 48),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.add_card_rounded, size: 19),
                  label: const Text(
                    'Nạp tiền',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: balance >= 50000 ? onWithdraw : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    disabledForegroundColor: Colors.white54,
                    side: BorderSide(
                      color: Colors.white.withValues(
                        alpha: balance >= 50000 ? 0.32 : 0.18,
                      ),
                    ),
                    backgroundColor: ShipperUi.jadeDeep.withValues(alpha: 0.9),
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.account_balance_rounded, size: 19),
                  label: const Text(
                    'Rút tiền',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CodNotice extends StatelessWidget {
  const _CodNotice({required this.balance});

  final double balance;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark
        ? const Color(0xFF451A03).withValues(alpha: 0.45)
        : const Color(0xFFFEF3C7);
    final border = isDark ? const Color(0xFF92400E) : const Color(0xFFFDE68A);
    final ink = isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1C1917) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border),
            ),
            child: Icon(Icons.verified_user_outlined, color: ink, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hạn mức nhận đơn thu hộ (COD)',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  balance > 0
                      ? 'Bạn có thể nhận đơn COD tối đa ${ShipperUi.formatMoney(balance)}. '
                            'Tiền COD được khấu trừ khi nhận đơn.'
                      : 'Hãy nạp tiền để có thể nhận các đơn cần thu hộ COD.',
                  style: TextStyle(
                    color: ink,
                    fontSize: 12,
                    height: 1.4,
                    fontFeatures: const [FontFeature.tabularFigures()],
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

class _IncomeGrid extends StatelessWidget {
  const _IncomeGrid({required this.total, required this.orderCount});

  final double total;
  final int orderCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Expanded(
          child: _MetricCard(
            title: 'Số đơn đã giao',
            value: '$orderCount đơn',
            icon: Icons.inventory_2_outlined,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _MetricCard(
            title: 'Tổng thu nhập',
            value: ShipperUi.formatMoney(total),
            icon: Icons.payments_outlined,
            valueColor: isDark ? ShipperUi.jadeBright : ShipperUi.jadeDeep,
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    this.valueColor,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    return ShipperSurfaceCard(
      padding: const EdgeInsets.all(16),
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isDark
                  ? ShipperUi.jadePrimary.withValues(alpha: 0.2)
                  : ShipperUi.jadeTint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              icon,
              color: isDark ? ShipperUi.jadeBright : ShipperUi.jadeDeep,
              size: 20,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: valueColor,
                fontWeight: FontWeight.w800,
                fontSize: 18,
                letterSpacing: -0.3,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.entry});

  final Map<String, dynamic> entry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final credit = _isCredit(entry['loai']);
    final accent = credit ? AppColors.success : AppColors.error;
    final reference = '${entry['ma_van_don'] ?? entry['noi_dung'] ?? ''}'
        .trim();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              credit ? Icons.south_west_rounded : Icons.north_east_rounded,
              color: accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _transactionTitle(entry['loai']),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                if (reference.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    reference,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12.5,
                    ),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  'Số dư sau: ${ShipperUi.formatMoney(entry['so_du_sau'])}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${credit ? '+' : '-'}${ShipperUi.formatMoney(entry['so_tien'])}',
            style: TextStyle(
              color: accent,
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _PayosQrDialog extends StatefulWidget {
  const _PayosQrDialog({required this.checkout});

  final PayosCheckout checkout;

  @override
  State<_PayosQrDialog> createState() => _PayosQrDialogState();
}

class _PayosQrDialogState extends State<_PayosQrDialog> {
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
      // Tiếp tục chờ: webhook có thể đến chậm vài giây sau khi ngân hàng báo xong.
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
            behavior: SnackBarBehavior.floating,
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
    final qrSize = compact ? 190.0 : 240.0;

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
              const ShipperStatusPill(
                label: 'VIETQR TỰ ĐỘNG',
                color: AppColors.primary,
                icon: Icons.qr_code_scanner_rounded,
              ),
              const SizedBox(height: 12),
              const Text(
                'Quét QR để nạp ví',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Thanh toán ${ShipperUi.formatMoney(widget.checkout.amount)} qua ứng dụng ngân hàng.',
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
                  child: QrImageView(
                    data: qrCode,
                    version: QrVersions.auto,
                    size: qrSize,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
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
                                  behavior: SnackBarBehavior.floating,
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

class _TopUpSheet extends StatefulWidget {
  const _TopUpSheet();

  @override
  State<_TopUpSheet> createState() => _TopUpSheetState();
}

class _TopUpSheetState extends State<_TopUpSheet> {
  final _controller = TextEditingController();
  final _amountNotifier = ValueNotifier<int>(0);

  @override
  void dispose() {
    _controller.dispose();
    _amountNotifier.dispose();
    super.dispose();
  }

  void _select(int value) {
    final formatted = VndCurrencyInputFormatter.formatInt(value);
    _controller.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
    _amountNotifier.value = value;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Nạp tiền vào ví',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Quét VietQR bằng ứng dụng ngân hàng. Ví tự cộng tiền sau khi thanh toán thành công.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            ValueListenableBuilder<int>(
              valueListenable: _amountNotifier,
              builder: (_, amount, _) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [50000, 100000, 200000, 500000]
                    .map(
                      (value) => ChoiceChip(
                        selected: amount == value,
                        label: Text(
                          ShipperUi.formatMoney(value),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        selectedColor: AppColors.primary.withValues(alpha: 0.16),
                        side: BorderSide(
                          color: amount == value
                              ? AppColors.primary
                              : colors.outlineVariant,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onSelected: (_) => _select(value),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              enableSuggestions: true,
              autocorrect: false,
              inputFormatters: const [VndCurrencyInputFormatter()],
              decoration: InputDecoration(
                labelText: 'Số tiền muốn nạp',
                hintText: 'VD: 100.000',
                suffixText: 'đ',
                helperText: 'Tối thiểu 10.000đ',
                prefixIcon: const Icon(Icons.payments_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onChanged: (text) {
                _amountNotifier.value =
                    VndCurrencyInputFormatter.parseAmount(text);
              },
            ),
            const SizedBox(height: 20),
            ValueListenableBuilder<int>(
              valueListenable: _amountNotifier,
              builder: (context, amount, _) => FilledButton.icon(
                onPressed: amount < 10000
                    ? null
                    : () => Navigator.pop(context, amount.toDouble()),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.qr_code_rounded),
                label: Text(
                  amount >= 10000
                      ? 'Thanh toán ${ShipperUi.formatMoney(amount)}'
                      : 'Thanh toán',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

bool _isCredit(dynamic type) {
  final t = '${type ?? ''}'.trim().toUpperCase();
  return t == 'NAP_TIEN' ||
      t == 'HOAN_COD' ||
      t == 'HOAN_RUT' ||
      t == 'NHAN_COD' ||
      t == 'HOAN_THANH_TOAN_DON_HANG' ||
      t == 'THU_NHAP_GIAO_HANG';
}

String _transactionTitle(dynamic type) =>
    switch ('${type ?? ''}'.trim().toUpperCase()) {
      'NAP_TIEN' => 'Nạp tiền',
      'TRU_COD' || 'TAM_GIU_COD' => 'Khấu trừ đơn COD',
      'TRU_PHI_LAY_HANG' => 'Đối soát phí vận chuyển',
      'HOAN_COD' => 'Hoàn tiền COD',
      'YEU_CAU_RUT' => 'Yêu cầu rút tiền',
      'RUT_TIEN' => 'Rút tiền',
      'HOAN_RUT' => 'Hoàn tiền rút bị từ chối',
      'THU_NHAP_GIAO_HANG' => 'Thu nhập giao hàng',
      _ => 'Điều chỉnh số dư',
    };

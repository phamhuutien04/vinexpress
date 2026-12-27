import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/currency_input_formatter.dart';
import '../../services/customer_auth_service.dart';
import '../../services/payos_service.dart';
import '../../services/wallet_service.dart';
import '../../widgets/dots_loading_indicator.dart';
import '../../widgets/wallet_withdrawal_sheet.dart';

const _walletJadePrimary = Color(0xFF00796B);
const _walletJadeDeep = Color(0xFF005B4F);
const _walletJadeBright = Color(0xFF00BFA5);
const _walletJadeBorder = Color(0xFFCBEAE5);
const _walletSurfaceSubtle = Color(0xFFF5F9F9);

class EmployeeWalletScreen extends StatefulWidget {
  const EmployeeWalletScreen({
    super.key,
    this.showAppBar = false,
    this.isDeliveryOverride,
  });

  final bool showAppBar;
  final bool? isDeliveryOverride;

  @override
  State<EmployeeWalletScreen> createState() => _EmployeeWalletScreenState();
}

class _EmployeeWalletScreenState extends State<EmployeeWalletScreen> {
  final _service = WalletService();
  final _payosService = PayosService();
  Map<String, dynamic> _wallet = {};
  List<Map<String, dynamic>> _transactions = [];
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  RealtimeChannel? _walletChannel;
  Timer? _realtimeDebounce;

  bool get _isDelivery =>
      widget.isDeliveryOverride ??
      CustomerAuthService.currentEmployee?['vai_tro'] == 'NHAN_VIEN_GIAO_HANG';

  double get _balance => (_wallet['so_du'] as num?)?.toDouble() ?? 0;
  double get _pendingWithdrawal =>
      (_wallet['tong_cho_rut'] as num?)?.toDouble() ?? 0;
  double get _pendingTopUp =>
      (_wallet['tong_cho_nap'] as num?)?.toDouble() ?? 0;

  @override
  void initState() {
    super.initState();
    _load();
    _subscribeWalletRealtime();
  }

  void _subscribeWalletRealtime() {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    _walletChannel = Supabase.instance.client
        .channel('employee-wallet-$uid')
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
    _realtimeDebounce?.cancel();
    _realtimeDebounce = Timer(
      const Duration(milliseconds: 250),
      _refreshSilently,
    );
  }

  Future<void> _refreshSilently() async {
    if (!mounted || _loading || _refreshing) return;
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
      // Giữ số dư đang hiển thị; Realtime sẽ thử lại ở lần thay đổi kế tiếp.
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

  Future<void> _load({bool forceRefresh = true}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.getWalletInfo(forceRefresh: forceRefresh),
        _service.getTransactions(forceRefresh: forceRefresh),
      ]);
      if (!mounted) return;
      setState(() {
        _wallet = results[0] as Map<String, dynamic>;
        _transactions = results[1] as List<Map<String, dynamic>>;
      });
    } on WalletServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _topUp() async {
    final amount = await showDialog<double>(
      context: context,
      builder: (_) => const _EmployeeTopUpDialog(),
    );
    if (amount == null) return;
    try {
      final checkout = await _payosService.createWalletTopUp(
        amount: amount.round(),
      );
      if (!mounted) return;
      final paid = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _EmployeeQrTopUpDialog(checkout: checkout),
      );
      if (paid == true && mounted) {
        WalletService.invalidateCache();
        _message('Nạp ví thành công ${_employeeMoney(amount)}');
        await _load(forceRefresh: true);
      }
    } on PayosServiceException catch (error) {
      _message(error.message, error: true);
    }
  }

  Future<void> _withdraw() async {
    final request = await showWalletWithdrawalSheet(context, balance: _balance);
    if (request == null) return;
    try {
      final id = await _service.requestWithdrawal(amount: request.amount);
      WalletService.invalidateCache();
      if (!mounted) return;
      _message('Yêu cầu rút #$id đang chờ admin duyệt');
      await _load(forceRefresh: true);
    } on WalletServiceException catch (error) {
      _message(error.message, error: true);
    }
  }

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      AppSnackBar(
        content: Text(text),
        backgroundColor: error ? AppColors.error : _walletJadePrimary,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final border = isDark ? const Color(0xFF1F3834) : _walletJadeBorder;
    final colors = Theme.of(context).colorScheme;

    final body = _loading
        ? const Center(child: DotsLoadingIndicator())
        : RefreshIndicator(
            color: _walletJadePrimary,
            onRefresh: () => _load(forceRefresh: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                widget.showAppBar ? 32 : 110,
              ),
              children: [
                _buildHeroCard(),
                const SizedBox(height: 14),
                _buildInfoCard(isDark),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Sao kê ví đối soát',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (_transactions.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _walletJadePrimary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${_transactions.length} giao dịch',
                          style: const TextStyle(
                            color: _walletJadePrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_error != null)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _error!,
                          style: const TextStyle(color: AppColors.error),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => _load(forceRefresh: true),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  )
                else if (_transactions.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 34,
                    ),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            color: _walletJadePrimary.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.receipt_long_outlined,
                            size: 28,
                            color: _walletJadePrimary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Chưa có giao dịch ví',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Các lần nạp tiền, rút tiền và đối soát đơn hàng sẽ hiển thị tại đây.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ..._transactions.map(_transactionTile),
              ],
            ),
          );

    if (!widget.showAppBar) return body;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A1413) : _walletSurfaceSubtle,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF111F1D) : Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ví đối soát',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
            ),
            Text(
              _isDelivery
                  ? 'Nhân viên giao hàng • Lương tháng'
                  : 'Nhân viên lấy hàng • Lương tháng',
              style: TextStyle(fontSize: 11.2, color: colors.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: () => _load(forceRefresh: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _buildHeroCard() {
    final roleLabel = _isDelivery
        ? 'VÍ ĐỐI SOÁT • NV GIAO HÀNG'
        : 'VÍ ĐỐI SOÁT • NV LẤY HÀNG';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_walletJadePrimary, _walletJadeDeep],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: _walletJadeDeep.withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  roleLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Số dư khả dụng',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _employeeMoney(_balance),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (_pendingWithdrawal > 0 || _pendingTopUp > 0) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_pendingWithdrawal > 0)
                  _WalletPill(
                    icon: Icons.schedule_rounded,
                    label: 'Chờ rút: ${_employeeMoney(_pendingWithdrawal)}',
                  ),
                if (_pendingTopUp > 0)
                  _WalletPill(
                    icon: Icons.hourglass_bottom_rounded,
                    label: 'Chờ nạp: ${_employeeMoney(_pendingTopUp)}',
                  ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: _topUp,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _walletJadeDeep,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.qr_code_2_rounded, size: 19),
                label: const Text(
                  'Nạp tiền',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _balance >= 50000 ? _withdraw : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white54,
                  side: BorderSide(
                    color: _balance >= 50000 ? Colors.white : Colors.white38,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.account_balance_outlined, size: 18),
                label: const Text(
                  'Rút tiền',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          if (_balance < 50000) ...[
            const SizedBox(height: 8),
            Text(
              'Số dư tối thiểu để rút về ngân hàng là 50.000đ.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 11.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoCard(bool isDark) {
    final bg = _walletJadePrimary.withValues(alpha: isDark ? 0.16 : 0.08);
    final border = _walletJadePrimary.withValues(alpha: isDark ? 0.36 : 0.24);
    final accent = isDark ? _walletJadeBright : _walletJadeDeep;
    final description = _isDelivery
        ? 'Khi giao đơn có COD, hệ thống tự động trừ tiền COD từ ví đối soát và chuyển ngay cho người gửi. Lương của bạn vẫn tính theo tháng (không trừ điểm vi phạm, không cộng % hoa hồng theo đơn).'
        : 'Khi xác nhận lấy đơn trả phí ship bằng tiền mặt, hệ thống tự động trừ phí vận chuyển (sau voucher) từ ví đối soát. Lương của bạn vẫn tính theo tháng (không cộng % hoa hồng theo đơn).';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: accent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              description,
              style: TextStyle(
                color: isDark ? Colors.white.withValues(alpha: 0.9) : accent,
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _transactionTile(Map<String, dynamic> item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final border = isDark ? const Color(0xFF1F3834) : _walletJadeBorder;
    final colors = Theme.of(context).colorScheme;

    final type = '${item['loai'] ?? ''}'.toUpperCase();
    final rawAmount = (item['so_tien'] as num?)?.toDouble() ?? 0;
    final outgoing = _isOutgoingType(type, rawAmount);
    final displayAmount = rawAmount.abs();
    final color = outgoing
        ? (isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626))
        : (isDark ? _walletJadeBright : const Color(0xFF047857));
    final note = '${item['noi_dung'] ?? ''}'.trim();
    final orderCode = '${item['ma_van_don'] ?? ''}'.trim();
    final afterBalance = (item['so_du_sau'] as num?)?.toDouble();
    final createdAt = _walletDateTime(item['ngay_tao']);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              outgoing ? Icons.south_west_rounded : Icons.north_east_rounded,
              color: color,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _transactionName(type),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.8,
                  ),
                ),
                if (orderCode.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _walletJadePrimary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      orderCode,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: isDark ? _walletJadeBright : _walletJadeDeep,
                      ),
                    ),
                  ),
                ],
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    note,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ],
                const SizedBox(height: 5),
                Wrap(
                  spacing: 10,
                  runSpacing: 2,
                  children: [
                    if (createdAt.isNotEmpty)
                      Text(
                        createdAt,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    if (afterBalance != null)
                      Text(
                        'Số dư sau: ${_employeeMoney(afterBalance)}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${outgoing ? '-' : '+'}${_employeeMoney(displayAmount)}',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 14,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  bool _isOutgoingType(String type, double rawAmount) {
    if (type == 'DIEU_CHINH') return rawAmount < 0;
    return switch (type) {
      'TRU_PHI_LAY_HANG' ||
      'TRU_COD' ||
      'TAM_GIU_COD' ||
      'RUT_TIEN' ||
      'YEU_CAU_RUT' ||
      'THANH_TOAN_DON_HANG' => true,
      _ => false,
    };
  }

  String _transactionName(String type) => switch (type) {
    'TRU_PHI_LAY_HANG' => 'Đối soát phí lấy hàng',
    'TRU_COD' => 'Đối soát tiền COD',
    'TAM_GIU_COD' => 'Tạm giữ tiền COD',
    'HOAN_COD' => 'Hoàn tiền COD',
    'NAP_TIEN' => 'Nạp tiền vào ví',
    'YEU_CAU_RUT' => 'Yêu cầu rút tiền',
    'RUT_TIEN' => 'Rút tiền về ngân hàng',
    'HOAN_RUT' => 'Hoàn tiền rút',
    'DIEU_CHINH' => 'Điều chỉnh số dư',
    _ => type.replaceAll('_', ' '),
  };

  String _walletDateTime(dynamic value) {
    final time = DateTime.tryParse('$value')?.toLocal();
    if (time == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)} ${two(time.day)}/${two(time.month)}/${time.year}';
  }
}

class _WalletPill extends StatelessWidget {
  const _WalletPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmployeeTopUpDialog extends StatefulWidget {
  const _EmployeeTopUpDialog();

  @override
  State<_EmployeeTopUpDialog> createState() => _EmployeeTopUpDialogState();
}

class _EmployeeTopUpDialogState extends State<_EmployeeTopUpDialog> {
  final _controller = TextEditingController();
  final _amountNotifier = ValueNotifier<int>(0);
  static const _presets = [100000, 200000, 500000, 1000000];

  @override
  void dispose() {
    _controller.dispose();
    _amountNotifier.dispose();
    super.dispose();
  }

  void _pickPreset(int amount) {
    final formatted = amount.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
    _controller.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
    _amountNotifier.value = amount;
  }

  void _submit() {
    final amount = _amountNotifier.value;
    if (amount < 10000) return;
    Navigator.of(context).pop(amount.toDouble());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nạp tiền vào ví đối soát'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          enableSuggestions: true,
          autocorrect: false,
          inputFormatters: const [VndCurrencyInputFormatter()],
          decoration: const InputDecoration(
            labelText: 'Số tiền nạp',
            hintText: 'VD: 200.000',
            suffixText: 'đ',
            helperText: 'Tối thiểu 10.000đ • Chuyển khoản qua mã QR ngân hàng',
          ),
          onChanged: (value) {
            _amountNotifier.value = VndCurrencyInputFormatter.parseAmount(value);
          },
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _presets
              .map(
                (preset) => ActionChip(
                  label: Text(_employeeMoney(preset)),
                  onPressed: () => _pickPreset(preset),
                ),
              )
              .toList(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Hủy'),
      ),
      ValueListenableBuilder<int>(
        valueListenable: _amountNotifier,
        builder: (_, amount, _) => FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _walletJadePrimary,
            foregroundColor: Colors.white,
          ),
          onPressed: amount >= 10000 ? _submit : null,
          child: const Text('Tạo mã QR'),
        ),
      ),
    ],
  );
}

class _EmployeeQrTopUpDialog extends StatefulWidget {
  const _EmployeeQrTopUpDialog({required this.checkout});

  final PayosCheckout checkout;

  @override
  State<_EmployeeQrTopUpDialog> createState() => _EmployeeQrTopUpDialogState();
}

class _EmployeeQrTopUpDialogState extends State<_EmployeeQrTopUpDialog> {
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
      if (await _payosService.isPaymentCompleted(widget.checkout.orderCode) &&
          mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      // Webhook ngân hàng có thể đến chậm; tiếp tục kiểm tra ở lần sau.
    } finally {
      _checking = false;
    }
  }

  Future<void> _cancel() async {
    if (_cancelling) return;
    setState(() => _cancelling = true);
    try {
      await _payosService.cancelWalletTopUp(widget.checkout.orderCode);
      if (mounted) Navigator.of(context).pop(false);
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
    final qrCode = widget.checkout.qrCode;
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Quét QR để nạp ví',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                'Thanh toán ${_employeeMoney(widget.checkout.amount)}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _walletJadePrimary,
                ),
              ),
              const SizedBox(height: 18),
              if (qrCode != null && qrCode.isNotEmpty)
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(12),
                  child: QrImageView(
                    data: qrCode,
                    version: QrVersions.auto,
                    size: 220,
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Icon(Icons.qr_code_2_rounded, size: 96),
                ),
              const SizedBox(height: 14),
              const Text(
                'Mã QR sẽ tự đóng khi thanh toán thành công và ví được cộng tiền.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _cancelling ? null : _cancel,
                      child: const Text('Hủy'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _walletJadePrimary,
                        foregroundColor: Colors.white,
                      ),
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
                      icon: const Icon(Icons.open_in_new_rounded),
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

String _employeeMoney(num value) {
  final rounded = value.round();
  final formatted = rounded.abs().toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]}.',
  );
  return '${rounded < 0 ? '-' : ''}$formattedđ';
}

Future<void> showInsufficientReconciliationWalletDialog(
  BuildContext context, {
  required double balance,
  required double requiredAmount,
  required bool isDelivery,
  String? orderCode,
}) async {
  final shortfall = (requiredAmount - balance).clamp(0, double.infinity);
  final openTopUp = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(
        Icons.account_balance_wallet_outlined,
        color: AppColors.error,
        size: 38,
      ),
      title: const Text('Số dư ví đối soát không đủ'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isDelivery
                ? 'Đơn ${orderCode ?? ''} cần trừ ${_employeeMoney(requiredAmount)} tiền COD từ ví đối soát để chuyển cho người gửi.'
                : 'Đơn ${orderCode ?? ''} cần trừ ${_employeeMoney(requiredAmount)} phí vận chuyển từ ví đối soát khi xác nhận lấy hàng.',
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.error.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Số dư hiện tại: ${_employeeMoney(balance)}',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  'Cần nạp thêm: ${_employeeMoney(shortfall)}',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.error,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Đóng'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _walletJadePrimary,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          icon: const Icon(Icons.qr_code_2_rounded, size: 18),
          label: const Text('Nạp tiền ví'),
        ),
      ],
    ),
  );
  if (openTopUp == true && context.mounted) {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EmployeeWalletScreen(
          showAppBar: true,
          isDeliveryOverride: isDelivery,
        ),
      ),
    );
  }
}

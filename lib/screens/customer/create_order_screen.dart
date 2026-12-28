import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/currency_input_formatter.dart';
import '../../services/customer_auth_service.dart';
import '../../services/order_service.dart';
import '../../widgets/address_input.dart';
import '../shared/support_chat_screen.dart';
import 'widgets/customer_design.dart';
import 'invoice_preview_screen.dart';

class CreateOrderScreen extends StatefulWidget {
  const CreateOrderScreen({super.key, this.initialOrder, this.orderService});

  final Map<String, dynamic>? initialOrder;
  final OrderService? orderService;

  @override
  State<CreateOrderScreen> createState() => _CreateOrderScreenState();
}

class _CreateOrderScreenState extends State<CreateOrderScreen> {
  final _formKey = GlobalKey<FormState>();
  final _senderName = TextEditingController(text: 'Nguyễn Minh Anh');
  final _senderPhone = TextEditingController(text: '090 123 4567');
  final _senderAddress = TextEditingController(
    text: '12 Nguyễn Huệ, Bến Nghé, Quận 1, TP.HCM',
  );
  final _receiverName = TextEditingController();
  final _receiverPhone = TextEditingController();
  final _receiverAddress = TextEditingController();
  final _weight = TextEditingController(text: '1');
  final _codAmount = TextEditingController();
  final _note = TextEditingController();

  bool _cod = false;
  String _paymentMethod = 'TIEN_MAT';
  bool _isLoading = false;
  bool _calculatingFee = false;
  bool _feeCalculated = false;
  String? _feeError;
  bool _truckDelivery = false;
  double? _quotedDistanceKm;
  double? _senderLatitude;
  double? _senderLongitude;
  late final OrderService _orderService;

  int _shippingFee = 0;
  Timer? _feeDebounce;
  int _feeRequestVersion = 0;

  final _voucherController = TextEditingController();
  String? _appliedVoucherCode;
  int _voucherDiscount = 0;
  double? _voucherPercent;
  bool _applyingVoucher = false;

  int get _finalShippingFee =>
      (_shippingFee - _voucherDiscount).clamp(0, _shippingFee);

  @override
  void initState() {
    super.initState();
    _orderService = widget.orderService ?? OrderService();
    final customer = CustomerAuthService.currentCustomer;
    _senderName.text = customer?['ho_ten'] as String? ?? '';
    _senderPhone.text = customer?['so_dien_thoai'] as String? ?? '';
    final savedAddress = (customer?['dia_chi'] as String? ?? '').trim();
    // Không dùng các giá trị thử như "aa" làm địa chỉ lấy hàng mặc định.
    _senderAddress.text =
        RegExp(r'^a{1,4}$', caseSensitive: false).hasMatch(savedAddress)
        ? ''
        : savedAddress;
    final previous = widget.initialOrder;
    if (previous != null) {
      String text(String key, [String fallback = '']) =>
          previous[key]?.toString() ?? fallback;
      double? number(String key) => double.tryParse(text(key));
      _senderName.text = text('nguoi_gui_ten', _senderName.text);
      _senderPhone.text = text('nguoi_gui_sdt', _senderPhone.text);
      _senderAddress.text = text('nguoi_gui_dia_chi', _senderAddress.text);
      _receiverName.text = text('nguoi_nhan_ten');
      _receiverPhone.text = text('nguoi_nhan_sdt');
      _receiverAddress.text = text('nguoi_nhan_dia_chi');
      final weight = number('can_nang');
      _weight.text = weight != null && weight.isFinite && weight > 0
          ? weight.toString()
          : '1';
      final cod = number('cod') ?? 0;
      _cod = cod.isFinite && cod > 0;
      _codAmount.text = _cod ? VndCurrencyInputFormatter.formatInt(cod.round()) : '';
      final payment = text('phuong_thuc_thanh_toan');
      _paymentMethod = payment == 'VI' ? 'VI' : 'TIEN_MAT';
      final note = text('ghi_chu');
      // Lý do hủy của hệ thống không phải ghi chú gửi cho tài xế đơn mới.
      _note.text = note.trimLeft().startsWith('Hệ thống hủy:') ? '' : note;
      final latitude = number('nguoi_gui_vi_do');
      final longitude = number('nguoi_gui_kinh_do');
      if (latitude != null && latitude.isFinite && latitude.abs() <= 90 &&
          longitude != null && longitude.isFinite && longitude.abs() <= 180) {
        _senderLatitude = latitude;
        _senderLongitude = longitude;
      }
      // Chỉ sao chép thông tin, không dùng lại phí/voucher/trạng thái đơn cũ.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scheduleAutomaticFeeCalculation(immediately: true);
      });
    }
  }

  Future<void> _applyVoucherCode(String rawCode) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) {
      _showError('Vui lòng nhập mã voucher.');
      return;
    }
    if (!_feeCalculated || _shippingFee <= 0) {
      _showError('Vui lòng nhập địa chỉ để tính cước trước khi áp dụng voucher.');
      return;
    }
    setState(() => _applyingVoucher = true);
    try {
      final result = await _orderService.previewVoucher(
        code: code,
        shippingFee: _shippingFee.toDouble(),
      );
      if (!mounted) return;
      setState(() {
        _appliedVoucherCode = '${result['ma_voucher'] ?? code}';
        _voucherController.text = _appliedVoucherCode!;
        _voucherDiscount = (result['tien_giam'] as num?)?.round() ?? 0;
        _voucherPercent = (result['phan_tram_giam'] as num?)?.toDouble();
      });
      AppNotice.show(context,
        AppSnackBar(
          content: Text(
            'Đã áp dụng mã $_appliedVoucherCode (-${_money(_voucherDiscount)})',
          ),
        ),
      );
    } on OrderServiceException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _applyingVoucher = false);
    }
  }

  void _clearVoucher() {
    setState(() {
      _appliedVoucherCode = null;
      _voucherDiscount = 0;
      _voucherPercent = null;
      _voucherController.clear();
    });
  }

  @override
  void dispose() {
    _feeDebounce?.cancel();
    for (final controller in [
      _senderName,
      _senderPhone,
      _senderAddress,
      _receiverName,
      _receiverPhone,
      _receiverAddress,
      _weight,
      _codAmount,
      _note,
      _voucherController,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String _money(int value) {
    final text = value.toString();
    return '${text.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')}đ';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (!_feeCalculated && !await _calculateFee()) return;
    setState(() => _isLoading = true);
    try {
      final order = await _orderService.createOrder(
        senderName: _senderName.text,
        senderPhone: _senderPhone.text,
        senderAddress: _senderAddress.text,
        receiverName: _receiverName.text,
        receiverPhone: _receiverPhone.text,
        receiverAddress: _receiverAddress.text,
        weight: double.parse(_weight.text),
        itemValue: 0,
        shippingFee: _shippingFee.toDouble(),
        cod: _cod
            ? VndCurrencyInputFormatter.parseAmount(_codAmount.text).toDouble()
            : 0,
        paymentMethod: _paymentMethod,
        note: _note.text,
        senderLatitude: _senderLatitude,
        senderLongitude: _senderLongitude,
      );
      if (_appliedVoucherCode != null && order['id'] != null) {
        try {
          final applied = await _orderService.applyVoucherToOrder(
            orderId: (order['id'] as num).toInt(),
            code: _appliedVoucherCode!,
          );
          if (applied['phi_van_chuyen'] != null) {
            order['phi_van_chuyen'] = applied['phi_van_chuyen'];
          }
          order['ma_voucher'] = applied['ma_voucher'];
          order['tien_giam_voucher'] = applied['tien_giam_voucher'];
        } on OrderServiceException catch (e) {
          if (mounted) _showError('Đơn đã tạo nhưng không áp được voucher: ${e.message}');
        }
      }
      if (!mounted) return;
      _showSuccess(order);
    } on OrderServiceException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<bool> _calculateFee({bool showError = true}) async {
    if (_senderAddress.text.trim().isEmpty ||
        _receiverAddress.text.trim().isEmpty) {
      _showError('Vui lòng nhập đầy đủ địa chỉ gửi và nhận trước.');
      return false;
    }
    final requestVersion = _feeRequestVersion;
    setState(() => _calculatingFee = true);
    try {
      final quote = await _orderService.calculateShippingQuote(
        senderAddress: _senderAddress.text,
        receiverAddress: _receiverAddress.text,
        weight: double.tryParse(_weight.text) ?? 0,
        senderLatitude: _senderLatitude,
        senderLongitude: _senderLongitude,
      );
      if (!mounted || requestVersion != _feeRequestVersion) return false;
      setState(() {
        _shippingFee = quote.shippingFee.round();
        _feeCalculated = true;
        _feeError = null;
        _truckDelivery = quote.vehicle == 'XE_TAI';
        _quotedDistanceKm = quote.distanceKm;
      });
      if (_appliedVoucherCode != null) {
        await _applyVoucherCode(_appliedVoucherCode!);
      }
      return true;
    } on OrderServiceException catch (error) {
      if (mounted && requestVersion == _feeRequestVersion) {
        setState(() => _feeError = error.message);
        if (showError) _showError(error.message);
      }
      return false;
    } catch (_) {
      if (mounted && requestVersion == _feeRequestVersion) {
        const message = 'Chưa tính được phí do lỗi kết nối. Hãy thử lại.';
        setState(() => _feeError = message);
        if (showError) _showError(message);
      }
      return false;
    } finally {
      if (mounted && requestVersion == _feeRequestVersion) {
        setState(() => _calculatingFee = false);
      }
    }
  }

  void _invalidateFee() {
    _feeRequestVersion++;
    if (!_feeCalculated && _shippingFee == 0 && !_calculatingFee) return;
    setState(() {
      _feeCalculated = false;
      _shippingFee = 0;
      _voucherDiscount = 0;
      _truckDelivery = false;
      _quotedDistanceKm = null;
      _calculatingFee = false;
      _feeError = null;
    });
  }

  void _scheduleAutomaticFeeCalculation({bool immediately = false}) {
    _invalidateFee();
    _feeDebounce?.cancel();
    if (_senderAddress.text.trim().isEmpty ||
        _receiverAddress.text.trim().isEmpty) {
      return;
    }
    if (immediately) {
      _calculateFee(showError: false);
    } else {
      _feeDebounce = Timer(
        const Duration(milliseconds: 900),
        () => _calculateFee(showError: false),
      );
    }
  }

  void _showSuccess(Map<String, dynamic> order) {
    final trackingCode = order['ma_van_don'] as String;
    final distance = ((order['khoang_cach_km'] as num?)?.toDouble() ?? 0)
        .toStringAsFixed(2)
        .replaceFirst('.', ',');
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: Color(0xFFE7F8F4),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: AppColors.primary,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Tạo đơn hàng thành công!',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Mã vận đơn của bạn: $trackingCode',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Khoảng cách: $distance km',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Phí vận chuyển: ${_money(((order['phi_van_chuyen'] as num?)?.round() ?? _shippingFee))}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            if (order['phuong_tien'] == 'XE_TAI') ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(
                      this.context,
                      MaterialPageRoute(
                        builder: (_) => InvoicePreviewScreen(order: order),
                      ),
                    );
                  },
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Xem / In hóa đơn'),
                ),
              ),
              const SizedBox(height: 10),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.pop(this.context, true);
                },
                child: const Text('Về trang chủ'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showError(String message) {
    AppNotice.show(context,
      AppSnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTintSoft = Color(0xFFF2FAFA);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _inkPrimary = Color(0xFF0F2421);
  static const _inkSecondary = Color(0xFF4A6360);

  Widget _submitButton({required bool compact}) {
    final onPressed = _isLoading || _calculatingFee ? null : _submit;
    final label = _isLoading
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : const Text(
            'Tạo đơn',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          );
    final style = FilledButton.styleFrom(
      backgroundColor: _jadePrimary,
      foregroundColor: Colors.white,
      shape: const StadiumBorder(),
      elevation: 0,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 20 : 26,
        vertical: 14,
      ),
    );
    return FilledButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
      iconAlignment: IconAlignment.end,
      label: label,
      style: style,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF0A1413) : _jadeTintSoft;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark
        ? const Color(0xFF1F3834)
        : _jadeBorder.withValues(alpha: .85);
    final inkPrimary = isDark ? const Color(0xFFF1FAF9) : _inkPrimary;
    final inkSecondary = isDark ? const Color(0xFF93B3AE) : _inkSecondary;
    final jadeText = isDark ? _jadeBright : _jadePrimary;
    final topPad = MediaQuery.paddingOf(context).top;
    final compactBottomBar = MediaQuery.sizeOf(context).width < 420;

    return Scaffold(
      backgroundColor: pageBg,
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 120),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Contextual Jade Header + 3-Step Indicator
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
                              topPad + 12,
                              16,
                              22,
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Material(
                                      color: Colors.white.withValues(
                                        alpha: .15,
                                      ),
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        onTap: () =>
                                            Navigator.of(context).maybePop(),
                                        customBorder: const CircleBorder(),
                                        child: const SizedBox(
                                          width: 38,
                                          height: 38,
                                          child: Icon(
                                            Icons.arrow_back_rounded,
                                            size: 20,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    const Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Tạo đơn hàng',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 20,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.25,
                                              height: 1.15,
                                            ),
                                          ),
                                          Text(
                                            'Giao nhanh, an tâm mọi hành trình',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Tooltip(
                                      message: 'Hỗ trợ CSKH',
                                      child: Material(
                                        color: Colors.white.withValues(
                                          alpha: .15,
                                        ),
                                        shape: const CircleBorder(),
                                        child: InkWell(
                                          onTap: () =>
                                              Navigator.of(context).push(
                                                PageRouteBuilder<void>(
                                                  transitionDuration:
                                                      const Duration(
                                                        milliseconds: 220,
                                                      ),
                                                  reverseTransitionDuration:
                                                      const Duration(
                                                        milliseconds: 180,
                                                      ),
                                                  pageBuilder: (_, _, _) =>
                                                      const SupportChatScreen(),
                                                  transitionsBuilder:
                                                      (
                                                        _,
                                                        animation,
                                                        _,
                                                        child,
                                                      ) => FadeTransition(
                                                        opacity:
                                                            CurvedAnimation(
                                                              parent: animation,
                                                              curve:
                                                                  Curves.easeOut,
                                                            ),
                                                        child: child,
                                                      ),
                                                ),
                                              ),
                                          customBorder: const CircleBorder(),
                                          child: const SizedBox(
                                            width: 38,
                                            height: 38,
                                            child: Icon(
                                              Icons.headset_mic_outlined,
                                              size: 20,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 10),
                                  child: Row(
                                    children: [
                                      _ProgressStep(
                                        number: '1',
                                        label: 'Thông tin',
                                        active: true,
                                      ),
                                      Expanded(
                                        child: Padding(
                                          padding: EdgeInsets.only(bottom: 18),
                                          child: Divider(
                                            color: Colors.white38,
                                            thickness: 1.5,
                                          ),
                                        ),
                                      ),
                                      _ProgressStep(
                                        number: '2',
                                        label: 'Xác nhận',
                                      ),
                                      Expanded(
                                        child: Padding(
                                          padding: EdgeInsets.only(bottom: 18),
                                          child: Divider(
                                            color: Colors.white38,
                                            thickness: 1.5,
                                          ),
                                        ),
                                      ),
                                      _ProgressStep(
                                        number: '3',
                                        label: 'Hoàn tất',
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

                  // Form Sections
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SectionCard(
                          icon: Icons.person_pin_circle_outlined,
                          title: 'Thông tin người gửi',
                          subtitle: 'Địa chỉ lấy hàng',
                          child: Column(
                            children: [
                              _Input(
                                controller: _senderName,
                                label: 'Họ và tên',
                                icon: Icons.person_outline,
                                validator: _required,
                              ),
                              const SizedBox(height: 12),
                              _Input(
                                controller: _senderPhone,
                                label: 'Số điện thoại',
                                icon: Icons.phone_outlined,
                                keyboardType: TextInputType.phone,
                                validator: _required,
                              ),
                              const SizedBox(height: 12),
                              AddressInput(
                                controller: _senderAddress,
                                label: 'Địa chỉ lấy hàng',
                                hint: 'Chọn hoặc nhập địa chỉ lấy hàng',
                                includeSubArea: false,
                                allowCurrentLocation: true,
                                onCurrentLocationSelected:
                                    (latitude, longitude) {
                                      _senderLatitude = latitude;
                                      _senderLongitude = longitude;
                                    },
                                onAddressChanged: () {
                                  _senderLatitude = null;
                                  _senderLongitude = null;
                                  _scheduleAutomaticFeeCalculation();
                                },
                                onAddressSelected: () =>
                                    _scheduleAutomaticFeeCalculation(
                                      immediately: true,
                                    ),
                                validator: _required,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _SectionCard(
                          icon: Icons.location_on_outlined,
                          title: 'Thông tin người nhận',
                          subtitle: 'Địa chỉ giao hàng',
                          child: Column(
                            children: [
                              _Input(
                                controller: _receiverName,
                                label: 'Họ và tên người nhận',
                                hint: 'Nhập tên người nhận',
                                icon: Icons.person_outline,
                                validator: _required,
                              ),
                              const SizedBox(height: 12),
                              _Input(
                                controller: _receiverPhone,
                                label: 'Số điện thoại',
                                hint: 'Nhập số điện thoại',
                                icon: Icons.phone_outlined,
                                keyboardType: TextInputType.phone,
                                validator: _required,
                              ),
                              const SizedBox(height: 12),
                              AddressInput(
                                controller: _receiverAddress,
                                label: 'Địa chỉ giao hàng',
                                hint: 'Số nhà, tên đường, phường/xã...',
                                includeSubArea: false,
                                onAddressChanged:
                                    _scheduleAutomaticFeeCalculation,
                                onAddressSelected: () =>
                                    _scheduleAutomaticFeeCalculation(
                                      immediately: true,
                                    ),
                                validator: _required,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _SectionCard(
                          icon: Icons.inventory_2_outlined,
                          title: 'Thông tin kiện hàng',
                          subtitle: 'Mô tả hàng cần giao',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _Input(
                                controller: _weight,
                                label: 'Khối lượng (kg)',
                                icon: Icons.scale_outlined,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'[\d.]'),
                                  ),
                                ],
                                onChanged: (_) =>
                                    _scheduleAutomaticFeeCalculation(),
                                validator: (value) {
                                  final weight = double.tryParse(
                                    value ?? '',
                                  );
                                  return weight == null || weight <= 0
                                      ? 'Phải > 0'
                                      : null;
                                },
                              ),
                              const SizedBox(height: 12),
                              _Input(
                                controller: _note,
                                label: 'Ghi chú cho tài xế',
                                hint: 'Ví dụ: Hàng dễ vỡ, gọi trước khi giao...',
                                icon: Icons.notes_outlined,
                                maxLines: 2,
                              ),
                              const SizedBox(height: 10),
                              Divider(
                                height: 1,
                                color: cardBorder.withValues(alpha: .7),
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  'Thu hộ tiền (COD)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: inkPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  'Tài xế thu tiền khi giao hàng',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: inkSecondary,
                                  ),
                                ),
                                value: _cod,
                                activeTrackColor: _jadePrimary,
                                onChanged: (value) =>
                                    setState(() => _cod = value),
                              ),
                              if (_cod) ...[
                                const SizedBox(height: 4),
                                _Input(
                                  controller: _codAmount,
                                  label: 'Số tiền cần thu hộ (đ)',
                                  hint: 'VD: 150.000',
                                  icon: Icons.payments_outlined,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: const [
                                    VndCurrencyInputFormatter(),
                                  ],
                                  validator: (value) {
                                    if (!_cod) return null;
                                    final amount =
                                        VndCurrencyInputFormatter.parseAmount(
                                          value ?? '',
                                        );
                                    return amount <= 0
                                        ? 'Số tiền COD phải lớn hơn 0'
                                        : null;
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _SectionCard(
                          icon: Icons.payments_outlined,
                          title: 'Thanh toán phí vận chuyển',
                          subtitle: 'Chọn cách thanh toán cho đơn hàng này',
                          child: Column(
                            children: [
                              _paymentOptionTile(
                                value: 'TIEN_MAT',
                                title: 'Tiền mặt',
                                subtitle:
                                    'Thanh toán khi shipper đến lấy hàng',
                                icon: Icons.payments_outlined,
                                isDark: isDark,
                                cardBg: cardBg,
                                cardBorder: cardBorder,
                                inkPrimary: inkPrimary,
                                inkSecondary: inkSecondary,
                                jadeText: jadeText,
                              ),
                              const SizedBox(height: 10),
                              _paymentOptionTile(
                                value: 'VI',
                                title: 'Thanh toán bằng ví',
                                subtitle: 'Trừ phí vận chuyển ngay khi tạo đơn',
                                icon: Icons.account_balance_wallet_outlined,
                                isDark: isDark,
                                cardBg: cardBg,
                                cardBorder: cardBorder,
                                inkPrimary: inkPrimary,
                                inkSecondary: inkSecondary,
                                jadeText: jadeText,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildVoucherPanel(context),
                        const SizedBox(height: 16),
                        _SummaryCard(
                          shippingFee: _shippingFee,
                          voucherCode: _appliedVoucherCode,
                          voucherDiscount: _voucherDiscount,
                          codFee: 0,
                          money: _money,
                          feeCalculated: _feeCalculated,
                          calculating: _calculatingFee,
                          truckDelivery: _truckDelivery,
                          distanceKm: _quotedDistanceKm,
                          weight: double.tryParse(_weight.text) ?? 0,
                          paymentMethod: _paymentMethod,
                          feeError: _feeError,
                          onRetry: _calculatingFee
                              ? null
                              : () => _calculateFee(showError: true),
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
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: cardBg,
          border: Border(top: BorderSide(color: cardBorder)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: CustomerConstrained(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tổng thanh toán',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: inkSecondary,
                          ),
                        ),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _feeCalculated
                                    ? _money(_finalShippingFee)
                                    : 'Chưa tính phí',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: jadeText,
                                ),
                              ),
                            ),
                            if (_feeCalculated && _voucherDiscount > 0) ...[
                              const SizedBox(width: 8),
                              Text(
                                _money(_shippingFee),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  decoration: TextDecoration.lineThrough,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  _submitButton(compact: compactBottomBar),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _paymentOptionTile({
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isDark,
    required Color cardBg,
    required Color cardBorder,
    required Color inkPrimary,
    required Color inkSecondary,
    required Color jadeText,
  }) {
    final active = _paymentMethod == value;
    final bg = active
        ? (isDark ? _jadePrimary.withValues(alpha: .18) : _jadeTintSoft)
        : cardBg;
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: active ? _jadePrimary : cardBorder,
          width: active ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _paymentMethod = value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: active ? _jadePrimary : inkSecondary,
                    width: 2,
                  ),
                ),
                child: active
                    ? Center(
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: _jadePrimary,
                          ),
                        ),
                      )
                    : null,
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
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12.5, color: inkSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(icon, size: 20, color: active ? jadeText : inkSecondary),
            ],
          ),
        ),
      ),
    );
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Vui lòng nhập thông tin' : null;

  Widget _buildVoucherPanel(BuildContext context) {
    final hasVoucher = _appliedVoucherCode != null && _voucherDiscount > 0;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark
        ? const Color(0xFF1F3834)
        : _jadeBorder.withValues(alpha: .85);
    final subtleBg = isDark ? const Color(0xFF172926) : const Color(0xFFF5F9F9);
    final jadeText = isDark ? _jadeBright : _jadePrimary;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.confirmation_number_outlined,
                color: _jadePrimary,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Voucher giảm giá',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
                ),
              ),
              if (hasVoucher)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '-${_money(_voucherDiscount)}'
                    '${_voucherPercent == null ? '' : ' (${_voucherPercent!.round()}%)'}',
                    style: const TextStyle(
                      color: Color(0xFF059669),
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _voucherController,
                  textCapitalization: TextCapitalization.characters,
                  enabled: !_applyingVoucher,
                  decoration: InputDecoration(
                    hintText: 'Nhập mã voucher...',
                    isDense: true,
                    filled: true,
                    fillColor: subtleBg,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: cardBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: cardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: const BorderSide(color: _jadePrimary),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (hasVoucher)
                OutlinedButton(
                  onPressed: _clearVoucher,
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    foregroundColor: jadeText,
                    side: BorderSide(
                      color: _jadePrimary.withValues(alpha: .45),
                    ),
                  ),
                  child: const Text('Bỏ mã'),
                )
              else
                FilledButton(
                  onPressed: _applyingVoucher
                      ? null
                      : () => _applyVoucherCode(_voucherController.text),
                  style: FilledButton.styleFrom(
                    backgroundColor: _jadePrimary,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  child: _applyingVoucher
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Áp dụng',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
            ],
          ),
        ],
      ),
    );
  }

}

class _ProgressStep extends StatelessWidget {
  const _ProgressStep({
    required this.number,
    required this.label,
    this.active = false,
  });
  final String number;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? Colors.white
                : const Color(0xFF005B4F).withValues(alpha: .8),
            border: active
                ? null
                : Border.all(color: Colors.white.withValues(alpha: .4)),
          ),
          alignment: Alignment.center,
          child: Text(
            number,
            style: TextStyle(
              color: active ? const Color(0xFF00796B) : Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark
        ? const Color(0xFF1F3834)
        : const Color(0xFFCBEAE5).withValues(alpha: .85);
    final iconBg = isDark
        ? const Color(0xFF00796B).withValues(alpha: .2)
        : const Color(0xFFE0F7F4);
    final iconColor = isDark
        ? const Color(0xFF00BFA5)
        : const Color(0xFF00796B);
    final inkPrimary = isDark
        ? const Color(0xFFF1FAF9)
        : const Color(0xFF0F2421);
    final inkSecondary = isDark
        ? const Color(0xFF93B3AE)
        : const Color(0xFF4A6360);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cardBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: inkPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12.5, color: inkSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _Input extends StatelessWidget {
  const _Input({
    required this.controller,
    required this.label,
    required this.icon,
    this.hint,
    this.maxLines = 1,
    this.keyboardType,
    this.validator,
    this.inputFormatters,
    this.onChanged,
  });
  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData icon;
  final int maxLines;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fillColor = isDark ? const Color(0xFF172926) : const Color(0xFFF5F9F9);
    final borderColor = isDark
        ? const Color(0xFF1F3834)
        : const Color(0xFFCBEAE5);
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 19, color: const Color(0xFF00796B)),
        alignLabelWithHint: maxLines > 1,
        filled: true,
        fillColor: fillColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF00796B), width: 1.5),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.shippingFee,
    required this.codFee,
    required this.money,
    required this.feeCalculated,
    required this.calculating,
    required this.truckDelivery,
    required this.distanceKm,
    required this.weight,
    required this.paymentMethod,
    required this.feeError,
    required this.onRetry,
    this.voucherCode,
    this.voucherDiscount = 0,
  });
  final int shippingFee;
  final String? voucherCode;
  final int voucherDiscount;
  final int codFee;
  final String Function(int) money;
  final bool feeCalculated;
  final bool calculating;
  final bool truckDelivery;
  final double? distanceKm;
  final double weight;
  final String paymentMethod;
  final String? feeError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark
        ? const Color(0xFF00796B).withValues(alpha: .16)
        : const Color(0xFFE0F7F4).withValues(alpha: .72);
    final border = const Color(0xFF00796B).withValues(alpha: isDark ? .4 : .25);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.receipt_long_outlined, color: AppColors.primary),
              const SizedBox(width: 10),
              Text(
                'Chi phí dự kiến',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _priceRow(
            'Phí vận chuyển',
            feeCalculated ? money(shippingFee) : 'Chưa tính',
          ),
          if (feeCalculated && voucherCode != null && voucherDiscount > 0) ...[
            const SizedBox(height: 8),
            _priceRow(
              'Giảm giá ($voucherCode)',
              '-${money(voucherDiscount)}',
            ),
            const SizedBox(height: 8),
            _priceRow(
              'Còn phải trả',
              money((shippingFee - voucherDiscount).clamp(0, shippingFee)),
            ),
          ],
          if (feeCalculated && distanceKm != null) ...[
            const SizedBox(height: 8),
            _priceRow(
              'Khoảng cách',
              '${distanceKm!.toStringAsFixed(2).replaceFirst('.', ',')} km',
            ),
            const SizedBox(height: 8),
            _priceRow(
              'Cân nặng tính phí',
              weight < 1 ? 'Không tính thêm' : '${weight.floor()} kg',
            ),
          ],
          if (codFee > 0) ...[
            const SizedBox(height: 8),
            _priceRow('Phí thu hộ', money(codFee)),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(),
          ),
          _priceRow(
            'Tổng cộng',
            feeCalculated ? money(shippingFee + codFee) : 'Chưa tính',
            strong: true,
          ),
          const SizedBox(height: 8),
          _priceRow(
            'Thanh toán',
            paymentMethod == 'VI' ? 'Trừ ví ngay' : 'Tiền mặt khi lấy hàng',
          ),
          if (calculating) ...[
            const SizedBox(height: 12),
            const Center(
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Đang tự động tính quãng đường và phí...',
              style: TextStyle(fontSize: 11),
            ),
          ],
          if (!calculating && !feeCalculated && feeError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_searching_rounded,
                    size: 19,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Chưa tính được phí. Chọn Tỉnh/Thành, Phường/Xã rồi thử lại.',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(onPressed: onRetry, child: const Text('Tính lại')),
                ],
              ),
            ),
          ],
          if (!truckDelivery) ...[
            const SizedBox(height: 10),
            Text(
              'Phí giao gần gồm phí theo km và phí khối lượng.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _priceRow(String label, String value, {bool strong = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: strong ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: strong ? 18 : 14,
              fontWeight: FontWeight.bold,
              color: strong ? AppColors.primary : null,
            ),
          ),
        ),
      ],
    );
  }
}

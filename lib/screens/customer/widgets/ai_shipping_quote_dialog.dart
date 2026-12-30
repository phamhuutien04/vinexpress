import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/utils/ai_shipping_quote_intent.dart';
import '../../../services/order_service.dart';
import '../../../widgets/address_input.dart';

class QuoteLocationException implements Exception {
  const QuoteLocationException(this.message);
  final String message;
}

typedef QuoteCoordinates = ({double latitude, double longitude});

Future<QuoteCoordinates> readCurrentQuoteLocation() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const QuoteLocationException(
      'Hãy bật vị trí trên thiết bị để tính từ vị trí hiện tại.',
    );
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission != LocationPermission.always &&
      permission != LocationPermission.whileInUse) {
    throw const QuoteLocationException(
      'Chưa có quyền lấy vị trí. Hãy cho phép vị trí hoặc chuyển sang nhập địa chỉ lấy hàng.',
    );
  }
  final position = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 20),
    ),
  );
  if (!position.latitude.isFinite ||
      position.latitude.abs() > 90 ||
      !position.longitude.isFinite ||
      position.longitude.abs() > 180 ||
      position.timestamp.isBefore(
        DateTime.now().subtract(const Duration(minutes: 2)),
      )) {
    throw const QuoteLocationException(
      'Chưa lấy được vị trí mới. Vui lòng thử lại hoặc nhập địa chỉ lấy hàng.',
    );
  }
  return (latitude: position.latitude, longitude: position.longitude);
}

class AiShippingQuoteDialog extends StatefulWidget {
  const AiShippingQuoteDialog({
    super.key,
    required this.draft,
    this.service,
    this.readLocation,
  });
  final AiShippingQuoteDraft draft;
  final OrderService? service;
  final Future<QuoteCoordinates> Function()? readLocation;
  @override
  State<AiShippingQuoteDialog> createState() => _AiShippingQuoteDialogState();
}

class _AiShippingQuoteDialogState extends State<AiShippingQuoteDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _sender, _receiver, _weight;
  late bool _useCurrent;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sender = TextEditingController(text: widget.draft.senderAddress);
    _receiver = TextEditingController(text: widget.draft.receiverAddress);
    _weight = TextEditingController(text: widget.draft.weight);
    _useCurrent = widget.draft.useCurrentLocation;
  }

  @override
  void dispose() {
    _sender.dispose();
    _receiver.dispose();
    _weight.dispose();
    super.dispose();
  }

  Future<void> _calculate() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final location = _useCurrent
          ? await (widget.readLocation ?? readCurrentQuoteLocation)()
          : null;
      final weight = double.parse(_weight.text.replaceAll(',', '.'));
      final receiver = _receiver.text.trim();
      final sender = _useCurrent
          ? 'Vị trí hiện tại vừa lấy trên thiết bị'
          : _sender.text.trim();
      final quote = await (widget.service ?? OrderService())
          .calculateFreshShippingQuote(
            senderAddress: sender,
            receiverAddress: receiver,
            weight: weight,
            senderLatitude: location?.latitude,
            senderLongitude: location?.longitude,
          );
      if (!mounted) return;
      final now = DateTime.now();
      final price = quote.shippingFee.round().toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]}.',
      );
      Navigator.pop(
        context,
        'Kết quả tính cước mới lúc ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:\n'
        '• Điểm lấy: $sender.\n• Điểm giao: $receiver.\n'
        '• Khối lượng: $weight kg.\n• Quãng đường: ${quote.distanceKm.toStringAsFixed(2)} km.\n'
        '• Hình thức: ${quote.vehicle == 'XE_MAY' ? 'Giao gần bằng xe máy' : 'Giao xa bằng xe tải'}.\n'
        '• Phí vận chuyển dự kiến: $price'
        'đ.\n'
        'Đã dùng biểu phí vừa tra cứu. Chưa áp dụng voucher; tiền COD là khoản thu hộ riêng. '
        'Không sử dụng địa chỉ hồ sơ hoặc giá trong hội thoại cũ.',
      );
    } on QuoteLocationException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on OrderServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Chưa lấy được vị trí, tuyến đường hoặc biểu phí mới. Hãy thử lại hoặc nhập địa chỉ lấy hàng.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Tính cước theo thông tin mới'),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: AbsorbPointer(
          absorbing: _busy,
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Xác nhận điểm giao và khối lượng. Vị trí chỉ được lấy khi bạn bấm tính cước, không dùng địa chỉ cũ.',
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Lấy từ vị trí hiện tại'),
                  value: _useCurrent,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                          _useCurrent = value;
                          _error = null;
                        }),
                ),
                if (!_useCurrent) ...[
                  AddressInput(
                    controller: _sender,
                    label: 'Địa chỉ lấy hàng',
                    hint: 'Nhập điểm lấy hàng cho lần tính này',
                    includeSubArea: false,
                    validator: (v) => (v ?? '').trim().isEmpty
                        ? 'Nhập địa chỉ lấy hàng'
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],
                AddressInput(
                  controller: _receiver,
                  label: 'Địa chỉ giao hàng',
                  hint: 'Số nhà, đường, phường/xã, tỉnh/thành',
                  includeSubArea: false,
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Nhập địa chỉ giao hàng'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _weight,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Khối lượng (kg)',
                    prefixIcon: Icon(Icons.scale_outlined),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                  ],
                  validator: (value) {
                    final n = double.tryParse(
                      (value ?? '').replaceAll(',', '.'),
                    );
                    return n == null || !n.isFinite || n <= 0
                        ? 'Nhập khối lượng lớn hơn 0'
                        : null;
                  },
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Row(
                      children: [
                        SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Đang lấy vị trí, tuyến đường và biểu phí mới...',
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _busy ? null : _calculate,
          child: const Text('Tính cước mới'),
        ),
      ],
    ),
  );
}

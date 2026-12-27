import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/warehouse_employee_service.dart';
import 'dots_loading_indicator.dart';

class ParcelScannerPage extends StatefulWidget {
  const ParcelScannerPage({
    super.key,
    this.title = 'Quét mã kiện hàng',
    this.onScanCode,
  });

  final String title;
  final Future<String> Function(String code)? onScanCode;

  @override
  State<ParcelScannerPage> createState() => ParcelScannerPageState();
}

class ParcelScannerPageState extends State<ParcelScannerPage>
    with SingleTickerProviderStateMixin {
  static const _scannerBg = Color(0xFF0B1F1C);
  static const _scannerPanel = Color(0xFF112C28);
  static const _scannerBorder = Color(0xFF1E4640);
  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTintSoft = Color(0xFFF2FAFA);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _inkMutedLight = Color(0xFFC7E8E3);

  bool _handled = false;
  bool _processing = false;
  bool _flashOn = false;
  bool _showManual = false;
  int _successCount = 0;
  final Set<String> _receivedCodes = {};
  String? _statusMessage;
  bool _statusIsError = false;
  String? _lastScannedCode;
  DateTime? _lastScannedAt;
  String? _manualError;
  final _manualController = TextEditingController();
  late final AnimationController _laserController;

  bool get _isContinuous => widget.onScanCode != null;

  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode, BarcodeFormat.code128],
  );

  @override
  void initState() {
    super.initState();
    _laserController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _laserController.dispose();
    _manualController.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _toggleFlash() async {
    try {
      await _controller.toggleTorch();
      if (mounted) setState(() => _flashOn = !_flashOn);
    } catch (_) {
      // Một số thiết bị web/desktop không có đèn flash.
    }
  }

  Future<void> _switchCamera() async {
    try {
      await _controller.switchCamera();
    } catch (_) {}
  }

  Future<void> _handleCode(String rawCode, {bool fromManual = false}) async {
    final code = rawCode.trim();
    if (code.isEmpty) return;

    if (!_isContinuous) {
      if (_handled) return;
      _handled = true;
      Navigator.pop(context, code);
      return;
    }

    if (_processing) return;
    final now = DateTime.now();
    if (!fromManual &&
        _lastScannedCode == code &&
        _lastScannedAt != null &&
        now.difference(_lastScannedAt!) < const Duration(milliseconds: 2500)) {
      return;
    }

    _lastScannedCode = code;
    _lastScannedAt = now;
    if (_receivedCodes.contains(code)) {
      setState(() {
        _statusIsError = false;
        _statusMessage = 'Kiện đã nhận trước đó, không nhận thêm lần nữa ($code).';
      });
      return;
    }
    setState(() {
      _processing = true;
      _manualError = null;
    });

    try {
      final msg = await widget.onScanCode!(code);
      if (!mounted) return;
      if (fromManual) _manualController.clear();
      setState(() {
        _successCount++;
        _receivedCodes.add(code);
        _statusIsError = false;
        _statusMessage = '$msg ($code)';
      });
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = error.message;
      });
    } on WarehouseEmployeeException catch (error) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage =
            'Không thể lưu kiện hàng. Kiểm tra kết nối rồi quét lại.';
      });
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  void _submitManualCode() {
    final code = _manualController.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() => _manualError = 'Vui lòng nhập mã kiện hàng hợp lệ.');
      return;
    }
    _handleCode(code, fromManual: true);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return PopScope(
      canPop: !_processing,
      child: Scaffold(
        backgroundColor: _scannerBg,
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Live Camera Feed
            MobileScanner(
              controller: _controller,
              onDetect: (capture) {
                if (capture.barcodes.isEmpty) return;
                final value = capture.barcodes.first.rawValue;
                if (value == null || value.trim().isEmpty) return;
                _handleCode(value);
              },
            ),

            // Subtle dark-jade vignette for contrast
            IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      _scannerBg.withValues(alpha: 0.72),
                      _scannerBg.withValues(alpha: 0.18),
                      _scannerBg.withValues(alpha: 0.18),
                      _scannerBg.withValues(alpha: 0.82),
                    ],
                    stops: const [0.0, 0.22, 0.68, 1.0],
                  ),
                ),
              ),
            ),

            // Contextual Task Header
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: _scannerBg.withValues(alpha: 0.92),
                  border: const Border(
                    bottom: BorderSide(color: _scannerBorder),
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Material(
                          color: _scannerPanel,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: () => Navigator.of(context).maybePop(),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _scannerBorder),
                              ),
                              child: const Icon(
                                Icons.arrow_back_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                _isContinuous
                                    ? 'Lưu ngay • Đã quét $_successCount kiện'
                                    : 'Hỗ trợ QR vận đơn & mã vạch',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _inkMutedLight,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (_isContinuous) ...[
                          FilledButton(
                            onPressed: _processing
                                ? null
                                : () => Navigator.of(context).maybePop(),
                            style: FilledButton.styleFrom(
                              backgroundColor: _jadeBright,
                              foregroundColor: _scannerBg,
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Xong',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Material(
                          color: _flashOn ? _jadePrimary : _scannerPanel,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: _toggleFlash,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              height: 40,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _flashOn
                                      ? _jadeBright
                                      : _scannerBorder,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _flashOn
                                        ? Icons.flashlight_on_rounded
                                        : Icons.flashlight_off_rounded,
                                    size: 18,
                                    color: _flashOn
                                        ? Colors.white
                                        : _jadeBright,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _flashOn ? 'Đang bật' : 'Đèn',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Continuous Scan Live Status Banner
            if (_isContinuous && (_processing || _statusMessage != null))
              Positioned(
                top: MediaQuery.paddingOf(context).top + 72,
                left: 16,
                right: 16,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: _processing
                        ? _scannerPanel.withValues(alpha: 0.94)
                        : (_statusIsError
                              ? const Color(0xFF991B1B).withValues(alpha: 0.95)
                              : _jadePrimary.withValues(alpha: 0.95)),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _processing
                          ? _jadeBright
                          : (_statusIsError
                                ? const Color(0xFFFCA5A5)
                                : _jadeBright),
                    ),
                  ),
                  child: Row(
                    children: [
                      if (_processing)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: DotsLoadingIndicator(size: 18, color: _jadeBright),
                        )
                      else
                        Icon(
                          _statusIsError
                              ? Icons.error_outline_rounded
                              : Icons.check_circle_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _processing
                              ? 'Đang xử lý mã kiện hàng...'
                              : _statusMessage!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Center Viewfinder & Instruction Pill
            IgnorePointer(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 70),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _scannerPanel.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _scannerBorder),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.center_focus_strong_rounded,
                              size: 16,
                              color: _jadeBright,
                            ),
                            SizedBox(width: 7),
                            Text(
                              'Đưa mã QR hoặc mã vạch vào giữa khung',
                              style: TextStyle(
                                color: _inkMutedLight,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: 256,
                        height: 256,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _ScannerCornersPainter(
                                  color: _jadeBright,
                                ),
                              ),
                            ),
                            AnimatedBuilder(
                              animation: _laserController,
                              builder: (_, _) {
                                final top = 22 + (_laserController.value * 210);
                                return Positioned(
                                  left: 18,
                                  right: 18,
                                  top: top,
                                  child: Container(
                                    height: 2.5,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          Colors.transparent,
                                          _jadeBright.withValues(alpha: 0.95),
                                          Colors.transparent,
                                        ],
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: _jadeBright.withValues(
                                            alpha: 0.65,
                                          ),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Bottom Action Dock
            Positioned(
              left: 16,
              right: 16,
              bottom: 16 + bottomInset,
              child: SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: _jadeBorder),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.32),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => setState(() {
                                    _showManual = !_showManual;
                                    _manualError = null;
                                  }),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _jadePrimary,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    minimumSize: const Size(0, 46),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.keyboard_alt_outlined,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'Nhập bằng mã',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _switchCamera,
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: _jadeTintSoft,
                                    foregroundColor: _jadeDeep,
                                    side: const BorderSide(color: _jadeBorder),
                                    minimumSize: const Size(0, 46),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.cameraswitch_outlined,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'Đổi camera',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_showManual) ...[
                            const SizedBox(height: 12),
                            const Divider(height: 1, color: _jadeBorder),
                            const SizedBox(height: 10),
                            const Text(
                              'Nhập mã kiện hàng hoặc mã vận đơn',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF4A6360),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _manualController,
                                    autofocus: true,
                                    textCapitalization:
                                        TextCapitalization.characters,
                                    textInputAction: TextInputAction.done,
                                    onSubmitted: (_) => _submitManualCode(),
                                    onChanged: (_) {
                                      if (_manualError != null) {
                                        setState(() => _manualError = null);
                                      }
                                    },
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF0F2421),
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'VD: VEX...',
                                      isDense: true,
                                      filled: true,
                                      fillColor: const Color(0xFFF5F9F9),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 11,
                                          ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: const BorderSide(
                                          color: _jadeBorder,
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: const BorderSide(
                                          color: _jadeBorder,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: const BorderSide(
                                          color: _jadePrimary,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  onPressed: _submitManualCode,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _jadeDeep,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    minimumSize: const Size(0, 44),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: const Text(
                                    'Xác nhận',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_manualError != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                _manualError!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScannerCornersPainter extends CustomPainter {
  const _ScannerCornersPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const len = 28.0;
    const r = 14.0;
    final w = size.width;
    final h = size.height;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(0, len)
        ..lineTo(0, r)
        ..quadraticBezierTo(0, 0, r, 0)
        ..lineTo(len, 0),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(w - len, 0)
        ..lineTo(w - r, 0)
        ..quadraticBezierTo(w, 0, w, r)
        ..lineTo(w, len),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, h - len)
        ..lineTo(0, h - r)
        ..quadraticBezierTo(0, h, r, h)
        ..lineTo(len, h),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(w - len, h)
        ..lineTo(w - r, h)
        ..quadraticBezierTo(w, h, w, h - r)
        ..lineTo(w, h - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScannerCornersPainter oldDelegate) =>
      oldDelegate.color != color;
}

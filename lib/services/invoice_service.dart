import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class InvoiceService {
  InvoiceService._();

  static final PdfColor _brand = PdfColor.fromHex('#00A896');
  static final PdfColor _brandDark = PdfColor.fromHex('#00695C');
  static final PdfColor _brandTint = PdfColor.fromHex('#E8F8F5');
  static final PdfColor _ink = PdfColor.fromHex('#0F172A');
  static final PdfColor _muted = PdfColor.fromHex('#64748B');
  static final PdfColor _border = PdfColor.fromHex('#CBD5E1');
  static final PdfColor _surface = PdfColor.fromHex('#F8FAFC');
  static final PdfColor _codBg = PdfColor.fromHex('#FFF7ED');
  static final PdfColor _codInk = PdfColor.fromHex('#B45309');

  static Future<Uint8List> buildPdf(
    Map<String, dynamic> order, {
    PdfPageFormat format = PdfPageFormat.a4,
  }) async {
    final document = pw.Document(
      title: 'Phiếu gửi hàng ${order['ma_van_don'] ?? ''}',
      author: 'VinExpress',
    );
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
    );

    pw.MemoryImage? logoImage;
    try {
      final logoBytes = await rootBundle.load(
        'assets/icons/vinexpress_logo.png',
      );
      logoImage = pw.MemoryImage(logoBytes.buffer.asUint8List());
    } catch (_) {
      logoImage = null;
    }

    final theme = pw.ThemeData.withFont(base: regular, bold: bold);
    final isCompact = format.width < 460;
    final trackingCode = '${order['ma_van_don'] ?? ''}'.trim();
    final safeBarcodeData = trackingCode.isEmpty ? 'VINEXPRESS' : trackingCode;
    final createdText = _formatDateTime(order['ngay_tao']);
    final serviceType = _serviceTypeLabel(order['phuong_tien']);
    final destinationHub = _extractProvince(
      '${order['nguoi_nhan_dia_chi'] ?? ''}',
    );
    final codAmount = (order['cod'] as num?)?.round() ?? 0;
    final paymentText = _paymentLabel(order['phuong_thuc_thanh_toan']);
    final noteText = _nullableText(
      order['ghi_chu'],
      fallback: 'Không có ghi chú — Vui lòng liên hệ người nhận trước khi giao.',
    );

    final margin = isCompact ? 14.0 : 28.0;

    document.addPage(
      pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.all(margin),
        theme: theme,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.Container(
              decoration: pw.BoxDecoration(
                color: PdfColors.white,
                border: pw.Border.all(color: _brandDark, width: 1.4),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  // 1. HEADER THƯƠNG HIỆU VINEXPRESS
                  _buildHeader(
                    bold: bold,
                    logoImage: logoImage,
                    createdText: createdText,
                    serviceType: serviceType,
                    isCompact: isCompact,
                  ),

                  pw.Padding(
                    padding: pw.EdgeInsets.all(isCompact ? 10 : 16),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        // 2. KHỐI MÃ VẬN ĐƠN + BARCODE + QR + TUYẾN ĐẾN
                        _buildBarcodeBanner(
                          bold: bold,
                          trackingCode: trackingCode,
                          barcodeData: safeBarcodeData,
                          destinationHub: destinationHub,
                          isCompact: isCompact,
                        ),

                        pw.SizedBox(height: isCompact ? 9 : 14),

                        // 3. THÔNG TIN NGƯỜI GỬI & NGƯỜI NHẬN (2 CỘT BẰNG CHIỀU CAO)
                        _buildPartiesTable(
                          bold: bold,
                          senderName: _nullableText(order['nguoi_gui_ten']),
                          senderPhone: _nullableText(order['nguoi_gui_sdt']),
                          senderAddress: _nullableText(
                            order['nguoi_gui_dia_chi'],
                          ),
                          receiverName: _nullableText(order['nguoi_nhan_ten']),
                          receiverPhone: _nullableText(order['nguoi_nhan_sdt']),
                          receiverAddress: _nullableText(
                            order['nguoi_nhan_dia_chi'],
                          ),
                          isCompact: isCompact,
                        ),

                        pw.SizedBox(height: isCompact ? 9 : 14),

                        // 4. THÔNG TIN KIỆN HÀNG & TIỀN THU HỘ (COD) (2 CỘT BẰNG CHIỀU CAO)
                        _buildSpecsAndCodTable(
                          bold: bold,
                          weight: _formatWeight(order['can_nang']),
                          itemValue: _money(order['gia_tri_hang']),
                          shippingFee: _money(order['phi_van_chuyen']),
                          paymentText: paymentText,
                          codAmount: codAmount,
                          isCompact: isCompact,
                        ),

                        pw.SizedBox(height: isCompact ? 9 : 12),

                        // 5. GHI CHÚ GIAO HÀNG
                        _buildNoteStrip(
                          bold: bold,
                          noteText: noteText,
                          isCompact: isCompact,
                        ),

                        pw.SizedBox(height: isCompact ? 9 : 14),

                        // 6. KHU VỰC KÝ NHẬN
                        _buildSignatureRow(bold: bold, isCompact: isCompact),
                      ],
                    ),
                  ),

                  // 7. CHÂN PHIẾU
                  _buildFooter(isCompact: isCompact),
                ],
              ),
            ),
            if (!isCompact) ...[
              pw.SizedBox(height: 12),
              pw.Text(
                '- - - - - - - - - -  Cắt theo đường viền để dán lên kiện hàng  - - - - - - - - - -',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 8, color: _muted),
              ),
            ],
          ],
        ),
      ),
    );

    return document.save();
  }

  static pw.Widget _buildHeader({
    required pw.Font bold,
    required pw.MemoryImage? logoImage,
    required String createdText,
    required String serviceType,
    required bool isCompact,
  }) {
    return pw.Container(
      padding: pw.EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 18,
        vertical: isCompact ? 8 : 13,
      ),
      color: _brandDark,
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(
            child: pw.Row(
              children: [
                if (logoImage != null) ...[
                  pw.Container(
                    width: isCompact ? 26 : 34,
                    height: isCompact ? 26 : 34,
                    padding: const pw.EdgeInsets.all(3),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                      borderRadius: pw.BorderRadius.circular(6),
                    ),
                    child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                  ),
                  pw.SizedBox(width: isCompact ? 7 : 10),
                ],
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'VINEXPRESS',
                      style: pw.TextStyle(
                        font: bold,
                        fontSize: isCompact ? 14 : 18,
                        color: PdfColors.white,
                        letterSpacing: 1.0,
                      ),
                    ),
                    pw.Text(
                      isCompact
                          ? 'CHUYỂN PHÁT NHANH'
                          : 'CHUYỂN PHÁT NHANH TOÀN QUỐC',
                      style: pw.TextStyle(
                        fontSize: isCompact ? 6.5 : 8,
                        color: PdfColor.fromHex('#B2DFDB'),
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Container(
                padding: pw.EdgeInsets.symmetric(
                  horizontal: isCompact ? 7 : 10,
                  vertical: 3,
                ),
                decoration: pw.BoxDecoration(
                  color: _brand,
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Text(
                  isCompact ? 'PHIẾU GỬI HÀNG' : 'PHIẾU GỬI HÀNG • $serviceType',
                  style: pw.TextStyle(
                    font: bold,
                    fontSize: isCompact ? 7.5 : 8.5,
                    color: PdfColors.white,
                  ),
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                'Ngày tạo: $createdText',
                style: pw.TextStyle(
                  fontSize: isCompact ? 7 : 8.5,
                  color: PdfColor.fromHex('#E0F2F1'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildBarcodeBanner({
    required pw.Font bold,
    required String trackingCode,
    required String barcodeData,
    required String? destinationHub,
    required bool isCompact,
  }) {
    return pw.Container(
      padding: pw.EdgeInsets.all(isCompact ? 8 : 13),
      decoration: pw.BoxDecoration(
        color: _brandTint,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: _brand, width: 0.9),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'MÃ VẬN ĐƠN',
                            style: pw.TextStyle(
                              font: bold,
                              fontSize: isCompact ? 7 : 8.5,
                              color: _brandDark,
                              letterSpacing: 0.8,
                            ),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            trackingCode.isEmpty ? '---' : trackingCode,
                            style: pw.TextStyle(
                              font: bold,
                              fontSize: isCompact ? 12 : 16,
                              color: _ink,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (destinationHub != null) ...[
                      pw.SizedBox(width: 6),
                      pw.Container(
                        padding: pw.EdgeInsets.symmetric(
                          horizontal: isCompact ? 6 : 10,
                          vertical: isCompact ? 3 : 4,
                        ),
                        decoration: pw.BoxDecoration(
                          color: _ink,
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: pw.Text(
                          destinationHub.toUpperCase(),
                          style: pw.TextStyle(
                            font: bold,
                            fontSize: isCompact ? 7 : 9,
                            color: PdfColors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                pw.SizedBox(height: isCompact ? 6 : 9),
                pw.Container(
                  padding: pw.EdgeInsets.symmetric(
                    horizontal: isCompact ? 8 : 12,
                    vertical: isCompact ? 5 : 8,
                  ),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(4),
                    border: pw.Border.all(color: _border, width: 0.6),
                  ),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.code128(),
                    data: barcodeData,
                    height: isCompact ? 34 : 46,
                    drawText: false,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: isCompact ? 8 : 14),
          pw.Container(
            padding: pw.EdgeInsets.all(isCompact ? 5 : 8),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _brand, width: 0.8),
            ),
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: barcodeData,
                  width: isCompact ? 60 : 84,
                  height: isCompact ? 60 : 84,
                  drawText: false,
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'Quét mã kiện',
                  style: pw.TextStyle(
                    font: bold,
                    fontSize: isCompact ? 6.5 : 7.5,
                    color: _brandDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildPartiesTable({
    required pw.Font bold,
    required String senderName,
    required String senderPhone,
    required String senderAddress,
    required String receiverName,
    required String receiverPhone,
    required String receiverAddress,
    required bool isCompact,
  }) {
    pw.Widget cellBody({
      required String name,
      required String phone,
      required String address,
      required bool highlightPhone,
    }) {
      return pw.Padding(
        padding: pw.EdgeInsets.all(isCompact ? 7 : 10),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              name,
              style: pw.TextStyle(
                font: bold,
                fontSize: isCompact ? 9 : 11,
                color: _ink,
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              'SĐT: $phone',
              style: pw.TextStyle(
                font: bold,
                fontSize: isCompact ? 8 : 9.5,
                color: highlightPhone ? _brandDark : _muted,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              address,
              style: pw.TextStyle(
                fontSize: isCompact ? 7.5 : 9,
                color: _ink,
                lineSpacing: 2,
              ),
            ),
          ],
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.8),
      columnWidths: const {
        0: pw.FlexColumnWidth(1),
        1: pw.FlexColumnWidth(1),
      },
      children: [
        pw.TableRow(
          children: [
            pw.Container(
              color: _surface,
              padding: pw.EdgeInsets.symmetric(
                horizontal: isCompact ? 7 : 10,
                vertical: isCompact ? 4 : 6,
              ),
              child: pw.Text(
                'TỪ • NGƯỜI GỬI',
                style: pw.TextStyle(
                  font: bold,
                  fontSize: isCompact ? 7.5 : 8.5,
                  color: _brandDark,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            pw.Container(
              color: _brand,
              padding: pw.EdgeInsets.symmetric(
                horizontal: isCompact ? 7 : 10,
                vertical: isCompact ? 4 : 6,
              ),
              child: pw.Text(
                'ĐẾN • NGƯỜI NHẬN',
                style: pw.TextStyle(
                  font: bold,
                  fontSize: isCompact ? 7.5 : 8.5,
                  color: PdfColors.white,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ],
        ),
        pw.TableRow(
          children: [
            cellBody(
              name: senderName,
              phone: senderPhone,
              address: senderAddress,
              highlightPhone: false,
            ),
            cellBody(
              name: receiverName,
              phone: receiverPhone,
              address: receiverAddress,
              highlightPhone: true,
            ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildSpecsAndCodTable({
    required pw.Font bold,
    required String weight,
    required String itemValue,
    required String shippingFee,
    required String? paymentText,
    required int codAmount,
    required bool isCompact,
  }) {
    final hasCod = codAmount > 0;
    final rows = <(String, String)>[
      ('Khối lượng', weight),
      ('Giá trị khai báo', itemValue),
      ('Phí vận chuyển', shippingFee),
      if (paymentText != null) ('Thanh toán cước', paymentText),
    ];

    return pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.8),
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      columnWidths: const {
        0: pw.FlexColumnWidth(6),
        1: pw.FlexColumnWidth(4),
      },
      children: [
        pw.TableRow(
          children: [
            pw.Container(
              color: _surface,
              padding: pw.EdgeInsets.all(isCompact ? 8 : 11),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Text(
                    'THÔNG TIN KIỆN HÀNG',
                    style: pw.TextStyle(
                      font: bold,
                      fontSize: isCompact ? 7.5 : 8.5,
                      color: _brandDark,
                      letterSpacing: 0.5,
                    ),
                  ),
                  pw.SizedBox(height: 5),
                  ...rows.map(
                    (row) => pw.Padding(
                      padding: pw.EdgeInsets.symmetric(
                        vertical: isCompact ? 1.8 : 2.8,
                      ),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            row.$1,
                            style: pw.TextStyle(
                              fontSize: isCompact ? 7.5 : 9,
                              color: _muted,
                            ),
                          ),
                          pw.Text(
                            row.$2,
                            style: pw.TextStyle(
                              font: bold,
                              fontSize: isCompact ? 8 : 9.5,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            pw.Container(
              color: hasCod ? _codBg : _brandTint,
              padding: pw.EdgeInsets.all(isCompact ? 8 : 12),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                mainAxisAlignment: pw.MainAxisAlignment.center,
                children: [
                  pw.Text(
                    'TIỀN THU NGƯỜI NHẬN (COD)',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      font: bold,
                      fontSize: isCompact ? 7 : 8,
                      color: hasCod ? _codInk : _brandDark,
                      letterSpacing: 0.4,
                    ),
                  ),
                  pw.SizedBox(height: isCompact ? 6 : 8),
                  pw.Text(
                    _money(codAmount),
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      font: bold,
                      fontSize: isCompact ? 14 : 18,
                      color: hasCod ? _codInk : _brandDark,
                    ),
                  ),
                  pw.SizedBox(height: isCompact ? 5 : 7),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      hasCod ? 'Thu tiền mặt khi giao' : 'Không thu hộ COD',
                      style: pw.TextStyle(
                        font: bold,
                        fontSize: isCompact ? 6.5 : 7.5,
                        color: hasCod ? _codInk : _brandDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildNoteStrip({
    required pw.Font bold,
    required String noteText,
    required bool isCompact,
  }) {
    return pw.Container(
      padding: pw.EdgeInsets.symmetric(
        horizontal: isCompact ? 8 : 11,
        vertical: isCompact ? 6 : 8,
      ),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(color: _border, width: 0.7),
      ),
      child: pw.RichText(
        text: pw.TextSpan(
          children: [
            pw.TextSpan(
              text: 'Ghi chú giao hàng: ',
              style: pw.TextStyle(
                font: bold,
                fontSize: isCompact ? 7.5 : 9,
                color: _brandDark,
              ),
            ),
            pw.TextSpan(
              text: noteText,
              style: pw.TextStyle(
                fontSize: isCompact ? 7.5 : 9,
                color: _ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _buildSignatureRow({
    required pw.Font bold,
    required bool isCompact,
  }) {
    pw.Widget signBox(String title, String subtitle) {
      return pw.Container(
        height: isCompact ? 52 : 74,
        padding: pw.EdgeInsets.all(isCompact ? 6 : 9),
        decoration: pw.BoxDecoration(
          color: _surface,
          border: pw.Border.all(color: _border, width: 0.7),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              children: [
                pw.Text(
                  title,
                  style: pw.TextStyle(
                    font: bold,
                    fontSize: isCompact ? 7.5 : 8.5,
                    color: _ink,
                  ),
                ),
                pw.SizedBox(height: 1),
                pw.Text(
                  subtitle,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    fontSize: isCompact ? 6.2 : 7.5,
                    color: _muted,
                  ),
                ),
              ],
            ),
            pw.Text(
              'Ký và ghi rõ họ tên',
              style: pw.TextStyle(
                fontSize: isCompact ? 6.5 : 7.5,
                color: _muted,
              ),
            ),
          ],
        ),
      );
    }

    return pw.Row(
      children: [
        pw.Expanded(
          child: signBox(
            'CHỮ KÝ NGƯỜI GỬI',
            'Xác nhận hàng hóa đúng quy định vận chuyển',
          ),
        ),
        pw.SizedBox(width: isCompact ? 8 : 12),
        pw.Expanded(
          child: signBox(
            'CHỮ KÝ NGƯỜI NHẬN',
            'Xác nhận hàng nguyên vẹn, không móp méo',
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildFooter({required bool isCompact}) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(height: 0.7, color: _border),
        pw.Container(
          color: _surface,
          padding: pw.EdgeInsets.symmetric(
            horizontal: isCompact ? 10 : 16,
            vertical: isCompact ? 5 : 7,
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                isCompact
                    ? 'VinExpress • Hotline: 1900 6868'
                    : 'VinExpress Logistics • Hotline: 1900 6868',
                style: pw.TextStyle(
                  fontSize: isCompact ? 6.5 : 7.5,
                  color: _muted,
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  isCompact
                      ? 'Tra cứu trên app VinExpress'
                      : 'Tra cứu hành trình trực tuyến trên ứng dụng VinExpress',
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(
                    fontSize: isCompact ? 6.5 : 7.5,
                    color: _brandDark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _formatWeight(dynamic value) {
    final w = (value as num?)?.toDouble() ?? 0;
    if (w == w.roundToDouble()) return '${w.round()} kg';
    return '${w.toStringAsFixed(1)} kg';
  }

  static String _money(dynamic value) {
    final number = (value as num?)?.round() ?? 0;
    final text = number.toString();
    return '${text.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')} đ';
  }

  static String _nullableText(dynamic value, {String fallback = 'Không có'}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  static String _serviceTypeLabel(dynamic vehicle) {
    final raw = '${vehicle ?? ''}'.trim().toUpperCase();
    if (raw == 'XE_TAI') return 'CHUYỂN PHÁT LIÊN TỈNH';
    if (raw == 'XE_MAY') return 'GIAO NHANH NỘI VÙNG';
    return 'CHUYỂN PHÁT TIÊU CHUẨN';
  }

  static String? _paymentLabel(dynamic method) {
    final raw = '${method ?? ''}'.trim().toUpperCase();
    if (raw.isEmpty) return null;
    return switch (raw) {
      'VI' || 'WALLET' || 'VI_DIEN_TU' => 'Ví VinExpress',
      'TIEN_MAT' || 'CASH' => 'Tiền mặt',
      'CHUYEN_KHOAN' || 'BANK' => 'Chuyển khoản',
      'NGUOI_NHAN_TRA' => 'Người nhận thanh toán',
      _ => raw,
    };
  }

  static String _formatDateTime(dynamic raw) {
    final parsed =
        DateTime.tryParse('${raw ?? ''}')?.toLocal() ?? DateTime.now();
    final d = parsed.day.toString().padLeft(2, '0');
    final m = parsed.month.toString().padLeft(2, '0');
    final y = parsed.year;
    final h = parsed.hour.toString().padLeft(2, '0');
    final min = parsed.minute.toString().padLeft(2, '0');
    return '$d/$m/$y • $h:$min';
  }

  static String? _extractProvince(String address) {
    final parts = address
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return null;
    var candidate = parts.last;
    if (candidate.toLowerCase() == 'việt nam' ||
        candidate.toLowerCase() == 'vietnam') {
      if (parts.length >= 2) {
        candidate = parts[parts.length - 2];
      }
    }
    candidate = candidate
        .replaceFirst(
          RegExp(r'^(Thành phố|TP\.?|Tỉnh)\s+', caseSensitive: false),
          '',
        )
        .trim();
    if (candidate.isEmpty) return null;
    return candidate.length > 22 ? '${candidate.substring(0, 22)}…' : candidate;
  }
}

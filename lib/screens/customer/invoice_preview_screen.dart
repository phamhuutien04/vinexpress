import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../core/constants/app_colors.dart';
import '../../services/invoice_service.dart';

class InvoicePreviewScreen extends StatelessWidget {
  const InvoicePreviewScreen({super.key, required this.order});

  final Map<String, dynamic> order;

  @override
  Widget build(BuildContext context) {
    final trackingCode = '${order['ma_van_don'] ?? ''}'.trim();
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Phiếu gửi hàng'),
            if (trackingCode.isNotEmpty)
              Text(
                trackingCode,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
      body: PdfPreview(
        key: ValueKey('invoice_preview_${trackingCode}_v3'),
        build: (format) => InvoiceService.buildPdf(order, format: format),
        pdfFileName:
            'phieu_gui_hang_${trackingCode.isEmpty ? 'vinexpress' : trackingCode}.pdf',
        initialPageFormat: PdfPageFormat.a4,
        pageFormats: const {
          'A4 (Bản chuẩn)': PdfPageFormat.a4,
          'A5 (Tem dán kiện)': PdfPageFormat.a5,
        },
        canChangeOrientation: false,
        canChangePageFormat: true,
        canDebug: false,
        allowPrinting: true,
        allowSharing: true,
        loadingWidget: const Center(child: CircularProgressIndicator()),
        actionBarTheme: const PdfActionBarTheme(
          backgroundColor: Color(0xFF3F33C7),
          iconColor: Colors.white,
          textStyle: TextStyle(color: Colors.white),
        ),
      ),
    );
  }
}

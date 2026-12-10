import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:vinexpress/services/invoice_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleOrder = <String, dynamic>{
    'ma_van_don': 'VEXBA43D47E2EF7',
    'ngay_tao': '2026-12-10T09:30:00Z',
    'phuong_tien': 'XE_TAI',
    'nguoi_gui_ten': 'Phạm Hữu Tiến',
    'nguoi_gui_sdt': '0912345678',
    'nguoi_gui_dia_chi': '12 Khu phố 3, Phường Liên Chiểu, Thành phố Đà Nẵng',
    'nguoi_nhan_ten': 'Phạm Xuân Đức',
    'nguoi_nhan_sdt': '0987654321',
    'nguoi_nhan_dia_chi': 'Số 88 Đường Xuân Thủy, Quận Cầu Giấy, Thành phố Hà Nội',
    'can_nang': 2.5,
    'gia_tri_hang': 1250000,
    'cod': 450000,
    'phi_van_chuyen': 38000,
    'phuong_thuc_thanh_toan': 'VI_DIEN_TU',
    'khoang_cach_km': 765.4,
    'ghi_chu': 'Hàng dễ vỡ, vui lòng gọi trước khi giao 15 phút',
  };

  test('buildPdf succeeds for A4 format', () async {
    final bytes = await InvoiceService.buildPdf(
      sampleOrder,
      format: PdfPageFormat.a4,
    );
    expect(bytes.length, greaterThan(1000));
  });

  test('buildPdf succeeds for A5 format', () async {
    final bytes = await InvoiceService.buildPdf(
      sampleOrder,
      format: PdfPageFormat.a5,
    );
    expect(bytes.length, greaterThan(1000));
  });
}

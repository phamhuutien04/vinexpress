import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/core/utils/warehouse_trip_actions.dart';

void main() {
  final arrived = <String, dynamic>{
    'thao_tac': 'NHAP_KHO', 'da_do_xong': true, 'da_niem_phong': false,
  };
  test('single-leg and last-leg trips cannot seal a next leg', () {
    expect(canSealNextWarehouseLeg({...arrived, 'co_chang_tiep_theo': false}), isFalse);
    expect(canSealNextWarehouseLeg(arrived), isFalse);
    expect(canSealNextWarehouseLeg(null), isFalse);
  });
  test('an intermediate stop can seal only after unloading and unsealing', () {
    final continuing = {...arrived, 'tong_so_chang': 2, 'co_chang_tiep_theo': true,
      'thu_tu_chuyen': 1, 'thu_tu_chang_cuoi': 2, 'so_kien_di_tiep': 1};
    expect(canSealNextWarehouseLeg(continuing), isTrue);
    expect(canSealNextWarehouseLeg({...continuing, 'da_do_xong': false}), isFalse);
    expect(canSealNextWarehouseLeg({...continuing, 'da_niem_phong': true}), isFalse);
    expect(canSealNextWarehouseLeg({...continuing, 'thao_tac': 'XEP_LEN_XE'}), isFalse);
    expect(canSealNextWarehouseLeg({...continuing, 'tong_so_chang': 1}), isFalse);
    expect(canSealNextWarehouseLeg({...continuing, 'tong_so_chang': null}), isFalse);
    expect(canSealNextWarehouseLeg({...continuing, 'thu_tu_chuyen': 2}), isFalse);
    expect(canSealNextWarehouseLeg({...continuing, 'so_kien_di_tiep': 0}), isFalse);
    expect(canSealNextWarehouseLeg({...continuing, 'so_kien_di_tiep': null}), isFalse);
  });
  test('level 2 to level 1 one-leg arrival never shows onward sealing', () {
    expect(canSealNextWarehouseLeg({
      ...arrived, 'tong_so_chang': 1, 'thu_tu_chuyen': 1,
      'thu_tu_chang_cuoi': 1, 'so_kien_di_tiep': 0,
      'co_chang_tiep_theo': true,
    }), isFalse);
  });
}

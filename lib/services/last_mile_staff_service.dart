import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/supabase_config.dart';

class LastMilePaymentInfo {
  const LastMilePaymentInfo({
    required this.hasData,
    required this.isDelivery,
    required this.shippingFee,
    required this.voucherDiscount,
    required this.voucherCode,
    required this.cod,
    required this.weight,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.amountToCollect,
    required this.amountCollectedAtPickup,
  });

  final bool hasData;
  final bool isDelivery;
  final double shippingFee;
  final double voucherDiscount;
  final String voucherCode;
  final double cod;
  final double weight;
  final String paymentMethod;
  final String paymentStatus;
  final double amountToCollect;
  final double amountCollectedAtPickup;

  double get originalFee => shippingFee + voucherDiscount;
  bool get hasVoucher => voucherDiscount > 0;
  bool get isWallet => paymentMethod == 'VI';
  bool get isAlreadyPaid => paymentStatus == 'DA_THANH_TOAN';
  bool get mustCollectCash => amountToCollect > 0;

  static String formatMoney(num value) {
    final rounded = value.round();
    final formatted = rounded.abs().toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
    return '${rounded < 0 ? '-' : ''}$formattedđ';
  }

  static LastMilePaymentInfo fromOrder(
    Map<String, dynamic> order, {
    required bool isDelivery,
  }) {
    final hasData =
        order.containsKey('phuong_thuc_thanh_toan') ||
        order.containsKey('phi_van_chuyen') ||
        order.containsKey('cod') ||
        order.containsKey('so_tien_can_thu') ||
        order.containsKey('so_tien_da_thu');

    final shippingFee = (order['phi_van_chuyen'] as num?)?.toDouble() ?? 0;
    final voucherDiscount =
        (order['tien_giam_voucher'] as num?)?.toDouble() ?? 0;
    final voucherCode = '${order['ma_voucher'] ?? ''}'.trim();
    final cod = (order['cod'] as num?)?.toDouble() ?? 0;
    final weight = (order['can_nang'] as num?)?.toDouble() ?? 0;
    final paymentMethod = '${order['phuong_thuc_thanh_toan'] ?? 'TIEN_MAT'}'
        .trim()
        .toUpperCase();
    final paymentStatus =
        '${order['trang_thai_thanh_toan'] ?? 'CHUA_THANH_TOAN'}'
            .trim()
            .toUpperCase();

    final serverCollect = (order['so_tien_can_thu'] as num?)?.toDouble();
    final computedCollect = serverCollect ??
        (isDelivery
            ? (cod > 0 ? cod : 0)
            : (paymentMethod == 'VI' ||
                      paymentStatus == 'DA_THANH_TOAN' ||
                      cod > 0
                  ? 0
                  : (shippingFee > 0 ? shippingFee : 0)));

    final serverCollected = (order['so_tien_da_thu'] as num?)?.toDouble();
    final computedCollected = serverCollected ??
        (!isDelivery &&
                paymentMethod == 'TIEN_MAT' &&
                cod <= 0 &&
                paymentStatus == 'DA_THANH_TOAN'
            ? (shippingFee > 0 ? shippingFee : 0)
            : 0);

    return LastMilePaymentInfo(
      hasData: hasData,
      isDelivery: isDelivery,
      shippingFee: shippingFee < 0 ? 0 : shippingFee,
      voucherDiscount: voucherDiscount < 0 ? 0 : voucherDiscount,
      voucherCode: voucherCode,
      cod: cod < 0 ? 0 : cod,
      weight: weight < 0 ? 0 : weight,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      amountToCollect: computedCollect < 0 ? 0 : computedCollect,
      amountCollectedAtPickup: computedCollected < 0 ? 0 : computedCollected,
    );
  }
}

class LastMileStaffService {
  SupabaseClient get _client => SupabaseConfig.client;

  Future<List<Map<String, dynamic>>> tasks() async {
    final data = await _client.rpc('nhan_vien_chang_cuoi_cong_viec_v2');
    return List<Map<String, dynamic>>.from(data as List);
  }

  // Dedicated last-mile return flow; never call the SHIPPER-only RPCs.
  Future<List<Map<String, dynamic>>> returnOrders() async {
    try {
      final data = await _client.rpc('nhan_vien_giao_hang_don_hoan');
      return List<Map<String, dynamic>>.from(data as List);
    } on PostgrestException catch (error) {
      // Keep the existing delivery list usable while the new DB migration
      // is being deployed; other errors must still reach the screen.
      if (error.code == 'PGRST202' || error.code == '42883') return [];
      rethrow;
    }
  }

  Future<String> reportDeliveryFailed({
    required int orderId,
    required String reason,
    required String evidenceUrl,
    required double latitude,
    required double longitude,
  }) async =>
      '${await _client.rpc('nhan_vien_giao_hang_bao_that_bai', params: {
        'p_don_hang_id': orderId,
        'p_ly_do': reason,
        'p_minh_chung': evidenceUrl,
        'p_vi_do': latitude,
        'p_kinh_do': longitude,
      })}';

  Future<String> confirmReturnWithEvidence({
    required int orderId,
    required String evidenceUrl,
    required double latitude,
    required double longitude,
  }) async =>
      '${await _client.rpc('nhan_vien_giao_hang_xac_nhan_hoan', params: {
        'p_don_hang_id': orderId,
        'p_minh_chung': evidenceUrl,
        'p_vi_do': latitude,
        'p_kinh_do': longitude,
      })}';

  Future<List<Map<String, dynamic>>> pickupHistory() async {
    final data = await _client.rpc('nhan_vien_lay_hang_lich_su');
    return List<Map<String, dynamic>>.from(data as List);
  }

  Future<List<Map<String, dynamic>>> deliveryHistory(int? employeeId) async {
    if (employeeId == null) {
      throw Exception('Không xác định được nhân viên giao hàng. Vui lòng đăng nhập lại.');
    }
    final rows = await _client.rpc('nhan_vien_giao_hang_lich_su');
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<String> confirm(int orderId) async =>
      '${await _client.rpc('nhan_vien_chang_cuoi_xac_nhan', params: {'p_don_hang_id': orderId})}';

  Future<String> confirmPickupWithEvidence({
    required int orderId,
    required String evidenceUrl,
    required double latitude,
    required double longitude,
    required double pickupLatitude,
    required double pickupLongitude,
  }) async =>
      '${await _client.rpc('nhan_vien_lay_hang_xac_nhan_minh_chung', params: {'p_don_hang_id': orderId, 'p_minh_chung': evidenceUrl, 'p_vi_do': latitude, 'p_kinh_do': longitude, 'p_diem_lay_vi_do': pickupLatitude, 'p_diem_lay_kinh_do': pickupLongitude})}';

  Future<String> confirmDeliveryWithEvidence({
    required int orderId,
    required String evidenceUrl,
    required double latitude,
    required double longitude,
    required double deliveryLatitude,
    required double deliveryLongitude,
  }) async =>
      '${await _client.rpc('nhan_vien_giao_hang_xac_nhan_minh_chung', params: {'p_don_hang_id': orderId, 'p_minh_chung': evidenceUrl, 'p_vi_do': latitude, 'p_kinh_do': longitude, 'p_diem_giao_vi_do': deliveryLatitude, 'p_diem_giao_kinh_do': deliveryLongitude})}';

  Future<Map<String, dynamic>> pickupWalletCheck(int orderId) async {
    final data = await _client.rpc(
      'kiem_tra_vi_nhan_vien_lay_hang',
      params: {'p_don_hang_id': orderId},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> deliveryWalletCheck(int orderId) async {
    final data = await _client.rpc(
      'kiem_tra_vi_nhan_vien_giao_hang',
      params: {'p_don_hang_id': orderId},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<String> reportPickupContactFailed({
    required int orderId,
    required String evidenceUrl,
    String? note,
  }) async =>
      '${await _client.rpc('nhan_vien_lay_hang_bao_khong_lien_lac', params: {'p_don_hang_id': orderId, 'p_minh_chung': evidenceUrl, 'p_ghi_chu': note})}';

  Future<void> claimPickup(int orderId) => _client.rpc(
    'nhan_vien_lay_hang_nhan_don',
    params: {'p_don_hang_id': orderId},
  );

  Future<Map<String, dynamic>?> pickupCoordinates(int orderId) async {
    try {
      final data = await _client.rpc(
        'toa_do_diem_lay_nhan_vien',
        params: {'p_don_hang_id': orderId},
      );
      if (data is Map) return Map<String, dynamic>.from(data);
    } catch (_) {
      // Tương thích tạm thời với database chưa chạy bản vá mới.
    }
    final row = await _client
        .from('don_hang')
        .select('nguoi_gui_vi_do,nguoi_gui_kinh_do')
        .eq('id', orderId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<Map<String, dynamic>?> deliveryCoordinates(int orderId) async {
    try {
      final row = await _client
          .from('don_hang')
          .select('nguoi_nhan_vi_do,nguoi_nhan_kinh_do')
          .eq('id', orderId)
          .maybeSingle();
      return row == null ? null : Map<String, dynamic>.from(row);
    } catch (_) {
      return null;
    }
  }

  Future<String?> currentWarehouseAddress() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    final employee = await _client
        .from('nhan_vien')
        .select('kho_hang_id')
        .eq('auth_user_id', userId)
        .maybeSingle();
    final warehouseId = employee?['kho_hang_id'];
    if (warehouseId == null) return null;
    final warehouse = await _client
        .from('kho_hang')
        .select('dia_chi,cap_kho')
        .eq('id', warehouseId)
        .maybeSingle();
    if (warehouse == null) return null;
    final address = '${warehouse['dia_chi'] ?? ''}'.trim();
    return address.isEmpty ? null : address;
  }

  Future<void> updateLocation({
    required double latitude,
    required double longitude,
    double? accuracyMeters,
  }) async {
    try {
      await _client.rpc(
        'cap_nhat_vi_tri_nhan_vien_chang_cuoi',
        params: {
          'p_vi_do': latitude,
          'p_kinh_do': longitude,
          'p_do_chinh_xac_met': accuracyMeters,
        },
      );
    } catch (_) {
      // Bỏ qua nếu kết nối gián đoạn hoặc DB chưa chạy bản vá mới nhất.
    }
  }

  Future<int> scanDeliveryParcel(String code) async {
    final data = await _client.rpc(
      'nhan_vien_giao_hang_quet_kien',
      params: {'p_ma': code.trim()},
    );
    return (data as num).toInt();
  }
}

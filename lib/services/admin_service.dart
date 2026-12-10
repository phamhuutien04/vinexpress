import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';

class AdminServiceException implements Exception {
  const AdminServiceException(this.message);
  final String message;
}

class AdminService {
  AdminService({SupabaseClient? client}) : _clientOverride = client;

  final SupabaseClient? _clientOverride;
  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  Future<Map<String, dynamic>> getOverview() async {
    try {
      final data = await _client.rpc('admin_tong_quan');
      return Map<String, dynamic>.from(data as Map);
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<List<Map<String, dynamic>>> getEmployees() =>
      _list('admin_danh_sach_nhan_vien');

  Future<List<Map<String, dynamic>>> getCustomers() =>
      _list('admin_danh_sach_khach_hang');

  Future<List<Map<String, dynamic>>> getOrders() =>
      _list('admin_danh_sach_don_hang');

  /// Nhật ký chi tiết của một đơn: thao tác quét, người thực hiện, kho và ảnh.
  Future<List<Map<String, dynamic>>> getOrderTimeline(int orderId) async {
    try {
      final data = await _client
          .rpc(
            'admin_chi_tiet_lich_su_don_hang',
            params: {'p_don_hang_id': orderId},
          )
          .timeout(const Duration(seconds: 12));
      return List<Map<String, dynamic>>.from(data as List);
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    } on TimeoutException {
      throw const AdminServiceException(
        'Không thể tải nhật ký đơn hàng. Vui lòng thử lại.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> getWarehouses() =>
      _list('admin_danh_sach_kho');

  /// Lấy thống kê chi tiết cho một kho cụ thể.
  /// Ưu tiên gọi RPC `admin_thong_ke_kho`; nếu Supabase chưa cài RPC này sẽ tự
  /// động dự phòng truy vấn trực tiếp từ `don_hang`, `chuyen_xe_chang` và `xe`.
  Future<Map<String, dynamic>> getWarehouseStats(
    int warehouseId, {
    List<Map<String, dynamic>>? fallbackEmployees,
  }) async {
    try {
      final data = await _client
          .rpc('admin_thong_ke_kho', params: {'p_kho_id': warehouseId})
          .timeout(const Duration(seconds: 12));
      return Map<String, dynamic>.from(data as Map);
    } on PostgrestException catch (error) {
      final isMissingRpc =
          error.code == 'PGRST202' ||
          error.message.contains('admin_thong_ke_kho');
      if (!isMissingRpc) {
        throw AdminServiceException(_message(error));
      }
      return _computeWarehouseStatsFallback(
        warehouseId,
        fallbackEmployees: fallbackEmployees,
      );
    } on TimeoutException {
      throw const AdminServiceException(
        'Không thể tải thống kê kho hàng. Vui lòng thử lại.',
      );
    }
  }

  Future<Map<String, dynamic>> _computeWarehouseStatsFallback(
    int warehouseId, {
    List<Map<String, dynamic>>? fallbackEmployees,
  }) async {
    try {
      final rawOrders = await _client
          .from('don_hang')
          .select(
            'id, ma_van_don, trang_thai, phi_van_chuyen, cod, '
            'kho_gui_id, kho_dich_id, kho_hien_tai_id, '
            'nguoi_gui_ten, nguoi_nhan_ten, ngay_tao',
          )
          .or(
            'kho_gui_id.eq.$warehouseId,'
            'kho_dich_id.eq.$warehouseId,'
            'kho_hien_tai_id.eq.$warehouseId',
          )
          .order('ngay_tao', ascending: false);

      final orderById = <int, Map<String, dynamic>>{};
      for (final row in (rawOrders as List)) {
        final map = Map<String, dynamic>.from(row as Map);
        final id = (map['id'] as num?)?.toInt();
        if (id != null) {
          map['khach_hang_ten'] ??= map['nguoi_gui_ten'];
          orderById[id] = map;
        }
      }

      var tripCount = 0;
      try {
        final legs = await _client
            .from('chuyen_xe_chang')
            .select('chuyen_xe_id')
            .or('kho_di_id.eq.$warehouseId,kho_den_id.eq.$warehouseId');
        final tripIds = <int>{};
        for (final row in (legs as List)) {
          final id = ((row as Map)['chuyen_xe_id'] as num?)?.toInt();
          if (id != null) tripIds.add(id);
        }
        tripCount = tripIds.length;

        if (tripIds.isNotEmpty) {
          final details = await _client
              .from('chi_tiet_chuyen_xe')
              .select('don_hang_id')
              .inFilter('chuyen_xe_id', tripIds.toList());
          final missingOrderIds = <int>{};
          for (final row in (details as List)) {
            final oid = ((row as Map)['don_hang_id'] as num?)?.toInt();
            if (oid != null && !orderById.containsKey(oid)) {
              missingOrderIds.add(oid);
            }
          }
          if (missingOrderIds.isNotEmpty) {
            final transitOrders = await _client
                .from('don_hang')
                .select(
                  'id, ma_van_don, trang_thai, phi_van_chuyen, cod, '
                  'kho_gui_id, kho_dich_id, kho_hien_tai_id, '
                  'nguoi_gui_ten, nguoi_nhan_ten, ngay_tao',
                )
                .inFilter('id', missingOrderIds.toList());
            for (final row in (transitOrders as List)) {
              final map = Map<String, dynamic>.from(row as Map);
              final id = (map['id'] as num?)?.toInt();
              if (id != null) {
                map['khach_hang_ten'] ??= map['nguoi_gui_ten'];
                orderById[id] = map;
              }
            }
          }
        }
      } catch (_) {
        // Nếu bảng chuyến xe không truy cập trực tiếp được, vẫn giữ số liệu đơn hàng của kho.
      }

      final staff = (fallbackEmployees ?? const [])
          .where((e) => (e['kho_hang_id'] as num?)?.toInt() == warehouseId)
          .toList();

      var vehicleCount = 0;
      try {
        final staffIds = staff
            .map((e) => (e['id'] as num?)?.toInt())
            .whereType<int>()
            .toList();
        if (staffIds.isNotEmpty) {
          final vehicles = await _client
              .from('xe')
              .select('id')
              .inFilter('tai_xe_id', staffIds);
          vehicleCount = (vehicles as List).length;
        }
      } catch (_) {
        vehicleCount = staff.where((e) => e['vai_tro'] == 'VAN_CHUYEN').length;
      }

      return aggregateWarehouseStats(
        warehouseId: warehouseId,
        orders: orderById.values.toList(),
        staffCount: staff.length,
        vehicleCount: vehicleCount,
        tripCount: tripCount,
      );
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<List<Map<String, dynamic>>> getRegions() =>
      _list('admin_danh_sach_khu_vuc');

  Future<List<Map<String, dynamic>>> getWalletRequests({
    String? status,
    String? type,
  }) async {
    try {
      final data = await _client.rpc(
        'admin_danh_sach_yeu_cau_vi',
        params: {'p_trang_thai': status, 'p_loai': type},
      );
      final rows = List<Map<String, dynamic>>.from(
        (data as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      final missingPaymentCode =
          rows.isNotEmpty && !rows.first.containsKey('ma_don_payos');
      if (missingPaymentCode) {
        try {
          final ids = rows
              .map((r) => (r['id'] as num?)?.toInt())
              .whereType<int>()
              .toList();
          if (ids.isNotEmpty) {
            final extra = await _client
                .from('yeu_cau_nap_rut_vi')
                .select('id, ma_don_payos, ma_tham_chieu')
                .inFilter('id', ids);
            final byId = <int, Map<String, dynamic>>{
              for (final e in (extra as List))
                ((e as Map)['id'] as num).toInt(): Map<String, dynamic>.from(e),
            };
            for (final row in rows) {
              final id = (row['id'] as num?)?.toInt();
              final match = id == null ? null : byId[id];
              if (match != null) {
                row['ma_don_payos'] = match['ma_don_payos'];
                row['ma_tham_chieu'] = match['ma_tham_chieu'];
              }
            }
          }
        } catch (_) {}
      }
      return rows;
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<List<Map<String, dynamic>>> getTransportIncidents() =>
      _list('admin_danh_sach_su_co_van_chuyen');

  /// Đánh giá shipper do khách hàng gửi sau khi giao hàng thành công.
  Future<List<Map<String, dynamic>>> getRatings() =>
      _list('admin_danh_sach_danh_gia');

  Future<Map<String, dynamic>> getShippingFeeConfig() async {
    try {
      final data = await _client.rpc('admin_cau_hinh_phi_van_chuyen');
      return Map<String, dynamic>.from(data as Map);
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<void> updateShippingFeeConfig({
    required double motorcyclePerKm,
    required double truckFee,
    required double pricePerKg,
    required double platformPercent,
  }) async {
    try {
      await _client.rpc(
        'admin_cap_nhat_cau_hinh_phi_van_chuyen',
        params: {
          'p_phi_xe_may_moi_km': motorcyclePerKm,
          'p_phi_xe_tai': truckFee,
          'p_phi_moi_kg': pricePerKg,
          'p_phan_tram_san': platformPercent,
        },
      );
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<void> processTransportIncident({
    required int incidentId,
    required String action,
    String? note,
  }) async {
    try {
      await _client.rpc(
        'admin_xu_ly_su_co_van_chuyen',
        params: {
          'p_su_co_id': incidentId,
          'p_hanh_dong': action,
          'p_ghi_chu': note?.trim(),
        },
      );
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<void> processWalletRequest({
    required int requestId,
    required String action,
    String? rejectionReason,
  }) async {
    try {
      await _client.rpc(
        'admin_xu_ly_yeu_cau_vi',
        params: {
          'p_yeu_cau_id': requestId,
          'p_hanh_dong': action,
          'p_ly_do': rejectionReason?.trim(),
        },
      );
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<List<Map<String, dynamic>>> _list(String function) async {
    try {
      final data = await _client.rpc(function);
      return List<Map<String, dynamic>>.from(data as List);
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<void> updateEmployee({
    required int employeeId,
    String? approvalStatus,
    String? accountStatus,
  }) async {
    try {
      await _client.rpc(
        'admin_cap_nhat_nhan_vien',
        params: {
          'p_nhan_vien_id': employeeId,
          'p_trang_thai_duyet': approvalStatus,
          'p_trang_thai': accountStatus,
        },
      );
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<void> createEmployee({
    required String fullName,
    required String phone,
    required String email,
    required String password,
    required String role,
    int? warehouseId,
    int? regionId,
    String? licensePlate,
    double? payloadKg,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'admin-create-employee',
        body: {
          'ho_ten': fullName.trim(),
          'so_dien_thoai': phone.trim(),
          'email': email.trim().toLowerCase(),
          'password': password,
          'vai_tro': role,
          'kho_hang_id': warehouseId,
          'khu_vuc_id': regionId,
          'bien_so_xe': licensePlate?.trim().toUpperCase(),
          'tai_trong': payloadKg,
        },
      );
      if (response.status < 200 || response.status >= 300) {
        final data = response.data;
        final message = data is Map ? '${data['error'] ?? data}' : '$data';
        throw AdminServiceException(message);
      }
    } on FunctionException catch (error) {
      final details = error.details;
      final message = details is Map
          ? '${details['error'] ?? error.reasonPhrase}'
          : '${error.reasonPhrase ?? details}';
      throw AdminServiceException(message);
    }
  }

  Future<void> createWarehouse({
    required String name,
    required String address,
    required String province,
    required String ward,
    required int level,
    String? phone,
    int? parentWarehouseId,
  }) async {
    try {
      await _client.rpc(
        'admin_tao_kho',
        params: {
          'p_ten_kho': name.trim(),
          'p_dia_chi': address.trim(),
          'p_tinh_thanh': province.trim(),
          'p_phuong_xa': ward.trim(),
          'p_so_dien_thoai': phone?.trim(),
          'p_cap_kho': level,
          'p_kho_trung_tam_id': level == 2 ? parentWarehouseId : null,
        },
      );
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  String _message(PostgrestException error) {
    if (error.code == 'PGRST202' || error.message.contains('admin_')) {
      return 'Chức năng Admin chưa được cài trên Supabase. '
          'Hãy chạy admin_setup.sql và patch_admin_wallet_approval.sql.';
    }
    return error.message;
  }
}

/// Tổng hợp số liệu thống kê cho một kho hàng từ danh sách đơn hàng liên quan.
Map<String, dynamic> aggregateWarehouseStats({
  required int warehouseId,
  required List<Map<String, dynamic>> orders,
  int staffCount = 0,
  int vehicleCount = 0,
  int tripCount = 0,
}) {
  var totalValidOrders = 0;
  var atWarehouse = 0;
  var waitingPickup = 0;
  var pendingProcessing = 0;
  var inTransitOrDelivering = 0;
  var delivered = 0;
  var failedOrCancelled = 0;
  var revenue = 0.0;
  var totalCod = 0.0;

  final sortedOrders = List<Map<String, dynamic>>.from(orders)
    ..sort((a, b) => '${b['ngay_tao'] ?? ''}'.compareTo('${a['ngay_tao'] ?? ''}'));

  for (final order in sortedOrders) {
    final status = '${order['trang_thai'] ?? ''}';
    final fee = (order['phi_van_chuyen'] as num?)?.toDouble() ?? 0;
    final cod = (order['cod'] as num?)?.toDouble() ?? 0;
    final currentWh = (order['kho_hien_tai_id'] as num?)?.toInt();

    if (status != 'DA_HUY') {
      totalValidOrders++;
      totalCod += cod;
      if (currentWh == warehouseId) {
        atWarehouse++;
      }
    }

    switch (status) {
      case 'CHO_XAC_NHAN':
      case 'CHO_LAY_HANG':
        waitingPickup++;
      case 'DA_LAY_HANG':
      case 'DA_XEP_HANG':
      case 'DEN_KHO_TRUNG_CHUYEN':
      case 'DEN_KHO_DICH':
        pendingProcessing++;
        inTransitOrDelivering++;
      case 'DANG_VAN_CHUYEN':
      case 'GIAO_CHO_SHIPPER':
      case 'DANG_GIAO_HANG':
        inTransitOrDelivering++;
      case 'DA_GIAO_HANG':
      case 'HOAN_THANH':
        delivered++;
        revenue += fee;
      case 'GIAO_HANG_THAT_BAI':
      case 'HOAN_HANG':
      case 'DA_HUY':
        failedOrCancelled++;
    }
  }

  return {
    'kho_id': warehouseId,
    'tong_don_hang': totalValidOrders,
    'don_tai_kho': atWarehouse,
    'don_cho_lay': waitingPickup,
    'don_cho_xu_ly': pendingProcessing,
    'don_dang_giao': inTransitOrDelivering,
    'don_da_giao': delivered,
    'don_that_bai_hoac_huy': failedOrCancelled,
    'tong_doanh_thu_van_chuyen': revenue,
    'tong_cod': totalCod,
    'tong_nhan_vien': staffCount,
    'so_xe': vehicleCount,
    'so_chuyen_xe': tripCount,
    'don_hang': sortedOrders,
  };
}

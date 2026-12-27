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

  Future<List<Map<String, dynamic>>> getEmployees() async {
    final list = await _list('admin_danh_sach_nhan_vien');
    try {
      final violations = await getViolations();
      final byId = <int, int>{};
      for (final row in violations) {
        final id = (row['nhan_vien_id'] as num?)?.toInt();
        if (id != null && !byId.containsKey(id)) {
          byId[id] = (row['diem_hien_tai'] as num?)?.toInt() ?? 0;
        }
      }
      for (final emp in list) {
        final id = (emp['id'] as num?)?.toInt();
        if (id != null && byId.containsKey(id)) {
          emp['diem_vi_pham'] = byId[id];
        }
      }
    } catch (_) {}
    return list;
  }

  Future<List<Map<String, dynamic>>> getCustomers() =>
      _list('admin_danh_sach_khach_hang');

  Future<List<Map<String, dynamic>>> getOrders() async {
    const pageSize = 500;
    final orders = <Map<String, dynamic>>[];
    try {
      for (var offset = 0; ; offset += pageSize) {
        final data = await _client.rpc('admin_danh_sach_don_hang')
            .order('ngay_tao', ascending: false).order('id', ascending: false)
            .range(offset, offset + pageSize - 1);
        final page = List<Map<String, dynamic>>.from(data as List);
        orders.addAll(page);
        if (page.length < pageSize) return orders;
      }
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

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

  Future<void> updateCustomerStatus({
    required int customerId,
    required String accountStatus,
  }) async {
    try {
      await _client.rpc(
        'admin_cap_nhat_trang_thai_khach_hang',
        params: {
          'p_khach_hang_id': customerId,
          'p_trang_thai': accountStatus,
        },
      );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' ||
          error.message.contains('admin_cap_nhat_trang_thai_khach_hang')) {
        try {
          final updated = await _client
              .from('khach_hang')
              .update({'trang_thai': accountStatus})
              .eq('id', customerId)
              .select('id')
              .maybeSingle();
          if (updated == null) {
            throw const AdminServiceException(
              'Chưa cài RPC khóa khách hàng trên Supabase. Hãy chạy file SQL 20261210000004_admin_update_customer_status.sql.',
            );
          }
          return;
        } on AdminServiceException {
          rethrow;
        } on PostgrestException catch (fallbackError) {
          throw AdminServiceException(_message(fallbackError));
        }
      }
      throw AdminServiceException(_message(error));
    }
  }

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

  Future<List<Map<String, dynamic>>> getWallets({
    List<Map<String, dynamic>> customers = const [],
    List<Map<String, dynamic>> employees = const [],
    List<Map<String, dynamic>> walletRequests = const [],
  }) async {
    try {
      final data = await _client.rpc('admin_danh_sach_vi');
      return List<Map<String, dynamic>>.from(
        (data as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    } catch (_) {
      // Fallback khi chưa chạy migration admin_danh_sach_vi.sql:
      // thử đọc bảng vi trực tiếp hoặc suy ra số dư mới nhất từ yêu cầu ví.
      final balanceByEmail = <String, double>{};
      final balanceByPhone = <String, double>{};
      for (final req in walletRequests) {
        final bal = (req['so_du_hien_tai'] as num?)?.toDouble();
        if (bal == null) continue;
        final email = '${req['email'] ?? ''}'.trim().toLowerCase();
        final phone = '${req['so_dien_thoai'] ?? ''}'.trim();
        if (email.isNotEmpty) balanceByEmail.putIfAbsent(email, () => bal);
        if (phone.isNotEmpty) balanceByPhone.putIfAbsent(phone, () => bal);
      }

      final built = <Map<String, dynamic>>[];
      for (final c in customers) {
        final email = '${c['email'] ?? ''}'.trim();
        final phone = '${c['so_dien_thoai'] ?? ''}'.trim();
        final bal =
            (c['so_du'] as num?)?.toDouble() ??
            balanceByEmail[email.toLowerCase()] ??
            balanceByPhone[phone] ??
            0;
        built.add({
          'vi_id': c['id'],
          'loai_chu_vi': 'KHACH_HANG',
          'vai_tro': 'KHACH_HANG',
          'ho_ten': '${c['ho_ten'] ?? 'Khách hàng'}',
          'email': email,
          'so_dien_thoai': phone,
          'so_du': bal,
          'trang_thai': '${c['trang_thai'] ?? 'HOAT_DONG'}',
        });
      }
      for (final e in employees) {
        final email = '${e['email'] ?? ''}'.trim();
        final phone = '${e['so_dien_thoai'] ?? ''}'.trim();
        final bal =
            (e['so_du'] as num?)?.toDouble() ??
            balanceByEmail[email.toLowerCase()] ??
            balanceByPhone[phone] ??
            0;
        built.add({
          'vi_id': e['id'],
          'loai_chu_vi': 'NHAN_VIEN',
          'vai_tro': '${e['vai_tro'] ?? 'NHAN_VIEN'}',
          'ho_ten': '${e['ho_ten'] ?? 'Nhân viên'}',
          'email': email,
          'so_dien_thoai': phone,
          'so_du': bal,
          'trang_thai': '${e['trang_thai'] ?? 'HOAT_DONG'}',
        });
      }
      built.sort(
        (a, b) => ((b['so_du'] as num?) ?? 0).compareTo(
          (a['so_du'] as num?) ?? 0,
        ),
      );
      return built;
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

  Future<List<Map<String, dynamic>>> getVouchers() async {
    try {
      final data = await _client.rpc('admin_danh_sach_voucher');
      return List<Map<String, dynamic>>.from(
        (data as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' ||
          error.message.contains('admin_danh_sach_voucher')) {
        return const [];
      }
      throw AdminServiceException(_message(error));
    }
  }

  Future<List<Map<String, dynamic>>> getViolations({int? employeeId}) async {
    try {
      dynamic data;
      try {
        data = await _client.rpc('admin_danh_sach_vi_pham_v2', params: {'p_nhan_vien_id': employeeId});
      } on PostgrestException catch (error) {
        if (error.code != 'PGRST202') rethrow;
        data = await _client.rpc('admin_danh_sach_vi_pham', params: {'p_nhan_vien_id': employeeId});
      }
      return List<Map<String, dynamic>>.from(
        (data as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' ||
          error.message.contains('admin_danh_sach_vi_pham')) {
        return const [];
      }
      throw AdminServiceException(_message(error));
    }
  }

  Future<void> addViolation({
    required int employeeId,
    required String type,
    required int points,
    required String reason,
    int? orderId,
  }) async {
    try {
      await _client.rpc(
        'admin_them_vi_pham',
        params: {
          'p_nhan_vien_id': employeeId,
          'p_loai_vi_pham': type,
          'p_so_diem': points,
          'p_ly_do': reason.trim(),
          'p_don_hang_id': orderId,
        },
      );
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<void> revokeViolation({required int violationId, required String reason}) async {
    try {
      await _client.rpc(
        'admin_go_diem_vi_pham',
        params: {'p_vi_pham_id': violationId, 'p_ly_do': reason.trim()},
      );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202') {
        throw AdminServiceException('Cần cập nhật SQL lưu lịch sử gỡ điểm vi phạm trên Supabase trước khi sử dụng.');
      }
      throw AdminServiceException(_message(error));
    }
  }

  Future<void> saveVoucher({
    int? id,
    required String code,
    required String name,
    required double percent,
    double? maxDiscount,
    double minOrderFee = 0,
    int? maxUsage,
    bool active = true,
    DateTime? expiresAt,
  }) async {
    try {
      await _client.rpc(
        'admin_luu_voucher',
        params: {
          'p_id': id,
          'p_ma_voucher': code.trim().toUpperCase(),
          'p_ten_voucher': name.trim(),
          'p_phan_tram_giam': percent,
          'p_giam_toi_da': maxDiscount,
          'p_don_toi_thieu': minOrderFee,
          'p_so_luong_toi_da': maxUsage,
          'p_dang_hoat_dong': active,
          'p_ngay_het_han': expiresAt?.toUtc().toIso8601String(),
        },
      );
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<void> toggleVoucher({
    required int voucherId,
    required bool active,
  }) async {
    try {
      await _client.rpc(
        'admin_bat_tat_voucher',
        params: {'p_voucher_id': voucherId, 'p_dang_hoat_dong': active},
      );
    } on PostgrestException catch (error) {
      throw AdminServiceException(_message(error));
    }
  }

  Future<void> deleteVoucher(int voucherId) async {
    try {
      await _client.rpc(
        'admin_xoa_voucher',
        params: {'p_voucher_id': voucherId},
      );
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

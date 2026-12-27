import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/utils/warehouse_scan_messages.dart';

class WarehouseEmployeeException implements Exception {
  const WarehouseEmployeeException(this.message);
  final String message;
}

class WarehouseEmployeeService {
  SupabaseClient get _client => SupabaseConfig.client;

  Future<Map<String, dynamic>> level2CreationPermission() async {
    try {
      final data = await _client.rpc('thong_tin_quyen_tao_kho_cap_2');
      return Map<String, dynamic>.from(data as Map);
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(error.message);
    }
  }

  Future<Map<String, dynamic>> overview() async {
    try {
      final data = await _client.rpc('nhan_vien_kho_tong_quan');
      return Map<String, dynamic>.from(data as Map);
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(error.message);
    }
  }

  Future<List<Map<String, dynamic>>> assignedOrders() async {
    try {
      final data = await _client.rpc('nhan_vien_kho_don_can_xu_ly');
      return List<Map<String, dynamic>>.from(data as List);
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(error.message);
    }
  }

  Future<Map<String, dynamic>> findTripsByVehicle(String keyword) async {
    try {
      final data = await _client.rpc(
        'nhan_vien_kho_tim_chuyen_theo_xe',
        params: {'p_tu_khoa': keyword.trim()},
      );
      return Map<String, dynamic>.from(data as Map);
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(error.message);
    }
  }

  Future<String> scanParcel({
    required int tripId,
    required String code,
    required String action,
    int? staffId,
    int? warehouseId,
    String? tripCode,
    String? plate,
  }) async {
    try {
      dynamic data;
      var isReturn = false;
      if (action == 'TU_DONG') {
        try {
          final response = await _client.rpc('nhan_vien_kho_quet_kien_tu_dong_v2',
            params: {'p_chuyen_xe_id': tripId, 'p_ma': code.trim()});
          if (response is Map) {
            data = response['trang_thai'];
            isReturn = response['la_kien_hoan'] == true;
          } else {
            data = response;
          }
        } on PostgrestException catch (error) {
          if (error.code != 'PGRST202') rethrow;
          data = await _client.rpc('nhan_vien_kho_quet_kien_tu_dong',
            params: {'p_chuyen_xe_id': tripId, 'p_ma': code.trim()});
        }
      } else {
        data = await _client.rpc(
          action == 'XEP_CHANG_TIEP'
              ? 'nhan_vien_kho_quet_kien_chang_tiep'
              : 'nhan_vien_kho_quet_kien_chuyen',
          params: {
            'p_chuyen_xe_id': tripId,
            'p_ma': code.trim(),
            if (action != 'XEP_CHANG_TIEP') 'p_thao_tac': action,
          },
        );
      }
      final result = '$data';
      // Return scans already have their dedicated, authoritative journal entry.
      if (staffId != null && !isReturn) {
        await _ensureScanActivityLogged(
          code: code.trim(),
          action: action == 'TU_DONG' ? (result == 'DA_XEP_HANG' ? 'XEP_LEN_XE' : 'NHAP_KHO') : action == 'XEP_CHANG_TIEP' ? 'XEP_LEN_XE' : action,
          staffId: staffId,
          warehouseId: warehouseId,
          tripId: tripId,
          tripCode: tripCode,
          plate: plate,
        );
      }
      if (isReturn && result == 'DA_XEP_HANG') return 'DA_XEP_KIEN_HOAN';
      if (isReturn && result == 'DA_NHAP_KHO') return 'DA_NHAP_KIEN_HOAN';
      return result;
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(warehouseScanErrorMessage(error.message));
    }
  }

  Future<void> _ensureScanActivityLogged({
    required String code,
    required String action,
    required int staffId,
    required int tripId,
    int? warehouseId,
    String? tripCode,
    String? plate,
  }) async {
    try {
      final isUuid = RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      ).hasMatch(code);
      Map<String, dynamic>? order;
      if (isUuid) {
        order = await _client
            .from('don_hang')
            .select('id, khach_hang_id, trang_thai')
            .eq('ma_qr', code)
            .maybeSingle();
      }
      order ??= await _client
          .from('don_hang')
          .select('id, khach_hang_id, trang_thai')
          .ilike('ma_van_don', code)
          .maybeSingle();
      if (order == null) return;

      final orderId = (order['id'] as num).toInt();
      final recentThreshold = DateTime.now()
          .toUtc()
          .subtract(const Duration(seconds: 10))
          .toIso8601String();
      final existing = await _client
          .from('nhat_ky_don_hang')
          .select('id')
          .eq('nhan_vien_id', staffId)
          .eq('don_hang_id', orderId)
          .gte('thoi_gian', recentThreshold)
          .limit(1);
      if ((existing as List).isNotEmpty) return;

      final isLoad = action.toUpperCase() == 'XEP_LEN_XE';
      final tripLabel = (tripCode != null && tripCode.trim().isNotEmpty)
          ? tripCode.trim()
          : '#$tripId';
      final plateSuffix = (plate != null && plate.trim().isNotEmpty)
          ? ' (${plate.trim()})'
          : '';
      await _client.from('nhat_ky_don_hang').insert({
        'nhan_vien_id': staffId,
        'don_hang_id': orderId,
        'khach_hang_id': order['khach_hang_id'],
        'hanh_dong': isLoad
            ? 'Nhân viên kho đã quét xếp kiện lên xe'
            : 'Nhân viên kho đã quét dỡ kiện từ xe',
        'trang_thai_cu': order['trang_thai'],
        'trang_thai_moi': order['trang_thai'],
        'kho_id': warehouseId,
        'ghi_chu': isLoad
            ? 'Đã xếp kiện vào chuyến $tripLabel$plateSuffix'
            : 'Đã dỡ kiện từ chuyến $tripLabel$plateSuffix',
      });
    } catch (_) {
      // Không làm gián đoạn luồng quét nếu bổ sung nhật ký phụ lỗi.
    }
  }

  Future<String> confirmUnloadComplete({required int tripId, bool allowMissing = false}) async {
    try {
      final data = await _client.rpc(
        allowMissing ? 'nhan_vien_kho_xac_nhan_do_thieu' : 'nhan_vien_kho_xac_nhan_do_xong',
        params: {'p_chuyen_xe_id': tripId},
      );
      return '$data';
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(error.message);
    }
  }

  Future<String> sealTrip({
    required int tripId,
    required String sealCode,
  }) async {
    try {
      final data = await _client.rpc(
        'nhan_vien_kho_niem_phong_chuyen',
        params: {'p_chuyen_xe_id': tripId, 'p_ma_niem_phong': sealCode.trim()},
      );
      return '$data';
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(error.message);
    }
  }

  Future<String> unsealTrip({
    required int tripId,
    required String sealCode,
  }) async {
    try {
      final data = await _client.rpc(
        'nhan_vien_kho_mo_niem_phong_chuyen',
        params: {'p_chuyen_xe_id': tripId, 'p_ma_niem_phong': sealCode.trim()},
      );
      return '$data';
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(error.message);
    }
  }

  Future<String> confirmReturnedParcel(String code) async {
    try {
      return '${await _client.rpc('nhan_vien_kho_xac_nhan_kien_hoan', params: {'p_ma': code.trim()})}';
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(error.code == 'P0001' ? error.message : 'Không thể xác nhận kiện hoàn. Vui lòng thử lại.');
    }
  }

  Future<String> receiveParcel(String code) async {
    try {
      final data = await _client.rpc(
        'nhan_vien_kho_nhap_kien',
        params: {'p_ma': code.trim()},
      );
      return '$data';
    } on PostgrestException catch (error) {
      if (error.message.contains('Trạng thái kiện hàng (DEN_KHO_DICH) không cho phép nhập kho')) {
        throw const WarehouseEmployeeException(
          'Kiện đang ở trạng thái “Đến kho đích” nên không thể nhập bằng thao tác này. Hãy kiểm tra vị trí và lịch sử kiện trước khi tiếp tục.',
        );
      }
      throw WarehouseEmployeeException(error.message);
    }
  }

  /// Kiểm tra trạng thái kiện hàng (vị trí kho, chuyến xe đang gắn, lịch sử quét).
  Future<Map<String, dynamic>> inspectParcel(
    String code, {
    int? warehouseId,
  }) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      throw const WarehouseEmployeeException('Hãy nhập hoặc quét mã kiện hàng');
    }
    try {
      final data = await _client.rpc(
        'nhan_vien_kho_kiem_tra_kien',
        params: {'p_ma': trimmed},
      );
      return Map<String, dynamic>.from(data as Map);
    } on PostgrestException catch (error) {
      final missingRpc =
          error.code == 'PGRST202' ||
          error.code == '42883' ||
          error.message.contains('nhan_vien_kho_kiem_tra_kien');
      if (!missingRpc) {
        throw WarehouseEmployeeException(error.message);
      }
      return _inspectParcelFallback(trimmed, warehouseId: warehouseId);
    }
  }

  /// Gỡ kiện hàng bị quét nhầm hoặc còn rớt lại tại kho khỏi chuyến xe đang gắn.
  Future<Map<String, dynamic>> removeParcelFromTrip({
    required int orderId,
    required int tripId,
    int? warehouseId,
    int? staffId,
    String? reason,
  }) async {
    try {
      final data = await _client.rpc(
        'nhan_vien_kho_go_kien_khoi_chuyen',
        params: {
          'p_don_hang_id': orderId,
          'p_chuyen_xe_id': tripId,
          'p_ly_do': reason?.trim().isEmpty == true ? null : reason?.trim(),
        },
      );
      return Map<String, dynamic>.from(data as Map);
    } on PostgrestException catch (error) {
      final missingRpc =
          error.code == 'PGRST202' ||
          error.code == '42883' ||
          error.message.contains('nhan_vien_kho_go_kien_khoi_chuyen');
      if (!missingRpc) {
        throw WarehouseEmployeeException(error.message);
      }
      return _removeParcelFromTripFallback(
        orderId: orderId,
        tripId: tripId,
        warehouseId: warehouseId,
        staffId: staffId,
        reason: reason,
      );
    }
  }

  Future<Map<String, dynamic>> _inspectParcelFallback(
    String code, {
    int? warehouseId,
  }) async {
    try {
      Map<String, dynamic>? order;
      final isUuid = RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      ).hasMatch(code);
      if (isUuid) {
        order = await _client
            .from('don_hang')
            .select(
              'id, ma_van_don, trang_thai, can_nang, ngay_cap_nhat, '
              'kho_gui_id, kho_dich_id, kho_hien_tai_id, khach_hang_id',
            )
            .eq('ma_qr', code)
            .maybeSingle();
      }
      order ??= await _client
          .from('don_hang')
          .select(
            'id, ma_van_don, trang_thai, can_nang, ngay_cap_nhat, '
            'kho_gui_id, kho_dich_id, kho_hien_tai_id, khach_hang_id',
          )
          .ilike('ma_van_don', code)
          .maybeSingle();

      if (order == null) {
        throw const WarehouseEmployeeException(
          'Không tìm thấy kiện hàng với mã đã nhập',
        );
      }

      final orderId = (order['id'] as num).toInt();
      final khoIds = <int>{
        if (order['kho_gui_id'] != null) (order['kho_gui_id'] as num).toInt(),
        if (order['kho_dich_id'] != null) (order['kho_dich_id'] as num).toInt(),
        if (order['kho_hien_tai_id'] != null)
          (order['kho_hien_tai_id'] as num).toInt(),
      };

      final khoMap = <int, Map<String, dynamic>>{};
      if (khoIds.isNotEmpty) {
        final rows = await _client
            .from('kho_hang')
            .select('id, ma_kho, ten_kho')
            .inFilter('id', khoIds.toList());
        for (final row in (rows as List)) {
          final m = Map<String, dynamic>.from(row as Map);
          khoMap[(m['id'] as num).toInt()] = m;
        }
      }

      final khoGui = khoMap[(order['kho_gui_id'] as num?)?.toInt()];
      final khoDich = khoMap[(order['kho_dich_id'] as num?)?.toInt()];
      final khoHt = khoMap[(order['kho_hien_tai_id'] as num?)?.toInt()];

      Map<String, dynamic>? activeTrip;
      bool canRemove = false;
      String? cannotRemoveReason;

      final detailRows = await _client
          .from('chi_tiet_chuyen_xe')
          .select(
            'id, chuyen_xe_id, chuyen_xe_chang_id, trang_thai, '
            'da_quet_nhap_kho, ngay_xep_hang',
          )
          .eq('don_hang_id', orderId)
          .order('ngay_xep_hang', ascending: false);

      for (final raw in (detailRows as List)) {
        final ct = Map<String, dynamic>.from(raw as Map);
        final cxId = (ct['chuyen_xe_id'] as num).toInt();
        final cx = await _client
            .from('chuyen_xe')
            .select('id, ma_chuyen, trang_thai, xe_id')
            .eq('id', cxId)
            .maybeSingle();
        if (cx == null) continue;
        final cxStatus = '${cx['trang_thai'] ?? ''}';
        if (cxStatus == 'DA_HOAN_THANH' || cxStatus == 'DA_HUY') continue;

        final xe = cx['xe_id'] == null
            ? null
            : await _client
                  .from('xe')
                  .select('bien_so_xe, tai_xe_id')
                  .eq('id', cx['xe_id'])
                  .maybeSingle();
        Map<String, dynamic>? leg;
        if (ct['chuyen_xe_chang_id'] != null) {
          leg = await _client
              .from('chuyen_xe_chang')
              .select('id, kho_di_id, kho_den_id')
              .eq('id', ct['chuyen_xe_chang_id'])
              .maybeSingle();
        }
        leg ??= await _client
            .from('chuyen_xe_chang')
            .select('id, kho_di_id, kho_den_id')
            .eq('chuyen_xe_id', cxId)
            .order('thu_tu_chuyen')
            .limit(1)
            .maybeSingle();

        final legKhoIds = <int>{
          if (leg?['kho_di_id'] != null) (leg!['kho_di_id'] as num).toInt(),
          if (leg?['kho_den_id'] != null) (leg!['kho_den_id'] as num).toInt(),
        };
        for (final kid in legKhoIds) {
          if (!khoMap.containsKey(kid)) {
            final row = await _client
                .from('kho_hang')
                .select('id, ma_kho, ten_kho')
                .eq('id', kid)
                .maybeSingle();
            if (row != null) khoMap[kid] = Map<String, dynamic>.from(row);
          }
        }

        final sealedRow = await _client
            .from('niem_phong_xe')
            .select('id')
            .eq('chuyen_xe_id', cxId)
            .eq('trang_thai', 'DA_NIEM_PHONG')
            .limit(1)
            .maybeSingle();

        bool unloaded =
            ct['da_quet_nhap_kho'] == true || ct['trang_thai'] == 'DA_DO_HANG';
        if (!unloaded && ct['chuyen_xe_chang_id'] != null) {
          try {
            final scanRow = await _client
                .from('quet_nhap_kho_chang')
                .select('id')
                .eq('chuyen_xe_chang_id', ct['chuyen_xe_chang_id'])
                .eq('don_hang_id', orderId)
                .limit(1)
                .maybeSingle();
            if (scanRow != null) unloaded = true;
          } catch (_) {}
        }

        final khoDiId = (leg?['kho_di_id'] as num?)?.toInt();
        final khoDenId = (leg?['kho_den_id'] as num?)?.toInt();
        final currentKhoId = (order['kho_hien_tai_id'] as num?)?.toInt();

        activeTrip = {
          'chi_tiet_id': ct['id'],
          'chuyen_xe_id': cxId,
          'ma_chuyen': cx['ma_chuyen'],
          'bien_so_xe': xe?['bien_so_xe'],
          'trang_thai_chuyen': cxStatus,
          'trang_thai_kien_tren_chuyen': ct['trang_thai'],
          'da_quet_nhap_kho': unloaded,
          'da_niem_phong': sealedRow != null,
          'kho_di_id': khoDiId,
          'kho_den_id': khoDenId,
          'ten_kho_di': khoMap[khoDiId]?['ten_kho'],
          'ten_kho_den': khoMap[khoDenId]?['ten_kho'],
          'ngay_xep_hang': ct['ngay_xep_hang'],
        };

        if (unloaded) {
          canRemove = false;
          cannotRemoveReason = 'Kiện đã được quét dỡ nhập tại kho đến';
        } else if (warehouseId == null ||
            currentKhoId == warehouseId ||
            khoDiId == warehouseId) {
          canRemove = true;
        } else {
          canRemove = false;
          cannotRemoveReason =
              'Chỉ kho xuất phát hoặc kho đang giữ kiện mới được gỡ khỏi chuyến xe';
        }
        break;
      }

      List<Map<String, dynamic>> logs = const [];
      try {
        final rawLogs = await _client
            .from('nhat_ky_don_hang')
            .select('hanh_dong, ghi_chu, thoi_gian, kho_id')
            .eq('don_hang_id', orderId)
            .order('thoi_gian', ascending: false)
            .limit(5);
        logs = (rawLogs as List).map((item) {
          final m = Map<String, dynamic>.from(item as Map);
          final kid = (m['kho_id'] as num?)?.toInt();
          return {
            'hanh_dong': m['hanh_dong'],
            'ghi_chu': m['ghi_chu'],
            'thoi_gian': m['thoi_gian'],
            'ten_kho': khoMap[kid]?['ten_kho'],
          };
        }).toList();
      } catch (_) {}

      final currentKhoId = (order['kho_hien_tai_id'] as num?)?.toInt();
      return {
        'don_hang': {
          'id': orderId,
          'ma_van_don': order['ma_van_don'],
          'trang_thai': order['trang_thai'],
          'can_nang': order['can_nang'],
          'ngay_cap_nhat': order['ngay_cap_nhat'],
          'kho_gui_id': order['kho_gui_id'],
          'ma_kho_gui': khoGui?['ma_kho'],
          'ten_kho_gui': khoGui?['ten_kho'],
          'kho_dich_id': order['kho_dich_id'],
          'ma_kho_dich': khoDich?['ma_kho'],
          'ten_kho_dich': khoDich?['ten_kho'],
          'kho_hien_tai_id': currentKhoId,
          'ma_kho_hien_tai': khoHt?['ma_kho'],
          'ten_kho_hien_tai': khoHt?['ten_kho'],
          'o_tai_kho_nay': warehouseId != null && currentKhoId == warehouseId,
        },
        'chuyen_xe_hien_tai': activeTrip,
        'co_the_go_khoi_xe': canRemove,
        'ly_do_khong_the_go': cannotRemoveReason,
        'nhat_ky_gan_day': logs,
      };
    } on WarehouseEmployeeException {
      rethrow;
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(error.message);
    }
  }

  Future<Map<String, dynamic>> _removeParcelFromTripFallback({
    required int orderId,
    required int tripId,
    int? warehouseId,
    int? staffId,
    String? reason,
  }) async {
    try {
      final order = await _client
          .from('don_hang')
          .select('id, ma_van_don, trang_thai, kho_dich_id, khach_hang_id')
          .eq('id', orderId)
          .maybeSingle();
      if (order == null) {
        throw const WarehouseEmployeeException('Không tìm thấy kiện hàng');
      }

      final trip = await _client
          .from('chuyen_xe')
          .select('id, ma_chuyen, trang_thai, xe_id')
          .eq('id', tripId)
          .maybeSingle();
      if (trip == null) {
        throw const WarehouseEmployeeException('Không tìm thấy chuyến xe');
      }
      final tripStatus = '${trip['trang_thai'] ?? ''}';
      if (tripStatus == 'DA_HOAN_THANH' || tripStatus == 'DA_HUY') {
        throw const WarehouseEmployeeException(
          'Chuyến xe đã kết thúc, không thể gỡ kiện',
        );
      }

      final detail = await _client
          .from('chi_tiet_chuyen_xe')
          .select('id, trang_thai, da_quet_nhap_kho')
          .eq('chuyen_xe_id', tripId)
          .eq('don_hang_id', orderId)
          .maybeSingle();
      if (detail == null) {
        throw const WarehouseEmployeeException(
          'Kiện hàng không còn gắn trên chuyến xe này',
        );
      }
      if (detail['da_quet_nhap_kho'] == true ||
          detail['trang_thai'] == 'DA_DO_HANG') {
        throw const WarehouseEmployeeException(
          'Kiện hàng đã được quét nhập tại kho đến, không thể gỡ khỏi chuyến',
        );
      }

      await _client
          .from('chi_tiet_chuyen_xe')
          .delete()
          .eq('id', detail['id']);

      final khoDichId = (order['kho_dich_id'] as num?)?.toInt();
      final newStatus = (warehouseId != null && khoDichId == warehouseId)
          ? 'DEN_KHO_DICH'
          : 'DEN_KHO_TRUNG_CHUYEN';

      final updatePayload = <String, dynamic>{
        'trang_thai': newStatus,
        'ngay_cap_nhat': DateTime.now().toUtc().toIso8601String(),
      };
      if (warehouseId != null) updatePayload['kho_hien_tai_id'] = warehouseId;
      if (staffId != null) updatePayload['nhan_vien_hien_tai_id'] = staffId;

      await _client.from('don_hang').update(updatePayload).eq('id', orderId);

      if (tripStatus == 'DANG_XEP_HANG') {
        final remaining = await _client
            .from('chi_tiet_chuyen_xe')
            .select('id')
            .eq('chuyen_xe_id', tripId)
            .limit(1);
        final sealed = await _client
            .from('niem_phong_xe')
            .select('id')
            .eq('chuyen_xe_id', tripId)
            .eq('trang_thai', 'DA_NIEM_PHONG')
            .limit(1);
        if ((remaining as List).isEmpty && (sealed as List).isEmpty) {
          await _client
              .from('chuyen_xe')
              .update({
                'trang_thai': 'CHO_KHOI_HANH',
                'ngay_cap_nhat': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', tripId);
        }
      }

      final cleanReason = reason?.trim() ?? '';
      await _client.from('nhat_ky_don_hang').insert({
        'nhan_vien_id': staffId,
        'don_hang_id': orderId,
        'khach_hang_id': order['khach_hang_id'],
        'hanh_dong': 'Nhân viên kho gỡ kiện khỏi chuyến xe',
        'trang_thai_cu': order['trang_thai'],
        'trang_thai_moi': newStatus,
        'kho_id': warehouseId,
        'ghi_chu':
            'Đã gỡ kiện khỏi chuyến ${trip['ma_chuyen'] ?? '#$tripId'}'
            '${cleanReason.isEmpty ? ' • Kiện còn ở lại tại kho' : ' • Lý do: $cleanReason'}',
      });

      return {
        'ok': true,
        'ma_van_don': order['ma_van_don'],
        'ma_chuyen': trip['ma_chuyen'],
        'trang_thai_moi': newStatus,
      };
    } on WarehouseEmployeeException {
      rethrow;
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(error.message);
    }
  }

  /// Lịch sử toàn bộ tác vụ nhân viên kho đã thực hiện:
  /// quét nhập kho, quét xếp lên xe, quét dỡ xe, gỡ kiện khỏi xe, niêm phong & mở niêm phong.
  Future<List<Map<String, dynamic>>> activityHistory({
    int? staffId,
    int limit = 100,
  }) async {
    try {
      final data = await _client.rpc(
        'nhan_vien_kho_lich_su_thao_tac',
        params: {'p_limit': limit},
      );
      return List<Map<String, dynamic>>.from(
        (data as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    } on PostgrestException catch (error) {
      final missingRpc =
          error.code == 'PGRST202' ||
          error.code == '42883' ||
          error.message.contains('nhan_vien_kho_lich_su_thao_tac');
      if (!missingRpc) {
        throw WarehouseEmployeeException(error.message);
      }
      if (staffId == null) return const [];
      return _activityHistoryFallback(staffId: staffId, limit: limit);
    }
  }

  Future<List<Map<String, dynamic>>> _activityHistoryFallback({
    required int staffId,
    required int limit,
  }) async {
    final events = <Map<String, dynamic>>[];
    final orderIds = <int>{};
    final tripIds = <int>{};
    final khoIds = <int>{};

    // 1. Nhật ký đơn hàng của nhân viên
    final rawLogs = <Map<String, dynamic>>[];
    try {
      final rows = await _client
          .from('nhat_ky_don_hang')
          .select('id, don_hang_id, hanh_dong, ghi_chu, kho_id, thoi_gian')
          .eq('nhan_vien_id', staffId)
          .order('thoi_gian', ascending: false)
          .limit(limit);
      for (final row in (rows as List)) {
        final m = Map<String, dynamic>.from(row as Map);
        rawLogs.add(m);
        if (m['don_hang_id'] != null) {
          orderIds.add((m['don_hang_id'] as num).toInt());
        }
        if (m['kho_id'] != null) khoIds.add((m['kho_id'] as num).toInt());
      }
    } catch (_) {}

    // 2. Niêm phong & mở niêm phong xe
    final rawSeals = <Map<String, dynamic>>[];
    try {
      final rows = await _client
          .from('niem_phong_xe')
          .select(
            'id, chuyen_xe_id, ma_niem_phong, kho_niem_phong_id, '
            'nguoi_niem_phong_id, thoi_gian_niem_phong, '
            'kho_mo_niem_phong_id, nguoi_mo_id, thoi_gian_mo',
          )
          .or('nguoi_niem_phong_id.eq.$staffId,nguoi_mo_id.eq.$staffId')
          .order('thoi_gian_niem_phong', ascending: false)
          .limit(limit);
      for (final row in (rows as List)) {
        final m = Map<String, dynamic>.from(row as Map);
        rawSeals.add(m);
        if (m['chuyen_xe_id'] != null) {
          tripIds.add((m['chuyen_xe_id'] as num).toInt());
        }
        if (m['kho_niem_phong_id'] != null) {
          khoIds.add((m['kho_niem_phong_id'] as num).toInt());
        }
        if (m['kho_mo_niem_phong_id'] != null) {
          khoIds.add((m['kho_mo_niem_phong_id'] as num).toInt());
        }
      }
    } catch (_) {}

    // 3. Quét dỡ kiện theo chặng
    final rawUnloads = <Map<String, dynamic>>[];
    final legIds = <int>{};
    try {
      final rows = await _client
          .from('quet_nhap_kho_chang')
          .select(
            'id, chuyen_xe_chang_id, don_hang_id, kho_hang_id, quet_luc',
          )
          .eq('nhan_vien_id', staffId)
          .order('quet_luc', ascending: false)
          .limit(limit);
      for (final row in (rows as List)) {
        final m = Map<String, dynamic>.from(row as Map);
        rawUnloads.add(m);
        if (m['don_hang_id'] != null) {
          orderIds.add((m['don_hang_id'] as num).toInt());
        }
        if (m['kho_hang_id'] != null) {
          khoIds.add((m['kho_hang_id'] as num).toInt());
        }
        if (m['chuyen_xe_chang_id'] != null) {
          legIds.add((m['chuyen_xe_chang_id'] as num).toInt());
        }
      }
    } catch (_) {}

    // Tra cứu map phụ trợ: chặng -> chuyến -> xe, đơn hàng, kho
    final legToTrip = <int, int>{};
    if (legIds.isNotEmpty) {
      try {
        final rows = await _client
            .from('chuyen_xe_chang')
            .select('id, chuyen_xe_id')
            .inFilter('id', legIds.toList());
        for (final row in (rows as List)) {
          final m = Map<String, dynamic>.from(row as Map);
          final lid = (m['id'] as num).toInt();
          final tid = (m['chuyen_xe_id'] as num).toInt();
          legToTrip[lid] = tid;
          tripIds.add(tid);
        }
      } catch (_) {}
    }

    final orderMap = <int, Map<String, dynamic>>{};
    if (orderIds.isNotEmpty) {
      try {
        final rows = await _client
            .from('don_hang')
            .select('id, ma_van_don, can_nang')
            .inFilter('id', orderIds.toList());
        for (final row in (rows as List)) {
          final m = Map<String, dynamic>.from(row as Map);
          orderMap[(m['id'] as num).toInt()] = m;
        }
      } catch (_) {}
    }

    final tripMap = <int, Map<String, dynamic>>{};
    final xeIds = <int>{};
    if (tripIds.isNotEmpty) {
      try {
        final rows = await _client
            .from('chuyen_xe')
            .select('id, ma_chuyen, xe_id')
            .inFilter('id', tripIds.toList());
        for (final row in (rows as List)) {
          final m = Map<String, dynamic>.from(row as Map);
          tripMap[(m['id'] as num).toInt()] = m;
          if (m['xe_id'] != null) xeIds.add((m['xe_id'] as num).toInt());
        }
      } catch (_) {}
    }

    final xeMap = <int, String>{};
    if (xeIds.isNotEmpty) {
      try {
        final rows = await _client
            .from('xe')
            .select('id, bien_so_xe')
            .inFilter('id', xeIds.toList());
        for (final row in (rows as List)) {
          final m = Map<String, dynamic>.from(row as Map);
          xeMap[(m['id'] as num).toInt()] = '${m['bien_so_xe'] ?? ''}';
        }
      } catch (_) {}
    }

    final khoMap = <int, String>{};
    if (khoIds.isNotEmpty) {
      try {
        final rows = await _client
            .from('kho_hang')
            .select('id, ten_kho')
            .inFilter('id', khoIds.toList());
        for (final row in (rows as List)) {
          final m = Map<String, dynamic>.from(row as Map);
          khoMap[(m['id'] as num).toInt()] = '${m['ten_kho'] ?? ''}';
        }
      } catch (_) {}
    }

    // Gộp nhat_ky_don_hang
    final unloadLogTimes = <int, List<DateTime>>{};
    for (final m in rawLogs) {
      final actionText = '${m['hanh_dong'] ?? ''}';
      final lower = actionText.toLowerCase();
      final loai = lower.contains('gỡ kiện')
          ? 'GO_KIEN'
          : lower.contains('xếp kiện')
          ? 'XEP_LEN_XE'
          : lower.contains('dỡ kiện')
          ? 'DO_XE'
          : 'NHAP_KHO';
      final oid = (m['don_hang_id'] as num?)?.toInt();
      final kid = (m['kho_id'] as num?)?.toInt();
      final ord = oid == null ? null : orderMap[oid];
      final ts = DateTime.tryParse('${m['thoi_gian'] ?? ''}');
      if (loai == 'DO_XE' && oid != null && ts != null) {
        unloadLogTimes.putIfAbsent(oid, () => []).add(ts);
      }
      events.add({
        'id': 'nk-${m['id']}',
        'loai': loai,
        'tieu_de': actionText,
        'ghi_chu': '${m['ghi_chu'] ?? ''}',
        'ma_van_don': ord?['ma_van_don'],
        'can_nang': ord?['can_nang'],
        'ma_chuyen': null,
        'bien_so_xe': null,
        'ma_niem_phong': null,
        'ten_kho': kid == null ? null : khoMap[kid],
        'thoi_gian': m['thoi_gian'],
      });
    }

    // Gộp quet_nhap_kho_chang (tránh trùng với nhat_ky_don_hang)
    for (final m in rawUnloads) {
      final oid = (m['don_hang_id'] as num?)?.toInt();
      final ts = DateTime.tryParse('${m['quet_luc'] ?? ''}');
      if (oid != null && ts != null) {
        final alreadyLogged = (unloadLogTimes[oid] ?? const []).any(
          (t) => t.difference(ts).inSeconds.abs() < 10,
        );
        if (alreadyLogged) continue;
      }
      final lid = (m['chuyen_xe_chang_id'] as num?)?.toInt();
      final tid = lid == null ? null : legToTrip[lid];
      final trip = tid == null ? null : tripMap[tid];
      final xid = (trip?['xe_id'] as num?)?.toInt();
      final plate = xid == null ? null : xeMap[xid];
      final kid = (m['kho_hang_id'] as num?)?.toInt();
      final ord = oid == null ? null : orderMap[oid];
      events.add({
        'id': 'qn-${m['id']}',
        'loai': 'DO_XE',
        'tieu_de': 'Quét dỡ kiện từ xe',
        'ghi_chu':
            'Đã dỡ kiện từ chuyến ${trip?['ma_chuyen'] ?? (tid == null ? '' : '#$tid')}',
        'ma_van_don': ord?['ma_van_don'],
        'can_nang': ord?['can_nang'],
        'ma_chuyen': trip?['ma_chuyen'],
        'bien_so_xe': plate,
        'ma_niem_phong': null,
        'ten_kho': kid == null ? null : khoMap[kid],
        'thoi_gian': m['quet_luc'],
      });
    }

    // Gộp niem_phong_xe
    for (final m in rawSeals) {
      final tid = (m['chuyen_xe_id'] as num?)?.toInt();
      final trip = tid == null ? null : tripMap[tid];
      final xid = (trip?['xe_id'] as num?)?.toInt();
      final plate = xid == null ? null : xeMap[xid];
      final sealCode = '${m['ma_niem_phong'] ?? ''}';
      if ((m['nguoi_niem_phong_id'] as num?)?.toInt() == staffId) {
        final kid = (m['kho_niem_phong_id'] as num?)?.toInt();
        events.add({
          'id': 'np-${m['id']}',
          'loai': 'NIEM_PHONG',
          'tieu_de': 'Niêm phong chuyến xe',
          'ghi_chu':
              'Đã niêm phong xe ${plate ?? ''} • Mã dây: $sealCode'.trim(),
          'ma_van_don': null,
          'can_nang': null,
          'ma_chuyen': trip?['ma_chuyen'],
          'bien_so_xe': plate,
          'ma_niem_phong': sealCode,
          'ten_kho': kid == null ? null : khoMap[kid],
          'thoi_gian': m['thoi_gian_niem_phong'],
        });
      }
      if ((m['nguoi_mo_id'] as num?)?.toInt() == staffId &&
          m['thoi_gian_mo'] != null) {
        final kid = (m['kho_mo_niem_phong_id'] as num?)?.toInt();
        events.add({
          'id': 'mnp-${m['id']}',
          'loai': 'MO_NIEM_PHONG',
          'tieu_de': 'Mở niêm phong chuyến xe',
          'ghi_chu':
              'Đã kiểm tra và mở niêm phong xe ${plate ?? ''} • Mã dây: $sealCode'
                  .trim(),
          'ma_van_don': null,
          'can_nang': null,
          'ma_chuyen': trip?['ma_chuyen'],
          'bien_so_xe': plate,
          'ma_niem_phong': sealCode,
          'ten_kho': kid == null ? null : khoMap[kid],
          'thoi_gian': m['thoi_gian_mo'],
        });
      }
    }

    events.sort((a, b) {
      final ta =
          DateTime.tryParse('${a['thoi_gian'] ?? ''}') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final tb =
          DateTime.tryParse('${b['thoi_gian'] ?? ''}') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return tb.compareTo(ta);
    });
    return events.take(limit).toList();
  }

  Future<void> createLevel2Warehouse({
    required String name,
    required String address,
    required String province,
    required String ward,
    String? phone,
  }) async {
    try {
      await _client.rpc(
        'nhan_vien_tao_kho_cap_2',
        params: {
          'p_ten_kho': name.trim(),
          'p_dia_chi': address.trim(),
          'p_tinh_thanh': province.trim(),
          'p_phuong_xa': ward.trim(),
          'p_so_dien_thoai': phone?.trim(),
        },
      );
    } on PostgrestException catch (error) {
      throw WarehouseEmployeeException(error.message);
    }
  }
}

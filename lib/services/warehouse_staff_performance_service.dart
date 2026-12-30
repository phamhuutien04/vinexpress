import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/supabase_config.dart';

class WarehouseStaffPerformanceException implements Exception {
  const WarehouseStaffPerformanceException(this.message);
  final String message;
}

class WarehouseStaffPerformancePage {
  const WarehouseStaffPerformancePage({
    required this.summary,
    required this.items,
    required this.hasMore,
  });
  final Map<String, dynamic> summary;
  final List<Map<String, dynamic>> items;
  final bool hasMore;
}

class WarehouseStaffPerformanceService {
  WarehouseStaffPerformanceService({SupabaseClient? client})
    : _override = client;
  final SupabaseClient? _override;
  SupabaseClient get _client => _override ?? SupabaseConfig.client;
  Future<WarehouseStaffPerformancePage> lookup({
    required int warehouseId,
    required DateTime from,
    required DateTime until,
    String? role,
    String query = '',
    int? employeeId,
    String? kind,
    int offset = 0,
  }) async {
    try {
      final data = Map<String, dynamic>.from(
        await _client
                .rpc(
                  'quan_ly_kho_hieu_suat_giao_nhan',
                  params: {
                    'p_kho_id': warehouseId,
                    'p_tu': from.toUtc().toIso8601String(),
                    'p_den': until.toUtc().toIso8601String(),
                    'p_vai_tro': role,
                    'p_tu_khoa': query.trim(),
                    'p_nhan_vien_id': employeeId,
                    'p_loai': kind,
                    'p_offset': offset,
                  },
                )
                .timeout(const Duration(seconds: 15))
            as Map,
      );
      return WarehouseStaffPerformancePage(
        summary: Map<String, dynamic>.from(data['summary'] as Map),
        items: (data['items'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
        hasMore: data['has_more'] == true,
      );
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') {
        throw const WarehouseStaffPerformanceException(
          'Chưa có thống kê giao nhận. Hãy chạy SQL 32 trên Supabase.',
        );
      }
      if (e.code == 'P0001') {
        throw WarehouseStaffPerformanceException(e.message);
      }
      if (e.code == '42501') {
        throw const WarehouseStaffPerformanceException(
          'Bạn không có quyền xem thống kê kho này.',
        );
      }
      throw const WarehouseStaffPerformanceException(
        'Không tải được thống kê giao nhận. Hãy thử lại.',
      );
    } catch (e) {
      if (e is WarehouseStaffPerformanceException) rethrow;
      throw const WarehouseStaffPerformanceException(
        'Không thể kết nối để tải thống kê. Hãy thử lại.',
      );
    }
  }
}

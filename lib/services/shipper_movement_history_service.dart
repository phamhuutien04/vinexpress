import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/supabase_config.dart';

class MovementHistoryException implements Exception {
  const MovementHistoryException(this.message);
  final String message;
}

class MovementHistoryPage {
  const MovementHistoryPage(this.items, this.hasMore);
  final List<Map<String, dynamic>> items;
  final bool hasMore;
}

class ShipperMovementHistoryService {
  ShipperMovementHistoryService({SupabaseClient? client}) : _override = client;
  final SupabaseClient? _override;
  SupabaseClient get _client => _override ?? SupabaseConfig.client;

  Future<MovementHistoryPage> lookup({
    required DateTime from,
    required DateTime until,
    String query = '',
    int offset = 0,
  }) => _read('admin_tra_cuu_hanh_trinh_shipper', {
    'p_tu': from.toUtc().toIso8601String(),
    'p_den': until.toUtc().toIso8601String(),
    'p_tu_khoa': query.trim(),
    'p_offset': offset,
  });

  Future<MovementHistoryPage> points({
    required int employeeId,
    required int orderId,
    required DateTime from,
    required DateTime until,
    int afterId = 0,
  }) => _read('admin_diem_hanh_trinh_shipper', {
    'p_nhan_vien_id': employeeId,
    'p_don_hang_id': orderId,
    'p_tu': from.toUtc().toIso8601String(),
    'p_den': until.toUtc().toIso8601String(),
    'p_sau_id': afterId,
  });

  Future<MovementHistoryPage> _read(
    String rpc,
    Map<String, dynamic> params,
  ) async {
    try {
      final data = Map<String, dynamic>.from(
        await _client
                .rpc(rpc, params: params)
                .timeout(const Duration(seconds: 15))
            as Map,
      );
      return MovementHistoryPage(
        (data['items'] as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(),
        data['has_more'] == true,
      );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202') {
        throw const MovementHistoryException(
          'Chưa cập nhật lịch sử di chuyển. Hãy chạy SQL 30 trên Supabase.',
        );
      }
      if (error.code == 'P0001' || error.code == '42501') {
        throw MovementHistoryException(
          error.code == '42501'
              ? 'Bạn không có quyền xem hành trình.'
              : error.message,
        );
      }
      throw const MovementHistoryException(
        'Không tải được lịch sử di chuyển. Hãy thử lại.',
      );
    } catch (error) {
      if (error is MovementHistoryException) rethrow;
      throw const MovementHistoryException(
        'Không kết nối được máy chủ. Hãy kiểm tra mạng và thử lại.',
      );
    }
  }
}

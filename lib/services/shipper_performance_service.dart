import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/supabase_config.dart';

class ShipperPerformanceException implements Exception {
  const ShipperPerformanceException(this.message);
  final String message;
}

class ShipperPerformancePage {
  const ShipperPerformancePage({
    required this.summary,
    required this.items,
    required this.hasMore,
  });
  final Map<String, dynamic> summary;
  final List<Map<String, dynamic>> items;
  final bool hasMore;
}

class ShipperPerformanceService {
  ShipperPerformanceService({SupabaseClient? client}) : _override = client;
  final SupabaseClient? _override;
  SupabaseClient get _client => _override ?? SupabaseConfig.client;
  Future<ShipperPerformancePage> lookup({
    DateTime? from,
    DateTime? until,
    String query = '',
    int? employeeId,
    String? kind,
    int offset = 0,
  }) async {
    try {
      final data = Map<String, dynamic>.from(
        await _client
                .rpc(
                  'admin_hieu_suat_shipper_chang_ngan',
                  params: {
                    'p_tu': from?.toUtc().toIso8601String(),
                    'p_den': until?.toUtc().toIso8601String(),
                    'p_tu_khoa': query.trim(),
                    'p_nhan_vien_id': employeeId,
                    'p_loai': kind,
                    'p_offset': offset,
                  },
                )
                .timeout(const Duration(seconds: 15))
            as Map,
      );
      return ShipperPerformancePage(
        summary: Map<String, dynamic>.from(data['summary'] as Map),
        items: (data['items'] as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(),
        hasMore: data['has_more'] == true,
      );
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') {
        throw const ShipperPerformanceException(
          'Chưa có thống kê shipper. Hãy chạy SQL 31 trên Supabase.',
        );
      }
      if (e.code == 'P0001') throw ShipperPerformanceException(e.message);
      if (e.code == '42501') {
        throw const ShipperPerformanceException(
          'Bạn không có quyền xem thống kê shipper.',
        );
      }
      throw const ShipperPerformanceException(
        'Không tải được thống kê shipper. Hãy thử lại.',
      );
    } catch (e) {
      if (e is ShipperPerformanceException) rethrow;
      throw const ShipperPerformanceException(
        'Không thể kết nối để tải thống kê. Hãy thử lại.',
      );
    }
  }
}

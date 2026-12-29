import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/supabase_config.dart';

class OperationsAuditException implements Exception {
  const OperationsAuditException(this.message);
  final String message;
}

class OperationsAuditPage {
  const OperationsAuditPage({required this.items, required this.hasMore});
  final List<Map<String, dynamic>> items;
  final bool hasMore;
}

class OperationsAuditService {
  OperationsAuditService({SupabaseClient? client}) : _clientOverride = client;
  final SupabaseClient? _clientOverride;
  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  Future<OperationsAuditPage> lookup({int? warehouseId, String query = '',
    String? kind, DateTime? from, DateTime? until, int offset = 0}) async {
    try {
      final data = await _client.rpc('tra_cuu_thao_tac_kho', params: {
        'p_kho_id': warehouseId, 'p_tu_khoa': query.trim(), 'p_loai': kind,
        'p_tu': from?.toUtc().toIso8601String(),
        'p_den': until?.toUtc().toIso8601String(), 'p_limit': 50, 'p_offset': offset,
      }).timeout(const Duration(seconds: 15));
      final result = Map<String, dynamic>.from(data as Map);
      return OperationsAuditPage(items: (result['items'] as List)
          .map((row) => Map<String, dynamic>.from(row as Map)).toList(),
        hasMore: result['has_more'] == true);
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202') {
        throw const OperationsAuditException('Chưa cập nhật chức năng tra cứu thao tác. Cần chạy SQL 29 trên Supabase.');
      }
      if (error.code == 'P0001' || error.code == '42501') {
        throw OperationsAuditException(error.code == '42501'
            ? 'Bạn không có quyền xem nhật ký này.' : error.message);
      }
      throw const OperationsAuditException('Không thể tải nhật ký thao tác. Vui lòng thử lại.');
    } catch (error) {
      if (error is OperationsAuditException) rethrow;
      throw const OperationsAuditException('Không thể kết nối để tải nhật ký. Hãy kiểm tra mạng và thử lại.');
    }
  }
}

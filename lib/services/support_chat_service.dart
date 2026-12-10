import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';

class SupportChatException implements Exception {
  const SupportChatException(this.message);
  final String message;
}

class SupportChatService {
  SupportChatService({SupabaseClient? client}) : _clientOverride = client;

  final SupabaseClient? _clientOverride;
  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  Future<List<Map<String, dynamic>>> getMessages({String? userAuthId}) async {
    try {
      final data = await _client.rpc(
        'cskh_danh_sach_tin_nhan',
        params: {'p_user_auth_id': userAuthId},
      );
      return List<Map<String, dynamic>>.from(
        (data as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' ||
          error.message.contains('cskh_danh_sach_tin_nhan')) {
        throw const SupportChatException(
          'Chưa cài đặt bảng CSKH trên Supabase. Hãy chạy file SQL 20261210000007_cskh_support_chat.sql.',
        );
      }
      throw SupportChatException(error.message);
    }
  }

  Future<void> sendMessage({required String content, String? userAuthId}) async {
    try {
      await _client.rpc(
        'cskh_gui_tin_nhan',
        params: {
          'p_noi_dung': content.trim(),
          'p_user_auth_id': userAuthId,
        },
      );
    } on PostgrestException catch (error) {
      throw SupportChatException(error.message);
    }
  }

  Future<List<Map<String, dynamic>>> getAdminThreads() async {
    try {
      final data = await _client.rpc('admin_danh_sach_hoi_thoai_cskh');
      return List<Map<String, dynamic>>.from(
        (data as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' ||
          error.message.contains('admin_danh_sach_hoi_thoai_cskh')) {
        return const [];
      }
      throw SupportChatException(error.message);
    }
  }

  Future<int> getAdminUnreadCount() async {
    try {
      final threads = await getAdminThreads();
      return threads.fold<int>(
        0,
        (sum, t) => sum + ((t['so_chua_doc'] as num?)?.toInt() ?? 0),
      );
    } catch (_) {
      return 0;
    }
  }

  Future<int> getUserUnreadCount() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return 0;
    try {
      final rows = await _client
          .from('tin_nhan_cskh')
          .select('id')
          .eq('user_auth_id', uid)
          .eq('nguoi_gui_la_admin', true)
          .eq('da_doc', false);
      return (rows as List).length;
    } catch (_) {
      return 0;
    }
  }

  RealtimeChannel subscribeThread({
    String? userAuthId,
    required VoidCallback onChanged,
  }) {
    final targetId = userAuthId ?? _client.auth.currentUser?.id;
    final channel = _client.channel(
      'cskh-chat-${targetId ?? 'all'}-${DateTime.now().microsecondsSinceEpoch}',
    );
    if (targetId != null && targetId.isNotEmpty) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'tin_nhan_cskh',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_auth_id',
          value: targetId,
        ),
        callback: (_) => onChanged(),
      );
    } else {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'tin_nhan_cskh',
        callback: (_) => onChanged(),
      );
    }
    return channel.subscribe();
  }
}

typedef VoidCallback = void Function();

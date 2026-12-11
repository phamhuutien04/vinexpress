import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';

class AiAssistantException implements Exception {
  const AiAssistantException(this.message);
  final String message;
}

class AiChatMessage {
  const AiChatMessage({
    required this.role,
    required this.content,
    required this.timestamp,
  });

  final String role; // 'user' | 'assistant'
  final String content;
  final DateTime timestamp;

  bool get isUser => role == 'user';

  Map<String, dynamic> toJson() => {
    'role': role,
    'content': content,
    'timestamp': timestamp.toIso8601String(),
  };

  factory AiChatMessage.fromJson(Map<String, dynamic> json) => AiChatMessage(
    role: '${json['role'] ?? 'assistant'}',
    content: '${json['content'] ?? ''}',
    timestamp:
        DateTime.tryParse('${json['timestamp'] ?? ''}') ?? DateTime.now(),
  );
}

class AiAssistantService {
  AiAssistantService({SupabaseClient? client}) : _clientOverride = client;

  final SupabaseClient? _clientOverride;
  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  static const _maxStoredMessages = 40;

  String get _storageKey {
    final uid = _client.auth.currentUser?.id ?? 'guest';
    return 'vinexpress_ai_chat_$uid';
  }

  Future<List<AiChatMessage>> loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => AiChatMessage.fromJson(Map<String, dynamic>.from(e)))
          .where((m) => m.content.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveHistory(List<AiChatMessage> messages) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final trimmed = messages.length > _maxStoredMessages
          ? messages.sublist(messages.length - _maxStoredMessages)
          : messages;
      await prefs.setString(
        _storageKey,
        jsonEncode(trimmed.map((m) => m.toJson()).toList()),
      );
    } catch (_) {
      // Bỏ qua lỗi bộ nhớ cục bộ.
    }
  }

  Future<void> clearHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
    } catch (_) {}
  }

  Future<String> ask(List<AiChatMessage> conversation) async {
    final session = _client.auth.currentSession;
    if (session == null) {
      throw const AiAssistantException(
        'Bạn cần đăng nhập để sử dụng Trợ lý AI VinExpress.',
      );
    }

    final payloadMessages = conversation
        .map((m) => {'role': m.role, 'content': m.content})
        .toList();

    try {
      final response = await _client.functions.invoke(
        'ai-assistant',
        body: {'messages': payloadMessages},
      );

      final data = response.data;
      if (data is Map) {
        final error = data['error'] as String?;
        if (error != null && error.trim().isNotEmpty) {
          throw AiAssistantException(error.trim());
        }
        final reply = data['reply'] as String?;
        if (reply != null && reply.trim().isNotEmpty) {
          return reply.trim();
        }
      }
      throw const AiAssistantException(
        'Trợ lý AI không trả về nội dung. Vui lòng thử lại.',
      );
    } on AiAssistantException {
      rethrow;
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['error'] is String) {
        throw AiAssistantException((details['error'] as String).trim());
      }
      if (error.status == 404) {
        throw const AiAssistantException(
          'Chưa deploy Edge Function ai-assistant lên Supabase.',
        );
      }
      throw AiAssistantException(
        'Không thể kết nối Trợ lý AI (mã ${error.status}).',
      );
    } catch (_) {
      throw const AiAssistantException(
        'Không thể kết nối máy chủ AI. Kiểm tra mạng và thử lại nhé.',
      );
    }
  }
}

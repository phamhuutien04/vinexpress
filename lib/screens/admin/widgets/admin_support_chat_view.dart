import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../services/support_chat_service.dart';

/// Hộp thư Chăm sóc khách hàng (CSKH) thời gian thực dành cho Admin.
class AdminSupportChatView extends StatefulWidget {
  const AdminSupportChatView({super.key, this.onThreadsChanged});

  final VoidCallback? onThreadsChanged;

  @override
  State<AdminSupportChatView> createState() => _AdminSupportChatViewState();
}

class _AdminSupportChatViewState extends State<AdminSupportChatView> {
  final _service = SupportChatService();
  final _replyCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  bool _loadingThreads = true;
  bool _loadingMessages = false;
  bool _sending = false;
  String? _error;
  List<Map<String, dynamic>> _threads = const [];
  Map<String, dynamic>? _selectedThread;
  List<Map<String, dynamic>> _messages = const [];
  RealtimeChannel? _channel;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _loadThreads();
    _channel = _service.subscribeThread(
      userAuthId: '',
      onChanged: _onRealtimeTick,
    );
    _pollTimer = Timer.periodic(
      const Duration(seconds: 6),
      (_) => _onRealtimeTick(),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    _replyCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _onRealtimeTick() async {
    await _loadThreads(silent: true);
    if (_selectedThread != null) {
      await _loadMessages(
        '${_selectedThread!['user_auth_id']}',
        silent: true,
      );
    }
  }

  Future<void> _loadThreads({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loadingThreads = true;
        _error = null;
      });
    }
    try {
      final list = await _service.getAdminThreads();
      if (!mounted) return;
      setState(() {
        _threads = list;
        _loadingThreads = false;
        if (_selectedThread != null) {
          final currentId = '${_selectedThread!['user_auth_id']}';
          final updated = list.cast<Map<String, dynamic>?>().firstWhere(
            (t) => t != null && '${t['user_auth_id']}' == currentId,
            orElse: () => _selectedThread,
          );
          _selectedThread = updated;
        }
      });
      widget.onThreadsChanged?.call();
    } on SupportChatException catch (error) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _error = error.message;
          _loadingThreads = false;
        });
      }
    }
  }

  Future<void> _selectThread(Map<String, dynamic> thread) async {
    setState(() {
      _selectedThread = thread;
      _loadingMessages = true;
    });
    await _loadMessages('${thread['user_auth_id']}');
    await _loadThreads(silent: true);
  }

  Future<void> _loadMessages(String userAuthId, {bool silent = false}) async {
    if (!silent && mounted) setState(() => _loadingMessages = true);
    try {
      final msgs = await _service.getMessages(userAuthId: userAuthId);
      if (!mounted) return;
      final grew = msgs.length > _messages.length;
      setState(() {
        _messages = msgs;
        _loadingMessages = false;
      });
      if (grew) _scrollToBottom();
    } on SupportChatException catch (error) {
      if (mounted && !silent) {
        setState(() => _loadingMessages = false);
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _sendReply() async {
    final thread = _selectedThread;
    final text = _replyCtrl.text.trim();
    if (thread == null || text.isEmpty || _sending) return;
    _replyCtrl.clear();
    setState(() => _sending = true);
    try {
      await _service.sendMessage(
        content: text,
        userAuthId: '${thread['user_auth_id']}',
      );
      await _loadMessages('${thread['user_auth_id']}', silent: true);
      await _loadThreads(silent: true);
      _scrollToBottom();
    } on SupportChatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 80,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF1F2937)
        : const Color(0xFFE5E7EB);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820;

        Widget threadListPane() {
          if (_loadingThreads) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_error != null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            );
          }
          if (_threads.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.support_agent_outlined,
                      size: 46,
                      color: muted,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Chưa có tin nhắn CSKH nào',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Khi khách hàng, shipper, tài xế hoặc quản lý kho nhắn hỗ trợ, hội thoại sẽ hiển thị tại đây.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView.separated(
            itemCount: _threads.length,
            separatorBuilder: (_, _) => Divider(height: 1, color: borderColor),
            itemBuilder: (_, index) {
              final t = _threads[index];
              final selected =
                  _selectedThread != null &&
                  '${_selectedThread!['user_auth_id']}' ==
                      '${t['user_auth_id']}';
              final unread = (t['so_chua_doc'] as num?)?.toInt() ?? 0;
              final dt = DateTime.tryParse(
                '${t['thoi_gian_cuoi'] ?? ''}',
              )?.toLocal();
              return ListTile(
                selected: selected,
                selectedTileColor: AppColors.primary.withValues(alpha: 0.08),
                onTap: () => _selectThread(t),
                leading: CircleAvatar(
                  backgroundColor: AppColors.primary.withValues(alpha: 0.14),
                  child: const Icon(
                    Icons.person_outline_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${t['user_ten'] ?? 'Người dùng'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: unread > 0
                              ? FontWeight.w900
                              : FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    if (unread > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$unread',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _roleLabel('${t['user_vai_tro'] ?? ''}'),
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${t['nguoi_gui_cuoi_la_admin'] == true ? 'Bạn: ' : ''}${t['tin_nhan_cuoi'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                        ),
                        if (dt != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            _time(dt),
                            style: TextStyle(color: muted, fontSize: 10.5),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        }

        Widget chatDetailPane() {
          final thread = _selectedThread;
          if (thread == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.chat_bubble_outline_rounded, size: 46, color: muted),
                  const SizedBox(height: 10),
                  Text(
                    'Chọn một hội thoại bên trái để trả lời CSKH',
                    style: TextStyle(color: muted, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            );
          }

          return Column(
            children: [
              // Chat Header
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: borderColor)),
                ),
                child: Row(
                  children: [
                    if (!wide)
                      IconButton(
                        onPressed: () => setState(() => _selectedThread = null),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.primary.withValues(alpha: 0.14),
                      child: const Icon(
                        Icons.person_outline_rounded,
                        color: AppColors.primary,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${thread['user_ten'] ?? 'Người dùng'}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            [
                              _roleLabel('${thread['user_vai_tro'] ?? ''}'),
                              if ('${thread['user_sdt'] ?? ''}'.isNotEmpty)
                                '${thread['user_sdt']}',
                              if ('${thread['user_email'] ?? ''}'.isNotEmpty)
                                '${thread['user_email']}',
                            ].join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loadingMessages
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.all(16),
                        itemCount: _messages.length,
                        itemBuilder: (_, index) {
                          final msg = _messages[index];
                          final fromAdmin = msg['nguoi_gui_la_admin'] == true;
                          final dt = DateTime.tryParse(
                            '${msg['ngay_tao'] ?? ''}',
                          )?.toLocal();
                          return Align(
                            alignment: fromAdmin
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              constraints: const BoxConstraints(maxWidth: 420),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: fromAdmin
                                    ? AppColors.primary
                                    : (isDark
                                          ? const Color(0xFF1E293B)
                                          : const Color(0xFFF1F5F9)),
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(16),
                                  topRight: const Radius.circular(16),
                                  bottomLeft: Radius.circular(
                                    fromAdmin ? 16 : 4,
                                  ),
                                  bottomRight: Radius.circular(
                                    fromAdmin ? 4 : 16,
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: fromAdmin
                                    ? CrossAxisAlignment.end
                                    : CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${msg['noi_dung'] ?? ''}',
                                    style: TextStyle(
                                      color: fromAdmin
                                          ? Colors.white
                                          : (isDark
                                                ? const Color(0xFFF8FAFC)
                                                : const Color(0xFF0F172A)),
                                      fontSize: 13.5,
                                      height: 1.35,
                                    ),
                                  ),
                                  if (dt != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      _time(dt),
                                      style: TextStyle(
                                        color: fromAdmin
                                            ? Colors.white70
                                            : muted,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: borderColor)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _replyCtrl,
                        minLines: 1,
                        maxLines: 3,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _sendReply(),
                        decoration: InputDecoration(
                          hintText: 'Nhập tin nhắn phản hồi...',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _sending ? null : _sendReply,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      icon: const Icon(Icons.send_rounded, size: 17),
                      label: const Text(
                        'Gửi',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: wide
                ? Row(
                    children: [
                      SizedBox(width: 320, child: threadListPane()),
                      VerticalDivider(width: 1, color: borderColor),
                      Expanded(child: chatDetailPane()),
                    ],
                  )
                : (_selectedThread == null
                      ? threadListPane()
                      : chatDetailPane()),
          ),
        );
      },
    );
  }

  static String _roleLabel(String role) => switch (role.toUpperCase()) {
    'KHACH_HANG' => 'Khách hàng',
    'SHIPPER' => 'Shipper giao gần',
    'NHAN_VIEN_LAY_HANG' => 'NV lấy hàng',
    'NHAN_VIEN_GIAO_HANG' => 'NV giao hàng',
    'VAN_CHUYEN' || 'TAI_XE_VAN_CHUYEN' => 'Tài xế vận chuyển',
    'QUAN_LY_KHO' => 'Quản lý kho',
    _ => role.isEmpty ? 'Người dùng' : role,
  };

  static String _time(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} '
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
}

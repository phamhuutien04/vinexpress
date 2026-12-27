import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../services/support_chat_service.dart';

/// Nút biểu tượng CSKH dùng chung trên thanh tiêu đề của tất cả các vai trò
/// (ngoại trừ Nhân viên kho), có dấu chấm/số chưa đọc thời gian thực.
class SupportChatButton extends StatefulWidget {
  const SupportChatButton({super.key});

  @override
  State<SupportChatButton> createState() => _SupportChatButtonState();
}

class _SupportChatButtonState extends State<SupportChatButton> {
  final _service = SupportChatService();
  int _unreadCount = 0;
  RealtimeChannel? _channel;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refreshUnread();
    _channel = _service.subscribeThread(onChanged: _refreshUnread);
    _timer = Timer.periodic(
      const Duration(seconds: 12),
      (_) => _refreshUnread(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    super.dispose();
  }

  Future<void> _refreshUnread() async {
    final count = await _service.getUserUnreadCount();
    if (!mounted || count == _unreadCount) return;
    setState(() => _unreadCount = count);
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Nhắn tin CSKH',
      onPressed: () async {
        await Navigator.of(context).push(
          PageRouteBuilder<void>(
            transitionDuration: const Duration(milliseconds: 220),
            reverseTransitionDuration: const Duration(milliseconds: 180),
            pageBuilder: (_, _, _) => const SupportChatScreen(),
            transitionsBuilder: (_, animation, _, child) => FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOut,
              ),
              child: child,
            ),
          ),
        );
        if (mounted) _refreshUnread();
      },
      icon: Badge(
        isLabelVisible: _unreadCount > 0,
        backgroundColor: AppColors.error,
        label: Text(_unreadCount > 99 ? '99+' : '$_unreadCount'),
        child: const Icon(Icons.support_agent_rounded),
      ),
    );
  }
}

/// Màn hình nhắn tin trực tiếp với Chăm sóc khách hàng VinExpress.
class SupportChatScreen extends StatefulWidget {
  const SupportChatScreen({super.key});

  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> {
  final _service = SupportChatService();
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  bool _loading = true;
  bool _sending = false;
  String? _error;
  List<Map<String, dynamic>> _messages = const [];
  RealtimeChannel? _channel;
  Timer? _pollTimer;

  static const _quickReplies = [
    'Hỗ trợ kiểm tra đơn hàng',
    'Vấn đề nạp / rút tiền ví',
    'Báo lỗi hoặc khiếu nại',
    'Cần hỗ trợ tài khoản',
  ];

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _channel = _service.subscribeThread(
      onChanged: () => _loadMessages(silent: true),
    );
    _pollTimer = Timer.periodic(
      const Duration(seconds: 6),
      (_) => _loadMessages(silent: true),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMessages({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list = await _service.getMessages();
      if (!mounted) return;
      final hadCount = _messages.length;
      setState(() {
        _messages = list;
        _loading = false;
        _error = null;
      });
      if (list.length > hadCount) _scrollToBottom();
    } on SupportChatException catch (error) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty || _sending) return;
    if (preset == null) _inputCtrl.clear();
    setState(() => _sending = true);
    try {
      await _service.sendMessage(content: text);
      await _loadMessages(silent: true);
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

  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTint = Color(0xFFE0F7F4);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _surfaceSubtle = Color(0xFFF5F9F9);
  static const _inkPrimary = Color(0xFF0F2421);
  static const _inkSecondary = Color(0xFF4A6360);

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients && _scrollCtrl.offset > 0) {
        _scrollCtrl.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF0A1413) : _surfaceSubtle;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final inkPrimary = isDark ? const Color(0xFFF1FAF9) : _inkPrimary;
    final inkSecondary = isDark ? const Color(0xFF93B3AE) : _inkSecondary;
    final iconTileBg = isDark ? _jadePrimary.withValues(alpha: .2) : _jadeTint;
    final jadeAccent = isDark ? _jadeBright : _jadeDeep;
    final topPad = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: pageBg,
      body: Column(
        children: [
          // Top Jade Gradient Header
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_jadeDeep, _jadePrimary, _jadeDeep],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x22005B4F),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(28),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -32,
                    top: -40,
                    child: IgnorePointer(
                      child: Container(
                        width: 144,
                        height: 144,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _jadeBright.withValues(alpha: .15),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 110,
                    bottom: -48,
                    child: IgnorePointer(
                      child: Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: .06),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(14, topPad + 12, 14, 18),
                    child: Row(
                      children: [
                        Material(
                          color: _jadeDeep.withValues(alpha: .9),
                          shape: CircleBorder(
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: .25),
                            ),
                          ),
                          child: InkWell(
                            onTap: () => Navigator.of(context).maybePop(),
                            customBorder: const CircleBorder(),
                            child: const SizedBox(
                              width: 40,
                              height: 40,
                              child: Icon(
                                Icons.arrow_back_rounded,
                                size: 20,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _jadeDeep.withValues(alpha: .9),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .25),
                            ),
                          ),
                          child: const Icon(
                            Icons.support_agent_rounded,
                            color: _jadeBright,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'CSKH VinExpress',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              SizedBox(height: 1),
                              Text(
                                'Hỗ trợ trực tuyến • Hotline 1900 6868',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _jadeDeep.withValues(alpha: .9),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .25),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 6.5,
                                height: 6.5,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: _jadeBright,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Trực tuyến',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Main Content
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: _jadePrimary),
                  )
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.support_agent_outlined,
                            size: 48,
                            color: AppColors.error,
                          ),
                          const SizedBox(height: 12),
                          Text(_error!, textAlign: TextAlign.center),
                        ],
                      ),
                    ),
                  )
                : _messages.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [_jadePrimary, _jadeDeep],
                                ),
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: [
                                  BoxShadow(
                                    color: _jadePrimary.withValues(alpha: .24),
                                    blurRadius: 18,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.support_agent_rounded,
                                color: Colors.white,
                                size: 34,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Xin chào! VinExpress có thể giúp gì cho bạn?',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                                color: inkPrimary,
                                height: 1.3,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Gửi tin nhắn bên dưới hoặc chọn nhanh chủ đề, đội ngũ CSKH sẽ phản hồi sớm nhất.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: inkSecondary,
                                fontSize: 13.5,
                                height: 1.48,
                              ),
                            ),
                            const SizedBox(height: 22),
                            for (final q in _quickReplies)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Material(
                                  color: cardBg,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    side: BorderSide(color: cardBorder),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: _sending ? null : () => _send(q),
                                    child: Padding(
                                      padding: const EdgeInsets.all(13),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 36,
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: iconTileBg,
                                              borderRadius:
                                                  BorderRadius.circular(11),
                                            ),
                                            child: Icon(
                                              Icons.chat_bubble_outline_rounded,
                                              size: 18,
                                              color: jadeAccent,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              q,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: inkPrimary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          const Icon(
                                            Icons.chevron_right_rounded,
                                            size: 19,
                                            color: _jadePrimary,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                    itemCount: _messages.length,
                    itemBuilder: (_, index) {
                      final msg = _messages[_messages.length - 1 - index];
                      final fromAdmin = msg['nguoi_gui_la_admin'] == true;
                      final dt = DateTime.tryParse(
                        '${msg['ngay_tao'] ?? ''}',
                      )?.toLocal();
                      return _ChatBubble(
                        text: '${msg['noi_dung'] ?? ''}',
                        isMe: !fromAdmin,
                        senderLabel: fromAdmin ? 'CSKH VinExpress' : null,
                        timeText: dt == null ? '' : _time(dt),
                        cardBg: cardBg,
                        cardBorder: cardBorder,
                        inkPrimary: inkPrimary,
                        inkSecondary: inkSecondary,
                        isDark: isDark,
                      );
                    },
                  ),
          ),

          // Bottom Input Bar
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              border: Border(top: BorderSide(color: cardBorder)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF172926)
                              : _surfaceSubtle,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: cardBorder),
                        ),
                        child: TextField(
                          controller: _inputCtrl,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          style: TextStyle(fontSize: 14, color: inkPrimary),
                          decoration: InputDecoration(
                            hintText: 'Nhập tin nhắn gửi CSKH...',
                            hintStyle: TextStyle(
                              fontSize: 13.5,
                              color: inkSecondary,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 11,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: FilledButton(
                        onPressed: _sending ? null : () => _send(),
                        style: FilledButton.styleFrom(
                          backgroundColor: _jadePrimary,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          elevation: 0,
                        ),
                        child: _sending
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 20),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _time(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} '
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.text,
    required this.isMe,
    required this.timeText,
    required this.cardBg,
    required this.cardBorder,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.isDark,
    this.senderLabel,
  });

  final String text;
  final bool isMe;
  final String timeText;
  final Color cardBg;
  final Color cardBorder;
  final Color inkPrimary;
  final Color inkSecondary;
  final bool isDark;
  final String? senderLabel;

  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTint = Color(0xFFE0F7F4);

  @override
  Widget build(BuildContext context) {
    final bg = isMe ? _jadePrimary : cardBg;
    final fg = isMe ? Colors.white : inkPrimary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: isMe
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMe) ...[
            Container(
              width: 32,
              height: 32,
              margin: const EdgeInsets.only(right: 8, top: 2),
              decoration: BoxDecoration(
                color: isDark ? _jadePrimary.withValues(alpha: .2) : _jadeTint,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: cardBorder),
              ),
              child: Icon(
                Icons.support_agent_rounded,
                color: isDark ? _jadeBright : _jadeDeep,
                size: 17,
              ),
            ),
          ],
          Flexible(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 320),
              padding: const EdgeInsets.fromLTRB(14, 11, 14, 9),
              decoration: BoxDecoration(
                color: bg,
                border: isMe ? null : Border.all(color: cardBorder),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(isMe ? 18 : 6),
                  topRight: const Radius.circular(18),
                  bottomLeft: const Radius.circular(18),
                  bottomRight: Radius.circular(isMe ? 6 : 18),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: isMe
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  if (senderLabel != null) ...[
                    Text(
                      senderLabel!,
                      style: TextStyle(
                        color: isDark ? _jadeBright : _jadePrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                  ],
                  Text(
                    text,
                    style: TextStyle(color: fg, height: 1.4, fontSize: 14),
                  ),
                  if (timeText.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      timeText,
                      style: TextStyle(
                        color: isMe
                            ? Colors.white.withValues(alpha: .78)
                            : inkSecondary,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

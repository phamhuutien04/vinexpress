import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_colors.dart';
import '../../services/ai_assistant_service.dart';

/// Nút mở Trợ lý AI VinExpress cho Khách hàng trên thanh tiêu đề.
class CustomerAiAssistantButton extends StatelessWidget {
  const CustomerAiAssistantButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Trợ lý AI VinExpress',
      onPressed: () => Navigator.of(context).push(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 220),
          reverseTransitionDuration: const Duration(milliseconds: 180),
          pageBuilder: (_, _, _) => const CustomerAiAssistantScreen(),
          transitionsBuilder: (_, animation, _, child) => FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
            child: child,
          ),
        ),
      ),
      icon: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0D9488), Color(0xFF0EA5E9)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(11),
        ),
        child: const Icon(
          Icons.auto_awesome_rounded,
          color: Colors.white,
          size: 19,
        ),
      ),
    );
  }
}

/// Màn hình Trợ lý AI dành cho Khách hàng (đọc dữ liệu đơn hàng, ví, voucher & cước phí thật).
class CustomerAiAssistantScreen extends StatefulWidget {
  const CustomerAiAssistantScreen({super.key});

  @override
  State<CustomerAiAssistantScreen> createState() =>
      _CustomerAiAssistantScreenState();
}

class _CustomerAiAssistantScreenState extends State<CustomerAiAssistantScreen> {
  final _service = AiAssistantService();
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  List<AiChatMessage> _messages = [];
  bool _loadingHistory = true;
  bool _thinking = false;

  static const _suggestions = [
    'Đơn hàng gần nhất của tôi đang ở đâu?',
    'Hiện có mã voucher giảm giá nào?',
    'Kiểm tra số dư ví của tôi',
    'Cách tính phí vận chuyển VinExpress?',
  ];

  @override
  void initState() {
    super.initState();
    _initHistory();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _initHistory() async {
    final loaded = await _service.loadHistory();
    if (!mounted) return;
    setState(() {
      _messages = List<AiChatMessage>.from(loaded);
      _loadingHistory = false;
    });
  }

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

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty || _thinking) return;
    if (preset == null) _inputCtrl.clear();

    final userMsg = AiChatMessage(
      role: 'user',
      content: text,
      timestamp: DateTime.now(),
    );

    setState(() {
      _messages = [..._messages, userMsg];
      _thinking = true;
    });
    _scrollToBottom();
    await _service.saveHistory(_messages);

    try {
      final reply = await _service.ask(_messages);
      if (!mounted) return;
      final aiMsg = AiChatMessage(
        role: 'assistant',
        content: reply,
        timestamp: DateTime.now(),
      );
      setState(() {
        _messages = [..._messages, aiMsg];
        _thinking = false;
      });
      await _service.saveHistory(_messages);
      _scrollToBottom();
    } on AiAssistantException catch (error) {
      if (!mounted) return;
      final errMsg = AiChatMessage(
        role: 'assistant',
        content: '⚠️ ${error.message}',
        timestamp: DateTime.now(),
      );
      setState(() {
        _messages = [..._messages, errMsg];
        _thinking = false;
      });
      _scrollToBottom();
    }
  }

  Future<void> _resetConversation() async {
    await _service.clearHistory();
    if (!mounted) return;
    setState(() => _messages = []);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0D9488), Color(0xFF0EA5E9)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Trợ lý AI VinExpress',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'Tra đơn, cước phí, voucher & ví 24/7',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: 'Cuộc trò chuyện mới',
              onPressed: _thinking ? null : _resetConversation,
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loadingHistory
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                ? _buildEmptyState(context)
                : ListView.builder(
                    controller: _scrollCtrl,
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                    itemCount: _messages.length + (_thinking ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (_thinking && index == 0) {
                        return _buildTypingBubble(colors, isDark);
                      }
                      final msgIndex =
                          _messages.length - 1 - (index - (_thinking ? 1 : 0));
                      return _buildBubble(_messages[msgIndex], colors, isDark);
                    },
                  ),
          ),
          _buildInputBar(colors, isDark),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0D9488), Color(0xFF0EA5E9)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: .28),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 34,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Xin chào! Mình là Trợ lý AI VinExpress',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                'Mình có thể kiểm tra trực tiếp đơn hàng, số dư ví, mã voucher đang mở và ước tính cước vận chuyển giúp bạn.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant, height: 1.45),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: _suggestions
                    .map(
                      (q) => ActionChip(
                        avatar: const Icon(
                          Icons.bolt_rounded,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        label: Text(q),
                        onPressed: () => _send(q),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBubble(
    AiChatMessage msg,
    ColorScheme colors,
    bool isDark,
  ) {
    final isUser = msg.isUser;
    final bubbleColor = isUser
        ? AppColors.primary
        : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9));
    final textColor = isUser ? Colors.white : colors.onSurface;
    final timeStr =
        '${msg.timestamp.hour.toString().padLeft(2, '0')}:'
        '${msg.timestamp.minute.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) ...[
            Container(
              width: 30,
              height: 30,
              margin: const EdgeInsets.only(right: 8, bottom: 2),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0D9488), Color(0xFF0EA5E9)],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: 16,
              ),
            ),
          ],
          Flexible(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 320),
              padding: const EdgeInsets.fromLTRB(14, 11, 14, 9),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 5),
                  bottomRight: Radius.circular(isUser ? 5 : 18),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFormattedText(
                    msg.content,
                    TextStyle(
                      color: textColor,
                      fontSize: 14,
                      height: 1.42,
                    ),
                    isUser: isUser,
                    colors: colors,
                  ),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: isUser
                              ? Colors.white.withValues(alpha: .78)
                              : colors.onSurfaceVariant,
                        ),
                      ),
                      if (!isUser) ...[
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: msg.content));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Đã sao chép câu trả lời AI.'),
                                duration: Duration(seconds: 1),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.copy_rounded,
                              size: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormattedText(
    String raw,
    TextStyle baseStyle, {
    required bool isUser,
    required ColorScheme colors,
  }) {
    if (isUser) {
      return SelectableText(raw, style: baseStyle);
    }

    // Chuẩn hóa đầu dòng markdown (# heading, * bullet) cho gọn trên mobile
    final normalizedLines = raw.split('\n').map((line) {
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('### ')) return '**${trimmed.substring(4)}**';
      if (trimmed.startsWith('## ')) return '**${trimmed.substring(3)}**';
      if (trimmed.startsWith('# ')) return '**${trimmed.substring(2)}**';
      if (trimmed.startsWith('* ') && !trimmed.startsWith('**')) {
        return '• ${trimmed.substring(2)}';
      }
      if (trimmed.startsWith('- ')) {
        return '• ${trimmed.substring(2)}';
      }
      return line;
    }).join('\n');

    final spans = <InlineSpan>[];
    final tokenRegex = RegExp(
      r'\*\*(.+?)\*\*|`([^`]+)`|\*([^*]+)\*',
      dotAll: true,
    );
    var cursor = 0;

    for (final match in tokenRegex.allMatches(normalizedLines)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: normalizedLines.substring(cursor, match.start),
            style: baseStyle,
          ),
        );
      }
      if (match.group(1) != null) {
        spans.add(
          TextSpan(
            text: match.group(1),
            style: baseStyle.copyWith(fontWeight: FontWeight.w800),
          ),
        );
      } else if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: match.group(2),
            style: baseStyle.copyWith(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        );
      } else if (match.group(3) != null) {
        spans.add(
          TextSpan(
            text: match.group(3),
            style: baseStyle.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      }
      cursor = match.end;
    }

    if (cursor < normalizedLines.length) {
      spans.add(
        TextSpan(
          text: normalizedLines.substring(cursor),
          style: baseStyle,
        ),
      );
    }

    return SelectableText.rich(TextSpan(children: spans));
  }

  Widget _buildTypingBubble(ColorScheme colors, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            width: 30,
            height: 30,
            margin: const EdgeInsets.only(right: 8, bottom: 2),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0D9488), Color(0xFF0EA5E9)],
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: 16,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(5),
                bottomRight: Radius.circular(18),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 9),
                Text(
                  'Trợ lý AI đang kiểm tra dữ liệu...',
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar(ColorScheme colors, bool isDark) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(
            top: BorderSide(color: colors.outlineVariant.withValues(alpha: .6)),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _inputCtrl,
                textInputAction: TextInputAction.send,
                minLines: 1,
                maxLines: 4,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: 'Hỏi về đơn hàng, voucher, cước phí...',
                  filled: true,
                  fillColor: isDark
                      ? const Color(0xFF1E293B)
                      : const Color(0xFFF1F5F9),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _thinking ? null : () => _send(),
              style: FilledButton.styleFrom(
                shape: const CircleBorder(),
                padding: const EdgeInsets.all(13),
              ),
              child: const Icon(Icons.send_rounded, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

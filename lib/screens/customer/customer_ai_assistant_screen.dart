import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/ai_assistant_service.dart';
import '../../services/order_service.dart';
import '../../core/utils/ai_shipping_quote_intent.dart';
import 'widgets/ai_shipping_quote_dialog.dart';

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
            colors: [Color(0xFF00796B), Color(0xFF00BFA5)],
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

/// Màn hình Trợ lý AI dành cho Khách hàng (phong cách Xanh SM xanh ngọc).
class CustomerAiAssistantScreen extends StatefulWidget {
  const CustomerAiAssistantScreen({
    super.key,
    this.service,
    this.quoteService,
    this.readQuoteLocation,
  });
  final AiAssistantService? service;
  final OrderService? quoteService;
  final Future<QuoteCoordinates> Function()? readQuoteLocation;

  @override
  State<CustomerAiAssistantScreen> createState() =>
      _CustomerAiAssistantScreenState();
}

class _CustomerAiAssistantScreenState extends State<CustomerAiAssistantScreen> {
  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTint = Color(0xFFE0F7F4);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _surfaceSubtle = Color(0xFFF5F9F9);
  static const _inkPrimary = Color(0xFF0F2421);
  static const _inkSecondary = Color(0xFF4A6360);

  late final AiAssistantService _service;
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
    _service = widget.service ?? AiAssistantService();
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
      final String? reply;
      if (shouldOpenAiShippingQuote(text)) {
        if (!mounted) return;
        reply = await showDialog<String>(
          context: context,
          barrierDismissible: false,
          builder: (_) => AiShippingQuoteDialog(
            draft: AiShippingQuoteDraft.fromMessage(text),
            service: widget.quoteService,
            readLocation: widget.readQuoteLocation,
          ),
        );
      } else {
        reply = await _service.ask(_messages);
      }
      if (!mounted) return;
      if (reply == null) {
        setState(() => _thinking = false);
        return;
      }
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF0A1413) : _surfaceSubtle;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final inkPrimary = isDark ? const Color(0xFFF1FAF9) : _inkPrimary;
    final inkSecondary = isDark ? const Color(0xFF93B3AE) : _inkSecondary;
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
                            Icons.auto_awesome_rounded,
                            color: _jadeBright,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Trợ lý AI VinExpress',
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
                                'Tra đơn, cước phí, voucher & ví 24/7',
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
            child: _loadingHistory
                ? const Center(
                    child: CircularProgressIndicator(color: _jadePrimary),
                  )
                : _messages.isEmpty
                ? _buildEmptyState(
                    cardBg: cardBg,
                    cardBorder: cardBorder,
                    inkPrimary: inkPrimary,
                    inkSecondary: inkSecondary,
                    pageBg: pageBg,
                    isDark: isDark,
                  )
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Hôm nay',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: inkSecondary,
                              ),
                            ),
                            InkWell(
                              onTap: _thinking ? null : _resetConversation,
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.refresh_rounded,
                                      size: 16,
                                      color: isDark ? _jadeBright : _jadeDeep,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Cuộc trò chuyện mới',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isDark ? _jadeBright : _jadeDeep,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          controller: _scrollCtrl,
                          reverse: true,
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                          itemCount: _messages.length + (_thinking ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (_thinking && index == 0) {
                              return _buildTypingBubble(
                                cardBg: cardBg,
                                cardBorder: cardBorder,
                                inkSecondary: inkSecondary,
                                isDark: isDark,
                              );
                            }
                            final msgIndex =
                                _messages.length -
                                1 -
                                (index - (_thinking ? 1 : 0));
                            return _buildBubble(
                              _messages[msgIndex],
                              cardBg: cardBg,
                              cardBorder: cardBorder,
                              inkPrimary: inkPrimary,
                              inkSecondary: inkSecondary,
                              isDark: isDark,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
          ),

          // Bottom Input Bar
          _buildInputBar(
            cardBg: cardBg,
            cardBorder: cardBorder,
            inkPrimary: inkPrimary,
            inkSecondary: inkSecondary,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required Color cardBg,
    required Color cardBorder,
    required Color inkPrimary,
    required Color inkSecondary,
    required Color pageBg,
    required bool isDark,
  }) {
    final jadeAccent = isDark ? _jadeBright : _jadeDeep;
    final iconTileBg = isDark ? _jadePrimary.withValues(alpha: .2) : _jadeTint;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 64x64 Jade AI Icon + Bolt badge
              Stack(
                clipBehavior: Clip.none,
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
                      Icons.auto_awesome_rounded,
                      size: 32,
                      color: Colors.white,
                    ),
                  ),
                  Positioned(
                    bottom: -4,
                    right: -4,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: _jadeTint,
                        shape: BoxShape.circle,
                        border: Border.all(color: pageBg, width: 2),
                      ),
                      child: const Icon(
                        Icons.bolt_rounded,
                        size: 14,
                        color: _jadeDeep,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Xin chào! Mình là Trợ lý AI VinExpress',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: inkPrimary,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Mình chỉ hỗ trợ nội dung liên quan đến VinExpress: đơn hàng, giao nhận, kho, cước phí, COD, ví, voucher và cách sử dụng hệ thống.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: inkSecondary,
                  height: 1.48,
                ),
              ),
              const SizedBox(height: 24),

              // Quick Prompts Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'GỢI Ý HỎI NHANH',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: jadeAccent,
                      ),
                    ),
                    Text(
                      'Chạm để hỏi ngay',
                      style: TextStyle(fontSize: 12, color: inkSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Full-width Quick Prompt Cards
              for (final q in _suggestions) ...[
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
                      onTap: () => _send(q),
                      child: Padding(
                        padding: const EdgeInsets.all(13),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: iconTileBg,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                Icons.bolt_rounded,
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
                                  height: 1.32,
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBubble(
    AiChatMessage msg, {
    required Color cardBg,
    required Color cardBorder,
    required Color inkPrimary,
    required Color inkSecondary,
    required bool isDark,
  }) {
    final isUser = msg.isUser;
    final bubbleColor = isUser ? _jadePrimary : cardBg;
    final textColor = isUser ? Colors.white : inkPrimary;
    final timeStr =
        '${msg.timestamp.hour.toString().padLeft(2, '0')}:'
        '${msg.timestamp.minute.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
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
                Icons.auto_awesome_rounded,
                color: isDark ? _jadeBright : _jadeDeep,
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
                border: isUser ? null : Border.all(color: cardBorder),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(isUser ? 18 : 6),
                  topRight: const Radius.circular(18),
                  bottomLeft: const Radius.circular(18),
                  bottomRight: Radius.circular(isUser ? 6 : 18),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFormattedText(
                    msg.content,
                    TextStyle(color: textColor, fontSize: 14, height: 1.44),
                    isUser: isUser,
                    isDark: isDark,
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
                              : inkSecondary,
                        ),
                      ),
                      if (!isUser) ...[
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: msg.content));
                            AppNotice.show(
                              context,
                              AppSnackBar(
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
                              color: inkSecondary,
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
    required bool isDark,
  }) {
    if (isUser) {
      return SelectableText(raw, style: baseStyle);
    }

    final normalizedLines = raw
        .split('\n')
        .map((line) {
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
        })
        .join('\n');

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
              color: isDark ? _jadeBright : _jadeDeep,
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
        TextSpan(text: normalizedLines.substring(cursor), style: baseStyle),
      );
    }

    return SelectableText.rich(TextSpan(children: spans));
  }

  Widget _buildTypingBubble({
    required Color cardBg,
    required Color cardBorder,
    required Color inkSecondary,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
              Icons.auto_awesome_rounded,
              color: isDark ? _jadeBright : _jadeDeep,
              size: 16,
            ),
          ),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border.all(color: cardBorder),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(6),
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _jadePrimary,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      'Trợ lý AI đang kiểm tra dữ liệu...',
                      style: TextStyle(
                        fontSize: 13,
                        color: inkSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar({
    required Color cardBg,
    required Color cardBorder,
    required Color inkPrimary,
    required Color inkSecondary,
    required bool isDark,
  }) {
    final subtleBg = isDark ? const Color(0xFF172926) : _surfaceSubtle;
    return Container(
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
              IconButton(
                tooltip: 'Tính cước theo vị trí hoặc địa chỉ mới',
                onPressed: _thinking
                    ? null
                    : () => _send('Tính cước theo địa chỉ mới'),
                icon: Icon(
                  Icons.calculate_outlined,
                  color: isDark ? _jadeBright : _jadePrimary,
                ),
              ),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cardBorder),
                  ),
                  child: TextField(
                    controller: _inputCtrl,
                    textInputAction: TextInputAction.send,
                    minLines: 1,
                    maxLines: 4,
                    onSubmitted: (_) => _send(),
                    style: TextStyle(fontSize: 14, color: inkPrimary),
                    decoration: InputDecoration(
                      hintText: 'Hỏi về đơn hàng, voucher, cước phí...',
                      hintStyle: TextStyle(fontSize: 13.5, color: inkSecondary),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 44,
                height: 44,
                child: FilledButton(
                  onPressed: _thinking ? null : () => _send(),
                  style: FilledButton.styleFrom(
                    backgroundColor: _jadePrimary,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                    elevation: 0,
                  ),
                  child: const Icon(Icons.send_rounded, size: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

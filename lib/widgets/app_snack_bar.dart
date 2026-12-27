import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Shared notification card for every role. Legacy colors only select severity;
/// they never restore the old solid grey/red snackbar background.
class AppSnackBar extends SnackBar {
  AppSnackBar({
    super.key,
    required Widget content,
    Color? backgroundColor,
    bool error = false,
    Duration? duration,
    SnackBarBehavior? behavior,
    double? elevation,
    EdgeInsetsGeometry? margin,
    EdgeInsetsGeometry? padding,
    ShapeBorder? shape,
    SnackBarAction? action,
    VoidCallback? onVisible,
  }) : super(
    content: _NoticeCard(content: content, legacyColor: backgroundColor, error: error, action: action),
    backgroundColor: Colors.transparent,
    elevation: 0,
    behavior: SnackBarBehavior.floating,
    padding: EdgeInsets.zero,
    margin: margin ?? const EdgeInsets.fromLTRB(12, 0, 12, 12),
    duration: duration ?? (error || _isErrorColor(backgroundColor) ? const Duration(seconds: 6) : const Duration(seconds: 4)),
    onVisible: onVisible,
  );
}

bool _isErrorColor(Color? color) => color != null && color.r > color.g * 1.25 && color.r > color.b * 1.25;

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.content, this.legacyColor, this.error = false, this.action});
  final Widget content;
  final Color? legacyColor;
  final bool error;
  final SnackBarAction? action;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final isError = error || _isErrorColor(legacyColor);
    final accent = isError
        ? (dark ? const Color(0xFFFDA4AF) : const Color(0xFFB42336))
        : (dark ? const Color(0xFF5EEAD4) : const Color(0xFF00796B));
    final background = dark
        ? (isError ? const Color(0xFF342327) : const Color(0xFF17332F))
        : (isError ? const Color(0xFFFFF4F3) : const Color(0xFFF0FDFA));
    final ink = dark ? const Color(0xFFF1F5F4) : const Color(0xFF203C37);
    final textStyle = TextStyle(color: ink, fontSize: 13, height: 1.4, fontWeight: FontWeight.w600);
    final text = content;
    final Widget body = text is Text && text.data != null
        ? Text(text.data!, style: text.style?.copyWith(color: ink) ?? textStyle,
            textAlign: text.textAlign, semanticsLabel: text.semanticsLabel)
        : content;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: math.min(560, MediaQuery.sizeOf(context).width)),
        child: DecoratedBox(
          decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withValues(alpha: 0.2)),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.2 : 0.08),
              blurRadius: 14, offset: const Offset(0, 4))]),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(color: accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                child: Icon(isError ? Icons.error_outline_rounded : Icons.info_outline_rounded, color: accent, size: 20)),
              const SizedBox(width: 10),
              Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 5),
                child: DefaultTextStyle(style: textStyle, child: Column(
                  mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
                  children: [body, if (action != null) action!],
                )))),
              IconButton(tooltip: 'Đóng thông báo',
                onPressed: () => ScaffoldMessenger.of(context).hideCurrentSnackBar(),
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: const EdgeInsets.all(8),
                icon: Icon(Icons.close_rounded, size: 18, color: accent)),
            ]),
          ),
        ),
      ),
    );
  }
}

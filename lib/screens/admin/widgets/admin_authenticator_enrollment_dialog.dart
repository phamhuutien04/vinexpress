import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/dots_loading_indicator.dart';

class AdminAuthenticatorEnrollmentDialog extends StatefulWidget {
  const AdminAuthenticatorEnrollmentDialog({super.key, required this.uri,
    this.secret, required this.onVerify, required this.onCancel});
  final String uri;
  final String? secret;
  final Future<void> Function(String code) onVerify;
  /// Returns true if the factor was already verified; never disables it here.
  final Future<bool> Function() onCancel;

  @override
  State<AdminAuthenticatorEnrollmentDialog> createState() => _AdminAuthenticatorEnrollmentDialogState();
}

class _AdminAuthenticatorEnrollmentDialogState extends State<AdminAuthenticatorEnrollmentDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  bool _cancelling = false;
  String? _error;
  bool get _validCode => RegExp(r'^\d{6}$').hasMatch(_code.text);

  @override
  void dispose() { _code.dispose(); super.dispose(); }

  Future<void> _verify() async {
    if (_busy || !_validCode) return;
    setState(() { _busy = true; _error = null; });
    try {
      await widget.onVerify(_code.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không xác minh được mã. Hãy kiểm tra mã 6 số và kết nối rồi thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    if (_busy) return;
    setState(() { _busy = true; _cancelling = true; _error = null; });
    try {
      final alreadyVerified = await widget.onCancel();
      if (mounted) Navigator.of(context).pop(alreadyVerified);
    } catch (_) {
      if (mounted) setState(() => _error = 'Chưa hủy được thiết lập. Kiểm tra kết nối rồi bấm hủy lại.');
    } finally {
      if (mounted) setState(() { _busy = false; _cancelling = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    const jade = Color(0xFF00796B);
    final colors = Theme.of(context).colorScheme;
    final secret = widget.secret?.trim().isNotEmpty == true ? widget.secret!.trim()
        : Uri.tryParse(widget.uri)?.queryParameters['secret'] ?? '';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop && !_busy) _cancel(); },
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: SizedBox(width: 480, child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: jade.withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.verified_user_outlined, color: jade)),
              const SizedBox(width: 12),
              const Expanded(child: Text('Thiết lập Authenticator', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
              IconButton(tooltip: 'Đóng thiết lập', onPressed: _busy ? null : _cancel, icon: const Icon(Icons.close_rounded, size: 20)),
            ]),
            const SizedBox(height: 14),
            Text('Quét mã QR bằng Google Authenticator hoặc Microsoft Authenticator, sau đó nhập mã 6 số để bật bảo vệ.',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13, height: 1.5)),
            const SizedBox(height: 16),
            Center(child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
                border: Border.all(color: jade.withValues(alpha: .2))),
              child: QrImageView(data: widget.uri, size: 190),
            )),
            if (secret.isNotEmpty) ...[
              const SizedBox(height: 14),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Không quét được QR? Nhập mã khóa', style: TextStyle(fontSize: 12.5)),
                children: [
                  SelectableText(secret, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
                  TextButton.icon(
                    onPressed: _busy ? null : () async {
                      await Clipboard.setData(ClipboardData(text: secret));
                      if (!context.mounted) return;
                      AppNotice.show(context, AppSnackBar(content: const Text('Đã sao chép mã khóa Authenticator.')));
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16), label: const Text('Sao chép mã khóa'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _code, enabled: !_busy, keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 6,
              textAlign: TextAlign.center, textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}), onSubmitted: (_) => _verify(),
              decoration: InputDecoration(labelText: 'Mã xác thực 6 số', hintText: '000000', counterText: '',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: colors.error, fontSize: 13)),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _busy || !_validCode ? null : _verify,
              style: FilledButton.styleFrom(backgroundColor: jade, foregroundColor: Colors.white,
                minimumSize: const Size(0, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              icon: _busy && !_cancelling ? const DotsLoadingIndicator(size: 20, color: Colors.white) : const Icon(Icons.check_rounded, size: 20),
              label: Text(_busy && !_cancelling ? 'Đang xác minh' : 'Xác nhận và bật bảo vệ'),
            ),
            const SizedBox(height: 6),
            TextButton(onPressed: _busy ? null : _cancel,
              child: Text(_cancelling ? 'Đang hủy thiết lập' : 'Hủy thiết lập')),
          ]),
        )),
      ),
    );
  }
}

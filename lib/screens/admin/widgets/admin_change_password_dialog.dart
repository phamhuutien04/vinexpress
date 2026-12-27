import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../widgets/dots_loading_indicator.dart';

class AdminChangePasswordDialog extends StatefulWidget {
  const AdminChangePasswordDialog({super.key, required this.onSubmit});
  final Future<void> Function(String currentPassword, String newPassword) onSubmit;

  @override
  State<AdminChangePasswordDialog> createState() => _AdminChangePasswordDialogState();
}

class _AdminChangePasswordDialogState extends State<AdminChangePasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  final _hidden = [true, true, true];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() { _saving = true; _error = null; });
    try {
      await widget.onSubmit(_current.text, _next.text);
      if (mounted) Navigator.of(context).pop(true);
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(() => _error = switch (error.code) {
        'invalid_credentials' || 'current_password_invalid' || 'invalid_password' =>
          'Mật khẩu hiện tại không đúng. Vui lòng kiểm tra lại.',
        'same_password' => 'Mật khẩu mới phải khác mật khẩu hiện tại.',
        'weak_password' => 'Mật khẩu mới chưa đáp ứng yêu cầu bảo mật.',
        'reauthentication_needed' => 'Phiên xác thực cần được làm mới. Vui lòng đăng nhập lại rồi đổi mật khẩu.',
        _ => 'Không thể đổi mật khẩu. Hãy kiểm tra thông tin và thử lại.',
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể kết nối để đổi mật khẩu. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(String label, TextEditingController controller, int index, String? Function(String?) validator) =>
    TextFormField(
      controller: controller, obscureText: _hidden[index], enabled: !_saving,
      autocorrect: false, enableSuggestions: false,
      autofillHints: [index == 0 ? AutofillHints.password : AutofillHints.newPassword],
      textInputAction: index == 2 ? TextInputAction.done : TextInputAction.next,
      onFieldSubmitted: index == 2 ? (_) => _save() : null,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(index == 0 ? Icons.lock_outline_rounded : Icons.password_rounded),
        suffixIcon: IconButton(
          tooltip: _hidden[index] ? 'Hiện $label' : 'Ẩn $label',
          onPressed: _saving ? null : () => setState(() => _hidden[index] = !_hidden[index]),
          icon: Icon(_hidden[index] ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      ),
    );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const jade = Color(0xFF00796B);
    return PopScope(canPop: !_saving, child: Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: SizedBox(width: 480, child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(key: _form, child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: jade.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.lock_reset_rounded, color: jade, size: 26)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Đổi mật khẩu', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: colors.onSurface)),
              const SizedBox(height: 4),
              Text('Bảo vệ tài khoản quản trị của bạn', style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant)),
            ])),
          ]),
          const SizedBox(height: 22),
          _field('Mật khẩu hiện tại', _current, 0, (value) => value == null || value.isEmpty ? 'Vui lòng nhập mật khẩu hiện tại.' : null),
          const SizedBox(height: 16),
          _field('Mật khẩu mới', _next, 1, (value) {
            if (value == null || value.length < 6) return 'Mật khẩu cần ít nhất 6 ký tự.';
            if (value == _current.text) return 'Mật khẩu mới phải khác mật khẩu hiện tại.';
            return null;
          }),
          const SizedBox(height: 8),
          Text('Dùng ít nhất 6 ký tự. Nên kết hợp chữ, số và ký tự đặc biệt.',
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
          const SizedBox(height: 16),
          _field('Nhập lại mật khẩu mới', _confirm, 2, (value) => value == null || value.isEmpty
            ? 'Vui lòng nhập lại mật khẩu mới.' : value != _next.text ? 'Mật khẩu xác nhận chưa khớp.' : null),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Container(padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: colors.errorContainer.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(12)),
              child: Text(_error!, style: TextStyle(color: colors.onErrorContainer, fontSize: 13))),
          ],
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(backgroundColor: jade, foregroundColor: Colors.white,
              minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            icon: _saving ? const DotsLoadingIndicator(size: 20, color: Colors.white) : const Icon(Icons.check_rounded, size: 20),
            label: Text(_saving ? 'Đang xác minh và lưu' : 'Xác nhận đổi mật khẩu'),
          ),
          const SizedBox(height: 6),
          TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const Text('Hủy')),
        ])),
      )),
    ));
  }
}

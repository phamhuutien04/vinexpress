import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/cloudinary_service.dart';
import '../services/customer_auth_service.dart';
import 'dots_loading_indicator.dart';

/// Tap to choose and save an avatar for the signed-in account, regardless of role.
class AccountAvatar extends StatefulWidget {
  const AccountAvatar({super.key, this.size = 64, this.editable = true, this.fallbackText});
  final double size;
  final bool editable;
  final String? fallbackText;

  @override
  State<AccountAvatar> createState() => _AccountAvatarState();
}

class _AccountAvatarState extends State<AccountAvatar> {
  static final _revision = ValueNotifier(0);
  bool _saving = false;

  Future<void> _change() async {
    if (_saving) return;
    final uid = Supabase.instance.client.auth.currentUser?.id;
    setState(() => _saving = true);
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery, imageQuality: 85,
        maxWidth: 800, maxHeight: 800, requestFullMetadata: false,
      );
      if (image == null || !mounted) return;
      final bytes = await image.readAsBytes();
      if (bytes.length > 8 * 1024 * 1024) {
        throw const FormatException('Ảnh tối đa 8 MB. Hãy chọn ảnh nhỏ hơn.');
      }
      if (!mounted || uid == null ||
          Supabase.instance.client.auth.currentUser?.id != uid) {
        return;
      }
      final url = await CloudinaryService().uploadAvatar(bytes);
      if (Supabase.instance.client.auth.currentUser?.id != uid) return;
      await CustomerAuthService().updateAvatar(url);
      _revision.value++;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(content: Text('Đã cập nhật ảnh đại diện')),
        );
      }
    } on FormatException catch (error) {
      _error(error.message);
    } on CloudinaryUploadException catch (error) {
      _error(error.message);
    } on PostgrestException catch (error) {
      _error(error.code == 'PGRST202'
          ? 'Cần cập nhật chức năng ảnh đại diện trên Supabase.'
          : 'Không lưu được ảnh đại diện. Hãy thử lại.');
    } catch (_) {
      _error('Không cập nhật được ảnh. Hãy kiểm tra kết nối và thử lại.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _error(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(AppSnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: _revision,
    builder: (context, _, child) {
      final profile = CustomerAuthService.currentEmployee ?? CustomerAuthService.currentCustomer;
      final url = '${profile?['avt'] ?? ''}'.trim();
      Widget fallback() => widget.fallbackText?.isNotEmpty == true
          ? Center(child: Text(widget.fallbackText!,
              style: TextStyle(fontWeight: FontWeight.w800,
                fontSize: widget.size * .3,
                color: Theme.of(context).colorScheme.onPrimaryContainer)))
          : Icon(Icons.person, size: widget.size * .5);
      return Semantics(
        button: widget.editable, label: widget.editable ? 'Đổi ảnh đại diện' : 'Ảnh đại diện tài khoản',
        child: Tooltip(
          message: widget.editable ? 'Bấm để đổi ảnh đại diện' : 'Ảnh đại diện',
          child: InkWell(
            onTap: _saving || !widget.editable ? null : _change,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: widget.size, height: widget.size,
              child: Stack(fit: StackFit.expand, children: [
                ClipOval(
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: url.isEmpty
                        ? fallback()
                        : Image.network(url, fit: BoxFit.cover,
                            errorBuilder: (_, error, stack) => fallback()),
                  ),
                ),
                if (_saving) const Center(child: DotsLoadingIndicator()),
                if (!_saving && widget.editable) const Positioned(
                  bottom: 0, right: 0,
                  child: CircleAvatar(radius: 10, child: Icon(Icons.camera_alt, size: 12)),
                ),
              ]),
            ),
          ),
        ),
      );
    },
  );
}

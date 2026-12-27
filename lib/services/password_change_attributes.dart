import 'package:supabase_flutter/supabase_flutter.dart';

/// Compatibility with the installed GoTrue SDK, which does not yet expose
/// Supabase Auth's current_password field. Keep this in the authenticated
/// updateUser request, never user metadata or a separate sign-in session.
class PasswordChangeAttributes extends UserAttributes {
  PasswordChangeAttributes({required String currentPassword, required String newPassword})
      : _currentPassword = currentPassword, super(password: newPassword);
  final String _currentPassword;

  @override
  Map<String, dynamic> toJson() => {...super.toJson(), 'current_password': _currentPassword};
}

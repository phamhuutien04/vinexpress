import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/supabase_config.dart';
import 'order_service.dart';
import 'wallet_service.dart';

class CustomerAuthException implements Exception {
  const CustomerAuthException(this.message, {this.isLocked = false});
  final String message;
  final bool isLocked;

  @override
  String toString() => message;
}

enum AccountType { customer, employee }

class LoginResult {
  const LoginResult({required this.type, required this.profile});

  final AccountType type;
  final Map<String, dynamic> profile;
}

class CustomerAuthService {
  CustomerAuthService({SupabaseClient? client}) : _clientOverride = client;

  final SupabaseClient? _clientOverride;
  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  static Map<String, dynamic>? currentCustomer;
  static Map<String, dynamic>? currentEmployee;

  String _normalizePhone(String phone) =>
      phone.replaceAll(RegExp(r'[^0-9+]'), '');

  Future<LoginResult> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const CustomerAuthException('Email hoặc mật khẩu không đúng.');
      }
      return _loadProfile(user);
    } on CustomerAuthException {
      rethrow;
    } on AuthException catch (error) {
      throw CustomerAuthException(_authMessage(error.message));
    } on PostgrestException catch (error) {
      throw CustomerAuthException(
        'Không thể tải hồ sơ khách hàng: ${error.message}',
      );
    } catch (_) {
      throw const CustomerAuthException(
        'Không thể kết nối máy chủ. Vui lòng thử lại.',
      );
    }
  }

  /// Google OAuth creates a customer account on its first successful login.
  /// Employee accounts remain provisioned by an administrator.
  Future<void> signInWithGoogle({required String redirectTo}) async {
    try {
      final opened = await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: redirectTo,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      if (!opened) {
        throw const CustomerAuthException(
          'Không thể mở trang đăng nhập Google. Vui lòng thử lại.',
        );
      }
    } on CustomerAuthException {
      rethrow;
    } on AuthException catch (error) {
      throw CustomerAuthException(_authMessage(error.message));
    } catch (_) {
      throw const CustomerAuthException(
        'Không thể kết nối đăng nhập Google. Vui lòng thử lại.',
      );
    }
  }

  /// Links Google to the current signed-in account, instead of creating a
  /// second customer profile. Subsequent Google sign-ins restore this account.
  Future<void> linkGoogleIdentity({required String redirectTo}) async {
    try {
      final opened = await _client.auth.linkIdentity(
        OAuthProvider.google,
        redirectTo: redirectTo,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      if (!opened) {
        throw const CustomerAuthException(
          'Không thể mở trang liên kết Google. Vui lòng thử lại.',
        );
      }
    } on CustomerAuthException {
      rethrow;
    } on AuthException catch (error) {
      throw CustomerAuthException(_authMessage(error.message));
    } catch (_) {
      throw const CustomerAuthException(
        'Không thể liên kết Google. Vui lòng thử lại.',
      );
    }
  }

  Future<LoginResult?> restoreSession({bool rethrowAuthErrors = false}) async {
    final user = _client.auth.currentUser;
    if (user == null || _client.auth.currentSession == null) return null;
    try {
      return await _loadProfile(user);
    } on CustomerAuthException {
      await _client.auth.signOut();
      currentCustomer = null;
      currentEmployee = null;
      if (rethrowAuthErrors) rethrow;
      return null;
    } catch (_) {
      await _client.auth.signOut();
      currentCustomer = null;
      currentEmployee = null;
      return null;
    }
  }

  Future<LoginResult> _loadProfile(User user) async {
    final metadataRole = '${user.userMetadata?['vai_tro'] ?? ''}';
    if (metadataRole == 'NHAN_VIEN') {
      final employee = await _employeeProfile(user.id);
      if (employee != null) return await _employeeResult(employee);
    }

    final customer = await _client
        .from('khach_hang')
        .select(
          'id, auth_user_id, ho_ten, so_dien_thoai, email, dia_chi, avt, trang_thai',
        )
        .eq('auth_user_id', user.id)
        .maybeSingle();
    if (customer != null) {
      if (customer['trang_thai'] != 'HOAT_DONG') {
        await _client.auth.signOut();
        throw const CustomerAuthException(
          'Tài khoản của bạn đã bị khóa bởi quản trị viên. Vui lòng liên hệ CSKH (Hotline: 1900 6868) để được hỗ trợ.',
          isLocked: true,
        );
      }
      currentCustomer = Map<String, dynamic>.from(customer);
      currentEmployee = null;
      return LoginResult(type: AccountType.customer, profile: currentCustomer!);
    }

    final employee = await _employeeProfile(user.id);
    if (employee != null) return await _employeeResult(employee);
    throw const CustomerAuthException(
      'Không tìm thấy hồ sơ của tài khoản này.',
    );
  }

  Future<Map<String, dynamic>?> _employeeProfile(String userId) async {
    final employee = await _client
        .from('nhan_vien')
        .select(
          'id, auth_user_id, ho_ten, so_dien_thoai, email, kho_hang_id, '
          'vai_tro, trang_thai, trang_thai_duyet',
        )
        .eq('auth_user_id', userId)
        .maybeSingle();
    return employee == null ? null : Map<String, dynamic>.from(employee);
  }

  Future<LoginResult> _employeeResult(Map<String, dynamic> employee) async {
    final approval = '${employee['trang_thai_duyet'] ?? ''}'.toUpperCase();
    final status = '${employee['trang_thai'] ?? ''}'.toUpperCase();
    if (approval == 'CHO_DUYET') {
      await _client.auth.signOut();
      throw const CustomerAuthException(
        'Tài khoản nhân viên đang chờ quản trị viên xét duyệt.',
      );
    }
    if (approval == 'TU_CHOI') {
      await _client.auth.signOut();
      throw const CustomerAuthException(
        'Hồ sơ đăng ký nhân viên đã bị từ chối. Vui lòng liên hệ CSKH (Hotline: 1900 6868) để được hỗ trợ.',
      );
    }
    if (status != 'HOAT_DONG') {
      await _client.auth.signOut();
      throw const CustomerAuthException(
        'Tài khoản của bạn đã bị khóa bởi quản trị viên. Vui lòng liên hệ CSKH (Hotline: 1900 6868) để được hỗ trợ.',
        isLocked: true,
      );
    }
    currentEmployee = employee;
    currentCustomer = null;
    return LoginResult(type: AccountType.employee, profile: currentEmployee!);
  }

  Future<String> register({
    required String fullName,
    required String phone,
    required String password,
    required String email,
    String? address,
  }) async {
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final response = await _client.auth.signUp(
        email: normalizedEmail,
        password: password,
        data: {
          'ho_ten': fullName.trim(),
          'so_dien_thoai': _normalizePhone(phone),
          'dia_chi': _nullable(address),
          'vai_tro': 'KHACH_HANG',
        },
      );

      if (response.user == null) {
        throw const CustomerAuthException('Không thể tạo tài khoản.');
      }
      return normalizedEmail;
    } on CustomerAuthException {
      rethrow;
    } on AuthException catch (error) {
      final normalized = error.message.toLowerCase();
      if (normalized.contains('database error saving new user') ||
          normalized.contains('unexpected_failure')) {
        throw const CustomerAuthException(
          'Không tạo được hồ sơ khách hàng. Email hoặc số điện thoại có thể '
          'đã được đăng ký. Vui lòng dùng thông tin khác.',
        );
      }
      throw CustomerAuthException(_authMessage(error.message));
    } catch (_) {
      throw const CustomerAuthException(
        'Không thể kết nối máy chủ. Vui lòng thử lại.',
      );
    }
  }

  /// Registers an employee account. Employee accounts stay pending until an
  /// administrator approves them in the `nhan_vien` table.
  Future<String> registerEmployee({
    required String fullName,
    required String phone,
    required String password,
    required String email,
    required String employeeRole,
  }) async {
    const allowedRoles = {'NHAN_VIEN_KHO', 'VAN_CHUYEN', 'SHIPPER'};
    if (!allowedRoles.contains(employeeRole)) {
      throw const CustomerAuthException('Vai trò nhân viên không hợp lệ.');
    }

    try {
      final normalizedEmail = email.trim().toLowerCase();
      final normalizedPhone = _normalizePhone(phone);
      final availability = await _client.rpc(
        'kiem_tra_dang_ky_nhan_vien',
        params: {
          'p_email': normalizedEmail,
          'p_so_dien_thoai': normalizedPhone,
        },
      );
      if (availability == 'EMAIL_DA_TON_TAI') {
        throw const CustomerAuthException(
          'Email này đã được đăng ký. Vui lòng dùng email khác.',
        );
      }
      if (availability == 'SO_DIEN_THOAI_DA_TON_TAI') {
        throw const CustomerAuthException(
          'Số điện thoại này đã được đăng ký cho nhân viên khác.',
        );
      }
      final response = await _client.auth.signUp(
        email: normalizedEmail,
        password: password,
        data: {
          'ho_ten': fullName.trim(),
          'so_dien_thoai': normalizedPhone,
          'vai_tro': 'NHAN_VIEN',
          'vai_tro_nhan_vien': employeeRole,
        },
      );
      if (response.user == null) {
        throw const CustomerAuthException('Không thể tạo tài khoản nhân viên.');
      }
      return normalizedEmail;
    } on CustomerAuthException {
      rethrow;
    } on AuthException catch (error) {
      final normalized = error.message.toLowerCase();
      if (normalized.contains('database error saving new user') ||
          normalized.contains('unexpected_failure')) {
        throw const CustomerAuthException(
          'Không tạo được hồ sơ nhân viên. Email hoặc số điện thoại có thể '
          'đã được đăng ký, hoặc trigger nhân viên chưa được cài đặt.',
        );
      }
      throw CustomerAuthException(_authMessage(error.message));
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' ||
          error.message.contains('kiem_tra_dang_ky_nhan_vien')) {
        throw const CustomerAuthException(
          'Chưa cài chức năng đăng ký nhân viên trên Supabase. '
          'Vui lòng chạy lại file employee_auth_setup.sql.',
        );
      }
      throw CustomerAuthException(error.message);
    } catch (_) {
      throw const CustomerAuthException(
        'Không thể kết nối máy chủ. Vui lòng thử lại.',
      );
    }
  }

  Future<void> logout() async {
    currentCustomer = null;
    currentEmployee = null;
    OrderService.clearCache();
    WalletService.clearCache();
    await _client.auth.signOut();
  }

  String? _nullable(String? value) {
    final result = value?.trim();
    return result == null || result.isEmpty ? null : result;
  }

  String _authMessage(String message) {
    final normalized = message.toLowerCase();
    if (normalized.contains('invalid login credentials')) {
      return 'Email hoặc mật khẩu không đúng.';
    }
    if (normalized.contains('email not confirmed')) {
      return 'Vui lòng xác nhận email trước khi đăng nhập.';
    }
    if (normalized.contains('already registered') ||
        normalized.contains('already been registered')) {
      return 'Email này đã được đăng ký.';
    }
    if (normalized.contains('password')) {
      return 'Mật khẩu chưa đáp ứng yêu cầu bảo mật.';
    }
    if (normalized.contains('database error saving new user') ||
        normalized.contains('unexpected_failure')) {
      return 'Máy chủ không tạo được hồ sơ. Email hoặc số điện thoại có thể '
          'đã được đăng ký.';
    }
    return message;
  }
}

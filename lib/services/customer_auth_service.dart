import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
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
  static LoginResult? warmSessionResult;

  Future<void> updateAvatar(String url) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const CustomerAuthException('Bạn cần đăng nhập lại.');
    await _client.rpc('cap_nhat_anh_dai_dien', params: {'p_url': url});
    if (_client.auth.currentUser?.id != uid) return;
    currentCustomer?['avt'] = url;
    currentEmployee?['avt'] = url;
    final profile = currentEmployee ?? currentCustomer;
    if (profile != null) {
      final result = LoginResult(
        type: currentEmployee != null ? AccountType.employee : AccountType.customer,
        profile: profile,
      );
      warmSessionResult = result;
      await _saveProfileCache(uid, result);
    }
  }

  static const _profileCachePrefix = 'vinexpress_cached_profile_v1_';

  /// Khôi phục tức thì hồ sơ từ bộ nhớ máy (~5ms) ngay lúc mở app, không phải đợi mạng.
  static Future<void> warmFromDisk() async {
    final client = SupabaseConfig.client;
    final user = client.auth.currentUser;
    if (user == null || client.auth.currentSession == null) {
      warmSessionResult = null;
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_profileCachePrefix${user.id}');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final typeName = '${decoded['type'] ?? ''}';
      final profileRaw = decoded['profile'];
      if (profileRaw is! Map) return;
      final profile = Map<String, dynamic>.from(profileRaw);
      if (typeName == 'customer') {
        currentCustomer = profile;
        currentEmployee = null;
        warmSessionResult = LoginResult(
          type: AccountType.customer,
          profile: profile,
        );
        await OrderService.warmDiskCache(user.id);
      } else if (typeName == 'employee') {
        currentEmployee = profile;
        currentCustomer = null;
        warmSessionResult = LoginResult(
          type: AccountType.employee,
          profile: profile,
        );
      }
    } catch (_) {}
  }

  Future<void> _saveProfileCache(String uid, LoginResult result) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_profileCachePrefix$uid',
        jsonEncode({
          'type': result.type == AccountType.customer ? 'customer' : 'employee',
          'profile': result.profile,
        }),
      );
    } catch (_) {}
  }

  Future<void> _clearProfileCache([String? uid]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (uid != null) {
        await prefs.remove('$_profileCachePrefix$uid');
      } else {
        for (final key in prefs.getKeys().toList()) {
          if (key.startsWith(_profileCachePrefix)) {
            await prefs.remove(key);
          }
        }
      }
    } catch (_) {}
  }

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
    if (user == null || _client.auth.currentSession == null) {
      warmSessionResult = null;
      return null;
    }

    // Nếu đã có bản cache cục bộ thì trả về ngay lập tức (0ms chờ mạng),
    // đồng thời xác thực lại hồ sơ ở nền.
    if (!rethrowAuthErrors && warmSessionResult != null) {
      final cached = warmSessionResult!;
      unawaited(_refreshProfileSilently(user));
      return cached;
    }

    try {
      return await _loadProfile(user);
    } on CustomerAuthException {
      await _clearProfileCache(user.id);
      warmSessionResult = null;
      await _client.auth.signOut();
      currentCustomer = null;
      currentEmployee = null;
      if (rethrowAuthErrors) rethrow;
      return null;
    } catch (_) {
      // Nếu mạng yếu/mất mạng tạm thời lúc mở app mà có cache cục bộ thì vẫn giữ phiên đăng nhập.
      if (warmSessionResult != null) return warmSessionResult;
      return null;
    }
  }

  Future<void> _refreshProfileSilently(User user) async {
    try {
      await _loadProfile(user);
    } on CustomerAuthException {
      await _clearProfileCache(user.id);
      warmSessionResult = null;
      currentCustomer = null;
      currentEmployee = null;
      await _client.auth.signOut();
    } catch (_) {
      // Giữ nguyên dữ liệu cache nếu mạng chập chờn tạm thời.
    }
  }

  Future<LoginResult> _loadProfile(User user) async {
    final metadataRole = '${user.userMetadata?['vai_tro'] ?? ''}'
        .trim()
        .toUpperCase();
    const employeeRoles = {
      'NHAN_VIEN',
      'ADMIN',
      'QUAN_LY_KHO',
      'NHAN_VIEN_KHO',
      'VAN_CHUYEN',
      'SHIPPER',
      'NHAN_VIEN_LAY_HANG',
      'NHAN_VIEN_GIAO_HANG',
    };

    if (employeeRoles.contains(metadataRole)) {
      final employee = await _employeeProfile(user.id);
      if (employee != null) {
        final res = await _employeeResult(employee);
        warmSessionResult = res;
        unawaited(_saveProfileCache(user.id, res));
        return res;
      }
    } else if (metadataRole == 'KHACH_HANG') {
      final customer = await _customerProfile(user.id);
      if (customer != null) {
        final res = await _customerResult(customer);
        warmSessionResult = res;
        unawaited(_saveProfileCache(user.id, res));
        return res;
      }
    }

    // Truy vấn song song cả 2 bảng thay vì chờ tuần tự từng bảng (giảm 50% thời gian mạng).
    final pair = await Future.wait([
      _customerProfile(user.id),
      _employeeProfile(user.id),
    ]);
    final customer = pair[0];
    final employee = pair[1];

    if (customer != null) {
      final res = await _customerResult(customer);
      warmSessionResult = res;
      unawaited(_saveProfileCache(user.id, res));
      return res;
    }
    if (employee != null) {
      final res = await _employeeResult(employee);
      warmSessionResult = res;
      unawaited(_saveProfileCache(user.id, res));
      return res;
    }
    throw const CustomerAuthException(
      'Không tìm thấy hồ sơ của tài khoản này.',
    );
  }

  Future<Map<String, dynamic>?> _customerProfile(String userId) async {
    final customer = await _client
        .from('khach_hang')
        .select(
          'id, auth_user_id, ho_ten, so_dien_thoai, email, dia_chi, avt, trang_thai',
        )
        .eq('auth_user_id', userId)
        .maybeSingle();
    return customer == null ? null : Map<String, dynamic>.from(customer);
  }

  Future<LoginResult> _customerResult(Map<String, dynamic> customer) async {
    if (customer['trang_thai'] != 'HOAT_DONG') {
      await _client.auth.signOut();
      throw const CustomerAuthException(
        'Tài khoản của bạn đã bị khóa bởi quản trị viên. Vui lòng liên hệ CSKH (Hotline: 1900 6868) để được hỗ trợ.',
        isLocked: true,
      );
    }
    currentCustomer = customer;
    currentEmployee = null;
    return LoginResult(type: AccountType.customer, profile: currentCustomer!);
  }

  Future<Map<String, dynamic>?> _employeeProfile(String userId) async {
    final employee = await _client
        .from('nhan_vien')
        .select(
          'id, auth_user_id, ho_ten, so_dien_thoai, email, kho_hang_id, '
          'vai_tro, trang_thai, trang_thai_duyet, avt',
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

  Future<Map<String, dynamic>> updateCustomerProfile({
    required String fullName,
    required String phone,
    required String address,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const CustomerAuthException('Vui lòng đăng nhập lại.');
    }
    final cleanName = fullName.trim();
    final cleanPhone = phone.replaceAll(RegExp(r'\s+'), '').trim();
    final cleanAddress = address.trim();
    if (cleanName.isEmpty) {
      throw const CustomerAuthException('Vui lòng nhập họ và tên.');
    }
    if (cleanPhone.isNotEmpty && !RegExp(r'^[0-9+]{9,12}$').hasMatch(cleanPhone)) {
      throw const CustomerAuthException('Số điện thoại không hợp lệ (9–11 số).');
    }
    try {
      final updated = await _client
          .from('khach_hang')
          .update({
            'ho_ten': cleanName,
            'so_dien_thoai': cleanPhone.isEmpty ? null : cleanPhone,
            'dia_chi': cleanAddress.isEmpty ? null : cleanAddress,
          })
          .eq('auth_user_id', user.id)
          .select(
            'id, auth_user_id, ho_ten, so_dien_thoai, email, dia_chi, avt, trang_thai',
          )
          .single();
      final map = Map<String, dynamic>.from(updated);
      currentCustomer = map;
      final res = LoginResult(type: AccountType.customer, profile: map);
      warmSessionResult = res;
      unawaited(_saveProfileCache(user.id, res));
      return map;
    } on PostgrestException catch (error) {
      if (error.code == '23505') {
        throw const CustomerAuthException(
          'Số điện thoại này đã được tài khoản khác sử dụng.',
        );
      }
      throw CustomerAuthException(error.message);
    }
  }

  Future<void> logout() async {
    final uid = _client.auth.currentUser?.id;
    currentCustomer = null;
    currentEmployee = null;
    warmSessionResult = null;
    OrderService.clearCache();
    WalletService.clearCache();
    await _clearProfileCache(uid);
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

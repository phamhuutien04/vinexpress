import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';

class WalletServiceException implements Exception {
  const WalletServiceException(this.message);
  final String message;
}

class WalletService {
  WalletService({SupabaseClient? client}) : _clientOverride = client;

  final SupabaseClient? _clientOverride;
  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  static const _cacheTtl = Duration(seconds: 20);

  static String? _cachedUid;
  static Map<String, dynamic>? _cachedWallet;
  static DateTime? _cachedWalletAt;
  static Future<Map<String, dynamic>>? _inFlightWallet;

  static List<Map<String, dynamic>>? _cachedTx;
  static DateTime? _cachedTxAt;
  static Future<List<Map<String, dynamic>>>? _inFlightTx;

  static Map<String, dynamic>? get cachedWalletInfo {
    final uid = SupabaseConfig.client.auth.currentUser?.id;
    if (uid == null || uid != _cachedUid) return null;
    return _cachedWallet;
  }

  static List<Map<String, dynamic>>? get cachedTransactions {
    final uid = SupabaseConfig.client.auth.currentUser?.id;
    if (uid == null || uid != _cachedUid) return null;
    return _cachedTx;
  }

  static void invalidateCache() {
    _cachedWallet = null;
    _cachedWalletAt = null;
    _inFlightWallet = null;
    _cachedTx = null;
    _cachedTxAt = null;
    _inFlightTx = null;
  }

  static void clearCache() {
    _cachedUid = null;
    invalidateCache();
  }

  Future<Map<String, dynamic>> getWalletInfo({
    bool forceRefresh = false,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (_clientOverride == null && !forceRefresh && uid != null) {
      if (_cachedUid == uid &&
          _cachedWallet != null &&
          _cachedWalletAt != null &&
          DateTime.now().difference(_cachedWalletAt!) < _cacheTtl) {
        return _cachedWallet!;
      }
      if (_inFlightWallet != null && _cachedUid == uid) {
        return _inFlightWallet!;
      }
    }

    Future<Map<String, dynamic>> run() async {
      try {
        final data = await _client.rpc('thong_tin_vi');
        final rows = List<Map<String, dynamic>>.from(data as List);
        final result = rows.isEmpty ? <String, dynamic>{} : rows.first;
        if (_clientOverride == null && uid != null) {
          _cachedUid = uid;
          _cachedWallet = result;
          _cachedWalletAt = DateTime.now();
        }
        return result;
      } on PostgrestException catch (error) {
        throw WalletServiceException(error.message);
      } finally {
        if (_clientOverride == null) _inFlightWallet = null;
      }
    }

    final future = run();
    if (_clientOverride == null && uid != null) {
      _cachedUid = uid;
      _inFlightWallet = future;
    }
    return future;
  }

  static String sanitizeTransactionNote(dynamic raw) {
    final text = '${raw ?? ''}'.trim();
    if (text.isEmpty) return '';
    final lower = text.toLowerCase();
    if (lower.contains('nạp tiền') && lower.contains('payos')) {
      return 'Nạp tiền qua mã QR ngân hàng';
    }
    if (lower.contains('hủy') && lower.contains('payos')) {
      return 'Đã hủy giao dịch nạp ví qua mã QR';
    }
    return text.replaceAll(
      RegExp('payos', caseSensitive: false),
      'mã QR ngân hàng',
    );
  }

  static List<Map<String, dynamic>> sanitizeTransactions(
    Iterable<dynamic> rows,
  ) {
    return rows.map((raw) {
      final map = Map<String, dynamic>.from(raw as Map);
      if (map['noi_dung'] != null) {
        map['noi_dung'] = sanitizeTransactionNote(map['noi_dung']);
      }
      return map;
    }).toList();
  }

  Future<List<Map<String, dynamic>>> getTransactions({
    bool forceRefresh = false,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (_clientOverride == null && !forceRefresh && uid != null) {
      if (_cachedUid == uid &&
          _cachedTx != null &&
          _cachedTxAt != null &&
          DateTime.now().difference(_cachedTxAt!) < _cacheTtl) {
        return _cachedTx!;
      }
      if (_inFlightTx != null && _cachedUid == uid) {
        return _inFlightTx!;
      }
    }

    Future<List<Map<String, dynamic>>> run() async {
      try {
        final data = await _client.rpc('lich_su_giao_dich_vi');
        final list = sanitizeTransactions(data as List);
        if (_clientOverride == null && uid != null) {
          _cachedUid = uid;
          _cachedTx = list;
          _cachedTxAt = DateTime.now();
        }
        return list;
      } on PostgrestException catch (error) {
        throw WalletServiceException(error.message);
      } finally {
        if (_clientOverride == null) _inFlightTx = null;
      }
    }

    final future = run();
    if (_clientOverride == null && uid != null) {
      _cachedUid = uid;
      _inFlightTx = future;
    }
    return future;
  }

  Future<int> requestTopUp(double amount) async {
    try {
      final data = await _client.rpc(
        'tao_yeu_cau_nap_vi',
        params: {'p_so_tien': amount, 'p_phuong_thuc': 'CHUYEN_KHOAN'},
      );
      invalidateCache();
      return (data as num).toInt();
    } on PostgrestException catch (error) {
      throw WalletServiceException(error.message);
    }
  }

  Future<int> requestWithdrawal({required double amount}) async {
    try {
      final data = await _client.rpc(
        'tao_yeu_cau_rut_vi',
        params: {'p_so_tien': amount},
      );
      invalidateCache();
      return (data as num).toInt();
    } on PostgrestException catch (error) {
      throw WalletServiceException(error.message);
    }
  }

  Future<void> linkBankAccount({
    required String bankName,
    required String accountNumber,
    required String accountHolder,
  }) async {
    try {
      await _client.rpc(
        'lien_ket_tai_khoan_ngan_hang_vi',
        params: {
          'p_ngan_hang': bankName,
          'p_so_tai_khoan': accountNumber,
          'p_chu_tai_khoan': accountHolder,
        },
      );
      invalidateCache();
    } on PostgrestException catch (error) {
      throw WalletServiceException(error.message);
    }
  }

  Future<Map<String, dynamic>?> getLinkedBankAccount() async {
    try {
      final data = await _client.rpc('thong_tin_tai_khoan_ngan_hang_vi');
      final rows = List<Map<String, dynamic>>.from(data as List);
      return rows.isEmpty ? null : rows.first;
    } on PostgrestException catch (error) {
      throw WalletServiceException(error.message);
    }
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/config/supabase_config.dart';
import 'system_notification_stub.dart'
    if (dart.library.js_interop) 'system_notification_web.dart';
import 'wallet_service.dart';

enum SystemNotificationDelivery {
  nativeAndroidStatusBar,
  webSystemNotification,
  inAppBannerFallback,
}

class SystemNotificationService {
  SystemNotificationService._();
  static final SystemNotificationService instance =
      SystemNotificationService._();

  static const _channel = MethodChannel(
    'com.vinexpress.app/system_notifications',
  );

  int _nextId = 1000;
  String? _activeUserId;
  final Set<String> _deliveredEventKeys = <String>{};

  void _syncUserScope() {
    final uid = SupabaseConfig.client.auth.currentUser?.id;
    if (uid != _activeUserId) {
      _activeUserId = uid;
      _deliveredEventKeys.clear();
    }
  }

  /// Đánh dấu sự kiện sẵn có lúc vừa mở màn hình để không bắn lại lịch sử cũ.
  void seedDeliveredKey(String eventKey) {
    _syncUserScope();
    _deliveredEventKeys.add(eventKey);
  }

  /// Chỉ đẩy thông báo đúng 1 lần cho mỗi mã sự kiện thực tế phát sinh.
  Future<void> showOnce({
    required String eventKey,
    required String title,
    required String body,
    String? subText,
  }) async {
    _syncUserScope();
    if (!_deliveredEventKeys.add(eventKey)) return;
    if (_deliveredEventKeys.length > 800) {
      final keep = _deliveredEventKeys
          .skip(_deliveredEventKeys.length - 500)
          .toList();
      _deliveredEventKeys
        ..clear()
        ..addAll(keep);
    }
    await show(title: title, body: body, subText: subText);
  }

  Future<bool> ensurePermission() async {
    if (kIsWeb) return true;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return true;
    }
    try {
      final status = await Permission.notification.status;
      if (status.isGranted) return true;
      final requested = await Permission.notification.request();
      return requested.isGranted;
    } catch (_) {
      return true;
    }
  }

  /// Đẩy thông báo thật ra thanh trạng thái điện thoại (Android NotificationManager)
  /// hoặc thông báo hệ thống trình duyệt (Web Notification API).
  Future<SystemNotificationDelivery> show({
    required String title,
    required String body,
    String? subText,
    int delayMs = 0,
  }) async {
    final id = _nextId++;
    if (kIsWeb) {
      if (delayMs > 0) {
        await Future<void>.delayed(Duration(milliseconds: delayMs));
      }
      final shown = await showWebBrowserNotification(title: title, body: body);
      return shown
          ? SystemNotificationDelivery.webSystemNotification
          : SystemNotificationDelivery.inAppBannerFallback;
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      final granted = await ensurePermission();
      if (!granted) {
        return SystemNotificationDelivery.inAppBannerFallback;
      }
      try {
        final ok = await _channel.invokeMethod<bool>('showNotification', {
          'id': id,
          'title': title,
          'body': body,
          'subText': subText,
          'delayMs': delayMs,
        });
        if (ok == true) {
          return SystemNotificationDelivery.nativeAndroidStatusBar;
        }
      } on MissingPluginException {
        // Bỏ qua nếu chưa build lại native MainActivity.kt.
      } catch (_) {}
    }

    return SystemNotificationDelivery.inAppBannerFallback;
  }

  static String formatMoney(num value) {
    final rounded = value.round().abs();
    final formatted = rounded.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
    return '${value < 0 ? '-' : ''}$formattedđ';
  }

  /// Tạo nội dung thông báo thanh trạng thái cho biến động Ví (Khách hàng & Shipper).
  static (String title, String body)? describeWalletTransaction(
    Map<String, dynamic> tx, {
    required bool isEmployee,
  }) {
    final type = '${tx['loai'] ?? ''}'.trim().toUpperCase();
    final amount = (tx['so_tien'] as num?)?.round() ?? 0;
    if (amount <= 0) return null;
    final money = formatMoney(amount);
    final code = '${tx['ma_van_don'] ?? ''}'.trim();
    final note = WalletService.sanitizeTransactionNote(tx['noi_dung']);
    final detail = [
      if (code.isNotEmpty) 'Đơn $code',
      if (note.isNotEmpty) note,
    ].join(' • ');

    return switch (type) {
      'NAP_TIEN' => (
        'Nạp tiền vào ví thành công (+$money)',
        detail.isEmpty
            ? 'Số dư ví VinExpress của bạn vừa được cộng +$money.'
            : detail,
      ),
      'THU_NHAP_GIAO_HANG' => (
        'Cộng thu nhập giao hàng (+$money)',
        detail.isEmpty
            ? 'Ví Shipper vừa được cộng +$money cước giao hàng.'
            : detail,
      ),
      'NHAN_COD' => (
        'Cộng tiền thu hộ COD (+$money)',
        detail.isEmpty
            ? 'Tiền thu hộ COD (+$money) đã được chuyển vào ví của bạn.'
            : detail,
      ),
      'HOAN_THANH_TOAN_DON_HANG' => (
        'Hoàn phí vận chuyển (+$money)',
        detail.isEmpty
            ? 'Phí vận chuyển đơn đã hủy (+$money) đã hoàn về ví.'
            : detail,
      ),
      'HOAN_COD' => (
        'Hoàn tiền tạm giữ COD (+$money)',
        detail.isEmpty ? 'Khoản COD (+$money) đã được hoàn về ví.' : detail,
      ),
      'HOAN_RUT' => (
        'Hoàn tiền yêu cầu rút (+$money)',
        detail.isEmpty
            ? 'Yêu cầu rút bị từ chối, +$money đã hoàn lại vào ví.'
            : detail,
      ),
      'RUT_TIEN' => (
        'Duyệt rút tiền thành công (-$money)',
        detail.isEmpty
            ? 'Yêu cầu rút $money về ngân hàng đã được xử lý.'
            : detail,
      ),
      _ => isEmployee && type == 'DIEU_CHINH'
          ? (
              'Điều chỉnh số dư ví ($money)',
              detail.isEmpty ? 'Số dư ví vừa được cập nhật.' : detail,
            )
          : null,
    };
  }
}

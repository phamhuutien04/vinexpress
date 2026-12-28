import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../services/system_notification_service.dart';
import '../../services/agora_call_service.dart';
import 'agora_voice_call_screen.dart';

class IncomingCallListener extends StatefulWidget {
  const IncomingCallListener({super.key, required this.child});

  final Widget child;

  @override
  State<IncomingCallListener> createState() => _IncomingCallListenerState();
}

class _IncomingCallListenerState extends State<IncomingCallListener> {
  RealtimeChannel? _channel;
  String? _showingCallId;
  Timer? _expiryTimer;
  DialogRoute<bool>? _incomingRoute;
  bool _incomingEnded = false;

  @override
  void initState() {
    super.initState();
    final userId = SupabaseConfig.client.auth.currentUser?.id;
    if (userId == null) return;
    _channel = SupabaseConfig.client
        .channel('incoming-call-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'cuoc_goi',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'nguoi_nhan_auth_id',
            value: userId,
          ),
          callback: (payload) => _showIncoming(payload.newRecord),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'cuoc_goi',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'nguoi_nhan_auth_id',
            value: userId,
          ),
          callback: (payload) => _closeIfCallEnded(payload.newRecord),
        )
        .subscribe();
  }

  Future<void> _showIncoming(Map<String, dynamic> call) async {
    final id = '${call['id'] ?? ''}';
    if (!mounted || id.isEmpty || _showingCallId != null) return;
    final expires = DateTime.tryParse('${call['het_han_luc'] ?? ''}')?.toLocal();
    if (expires != null && DateTime.now().isAfter(expires)) return;
    final orderId = (call['don_hang_id'] as num?)?.toInt();
    if (orderId == null) return;
    _showingCallId = id;
    _incomingEnded = false;
    final callerName = '${call['ten_nguoi_goi'] ?? 'VinExpress'}';
    unawaited(
      SystemNotificationService.instance.showOnce(
        eventKey: 'incoming_call_$id',
        title: 'Cuộc gọi đến trên VinExpress',
        body: '$callerName đang gọi cho bạn. Nhấn để mở ứng dụng nghe máy!',
        subText: 'Cuộc gọi thoại',
      ),
    );
    if (!kIsWeb) {
      await FlutterRingtonePlayer().playRingtone(looping: true, volume: 1);
    }
    if (!mounted || _incomingEnded) {
      if (!kIsWeb) unawaited(FlutterRingtonePlayer().stop());
      _showingCallId = null;
      return;
    }
    if (expires != null) {
      _expiryTimer?.cancel();
      _expiryTimer = Timer(expires.difference(DateTime.now()), () {
        if (_showingCallId == id && mounted) {
          _closeIncomingDialog();
        }
      });
    }
    final route = DialogRoute<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Material(
              color: Colors.white,
              elevation: 16,
              borderRadius: BorderRadius.circular(22),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: Color(0xFF00BFA5),
                      child: Icon(Icons.call, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Cuộc gọi đến',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${call['ten_nguoi_goi'] ?? 'VinExpress'} đang gọi cho bạn',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Từ chối',
                      onPressed: () => Navigator.pop(dialogContext, false),
                      icon: const Icon(Icons.call_end, color: Colors.red),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(13),
                      ),
                      child: const Icon(Icons.call),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _incomingRoute = route;
    final answer = await Navigator.of(context, rootNavigator: true).push(route).whenComplete(() {
      _incomingRoute = null;
      _expiryTimer?.cancel();
      if (!kIsWeb) FlutterRingtonePlayer().stop();
    });
    _showingCallId = null;
    if (answer != true) {
      // Rejecting before joining Agora does not emit onUserOffline.
      // Signal the same invitation so the caller can stop immediately.
      unawaited(AgoraCallService().endInvite(id));
    }
    if (answer == true && mounted && !_incomingEnded) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AgoraVoiceCallScreen(
            orderId: orderId,
            contactName: '${call['ten_nguoi_goi'] ?? 'VinExpress'}',
            notifyContact: false,
            callId: id,
          ),
        ),
      );
    }
  }

  void _closeIfCallEnded(Map<String, dynamic> call) {
    final id = '${call['id'] ?? ''}';
    if (!mounted || id.isEmpty || id != _showingCallId) return;
    if (!const {'KET_THUC', 'TU_CHOI'}.contains('${call['trang_thai']}')) return;
    _incomingEnded = true;
    _expiryTimer?.cancel();
    _closeIncomingDialog();
  }

  void _closeIncomingDialog() {
    final route = _incomingRoute;
    final navigator = route?.navigator;
    if (route == null || navigator == null || !route.isActive) return;
    if (route.isCurrent) {
      navigator.pop(false);
    } else {
      navigator.removeRoute(route);
    }
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    final channel = _channel;
    if (channel != null) SupabaseConfig.client.removeChannel(channel);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

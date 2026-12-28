import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../services/agora_call_service.dart';

class AgoraVoiceCallScreen extends StatefulWidget {
  const AgoraVoiceCallScreen({
    super.key,
    required this.orderId,
    required this.contactName,
    this.notifyContact = true,
    this.orderCode,
    this.callId,
    this.callService,
    this.engineFactory,
  });

  final int orderId;
  final String contactName;
  final bool notifyContact;
  final String? orderCode;
  final String? callId;
  final AgoraCallService? callService;
  final RtcEngine Function()? engineFactory;

  @override
  State<AgoraVoiceCallScreen> createState() => _AgoraVoiceCallScreenState();
}

class _AgoraVoiceCallScreenState extends State<AgoraVoiceCallScreen> {
  late final AgoraCallService _service;
  RtcEngine? _engine;
  String? _error;
  String _status = 'Đang kết nối…';
  bool _muted = false;
  bool _speaker = true;
  bool _connected = false;
  String _stage = 'chuẩn bị gọi';
  Timer? _unansweredCallTimer;
  Timer? _durationTimer;
  Duration _callDuration = Duration.zero;
  String? _callId;
  StreamSubscription<String>? _inviteSubscription;
  Timer? _invitePollTimer;
  bool _checkingInvite = false;
  bool _ending = false;
  bool _inviteAccepted = false;
  Future<void>? _engineCleanup;

  @override
  void initState() {
    super.initState();
    _service = widget.callService ?? AgoraCallService();
    _callId = widget.callId;
    if (_callId != null) _watchInvite(_callId!);
    _start();
  }

  Future<void> _start() async {
    _stage = 'xin quyền micro';
    final checkMicWithPlugin =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (checkMicWithPlugin) {
      try {
        if (!await Permission.microphone.request().isGranted) {
          if (mounted) {
            setState(() => _error = 'Cần cho phép micro để gọi thoại.');
          }
          return;
        }
      } catch (_) {
        // Trên nền tảng không hỗ trợ permission_handler, để Agora SDK tự xin quyền micro.
      }
    }
    if (!mounted || _ending) return;
    try {
      _stage = 'tạo token';
      final credentials = await _service.createCredentials(
        widget.orderId,
        notify: widget.notifyContact,
      );
      _callId = widget.callId ?? credentials.callId;
      if (!mounted || _ending) {
        unawaited(_service.endInvite(_callId));
        return;
      }
      if (_inviteSubscription == null && _callId != null) _watchInvite(_callId!);
      await _refreshInviteStatus();
      if (!mounted || _ending) return;
      _stage = 'tạo Agora RTC';
      final engine = (widget.engineFactory ?? createAgoraRtcEngine)();
      _engine = engine;
      _stage = 'khởi tạo Agora RTC';
      await engine.initialize(
        RtcEngineContext(
          appId: credentials.appId,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );
      if (!mounted || _ending) return;
      engine.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (connection, elapsed) {
            if (mounted && !_ending) {
              setState(
                () => _status = 'Đang chờ ${widget.contactName} vào cuộc gọi',
              );
            }
            if (widget.notifyContact && !_ending && !_inviteAccepted) {
              _unansweredCallTimer?.cancel();
              _unansweredCallTimer = Timer(const Duration(seconds: 30), () {
                if (!_connected && !_inviteAccepted && mounted && !_ending) _endUnansweredCall();
              });
            }
          },
          onUserJoined: (connection, remoteUid, elapsed) {
            if (!mounted || _ending) return;
            _unansweredCallTimer?.cancel();
            _durationTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
              if (mounted) setState(() => _callDuration += const Duration(seconds: 1));
            });
            if (mounted) {
              setState(() {
                _connected = true;
                _status = 'Đang gọi';
              });
            }
          },
          onUserOffline: (connection, remoteUid, reason) {
            _durationTimer?.cancel();
            if (mounted && !_ending) unawaited(_endAfterRemoteLeft());
          },
          onError: (err, msg) {
            if (mounted && !_ending) setState(() => _error = 'Không thể gọi: $msg');
          },
        ),
      );
      _stage = 'vào phòng gọi';
      await engine.joinChannel(
        token: credentials.token,
        channelId: credentials.channel,
        uid: credentials.uid,
        options: const ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileCommunication,
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          publishMicrophoneTrack: true,
          autoSubscribeAudio: true,
        ),
      );
    } on AgoraCallException catch (error) {
      if (mounted && !_ending) setState(() => _error = error.message);
    } catch (error) {
      if (mounted && !_ending) {
        setState(() => _error = 'Không thể kết nối ở bước $_stage: $error');
      }
    }
  }

  Future<void> _toggleMute() async {
    final value = !_muted;
    await _engine?.muteLocalAudioStream(value);
    if (mounted) setState(() => _muted = value);
  }

  Future<void> _toggleSpeaker() async {
    final value = !_speaker;
    if (!kIsWeb) await _engine?.setEnableSpeakerphone(value);
    if (mounted) setState(() => _speaker = value);
  }

  Future<void> _endCall() async {
    _finishCall();
  }

  Future<void> _endUnansweredCall() async {
    _finishCall(message: 'Không có phản hồi sau 30 giây. Đã kết thúc cuộc gọi.');
  }

  Future<void> _endAfterRemoteLeft() async {
    _finishCall(message: '${widget.contactName} đã kết thúc cuộc gọi.');
  }

  void _watchInvite(String id) {
    _inviteSubscription = _service.watchInvite(id).listen(
      _onInviteStatus, onError: (Object _) {},
    );
    // Recheck when a realtime event is missed or the connection reconnects.
    _invitePollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_refreshInviteStatus());
    });
  }

  Future<void> _refreshInviteStatus() async {
    final id = _callId;
    if (id == null || _ending || _checkingInvite) return;
    _checkingInvite = true;
    try {
      final status = await _service.getInviteStatus(id).timeout(const Duration(seconds: 3));
      if (status != null) _onInviteStatus(status);
    } catch (_) {
      // RTC can continue during a transient database connection failure.
    } finally {
      _checkingInvite = false;
    }
  }

  void _onInviteStatus(String status) {
    if (!mounted || _ending) return;
    if (status == 'DA_NHAN') {
      _inviteAccepted = true;
      _unansweredCallTimer?.cancel();
    } else if (status == 'KET_THUC' || status == 'TU_CHOI') {
      _finishCall(notifyServer: false);
    }
  }

  void _finishCall({bool notifyServer = true, String? message}) {
    if (_ending) return;
    _ending = true;
    _unansweredCallTimer?.cancel();
    _durationTimer?.cancel();
    _invitePollTimer?.cancel();
    unawaited(_inviteSubscription?.cancel());
    if (notifyServer) unawaited(_service.endInvite(_callId));
    unawaited(_releaseEngine());
    if (!mounted) return;
    if (message != null) AppNotice.show(context, AppSnackBar(content: Text(message)));
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    if (route?.isCurrent ?? false) {
      navigator.pop();
    } else if (route != null) {
      navigator.removeRoute(route);
    }
  }

  Future<void> _releaseEngine() => _engineCleanup ??= _disposeEngine();

  Future<void> _disposeEngine() async {
    final engine = _engine;
    if (engine == null) return;
    try { await engine.leaveChannel().timeout(const Duration(seconds: 2)); } catch (_) {}
    try { await engine.release().timeout(const Duration(seconds: 2)); } catch (_) {}
  }

  String get _durationText {
    final minutes = _callDuration.inMinutes.toString().padLeft(2, '0');
    final seconds = (_callDuration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  void dispose() {
    final notifyServer = !_ending;
    _ending = true;
    _unansweredCallTimer?.cancel();
    _durationTimer?.cancel();
    _invitePollTimer?.cancel();
    unawaited(_inviteSubscription?.cancel());
    if (notifyServer) unawaited(_service.endInvite(_callId));
    unawaited(_releaseEngine());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const jadeNight = Color(0xFF062823);
    const jadeDeep = Color(0xFF005B4F);
    const jadePrimary = Color(0xFF00796B);
    const jadeBright = Color(0xFF00BFA5);
    const dangerInk = Color(0xFFDC2626);

    final error = _error;
    final initial = widget.contactName.trim().isEmpty
        ? '?'
        : widget.contactName.trim()[0].toUpperCase();
    final orderLabel =
        widget.orderCode != null && widget.orderCode!.trim().isNotEmpty
        ? 'Đơn ${widget.orderCode!.trim()}'
        : 'Đơn #${widget.orderId}';

    return Scaffold(
      backgroundColor: jadeNight,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [jadeDeep, jadeNight, jadeNight],
            stops: [0.0, 0.45, 1.0],
          ),
        ),
        child: Stack(
          children: [
            // Ambient Decorative Jade Rings
            Positioned(
              top: -96,
              right: -80,
              child: IgnorePointer(
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: jadePrimary.withValues(alpha: 0.2),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 64,
              left: -96,
              child: IgnorePointer(
                child: Container(
                  width: 256,
                  height: 256,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: jadeBright.withValues(alpha: 0.1),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    child: Column(
                      children: [
                        // Top Bar
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _topCircleButton(
                              icon: Icons.expand_more_rounded,
                              tooltip: 'Thu gọn',
                              onTap: _endCall,
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: jadeDeep.withValues(alpha: 0.9),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.2),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.lock_rounded,
                                    size: 14,
                                    color: jadeBright,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Cuộc gọi bảo mật',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _topCircleButton(
                              icon: Icons.close_rounded,
                              tooltip: 'Đóng',
                              onTap: _endCall,
                            ),
                          ],
                        ),

                        // Center Caller Spotlight
                        Expanded(
                          child: Center(
                            child: SingleChildScrollView(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: jadeDeep.withValues(alpha: 0.85),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.2,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.local_shipping_outlined,
                                          size: 14,
                                          color: jadeBright,
                                        ),
                                        const SizedBox(width: 7),
                                        Text(
                                          orderLabel,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 28),

                                  // Concentric Avatar Halo
                                  Container(
                                    width: 176,
                                    height: 176,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: jadePrimary.withValues(alpha: 0.1),
                                      border: Border.all(
                                        color: jadeBright.withValues(
                                          alpha: 0.2,
                                        ),
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Container(
                                      width: 144,
                                      height: 144,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: jadePrimary.withValues(
                                          alpha: 0.2,
                                        ),
                                        border: Border.all(
                                          color: jadeBright.withValues(
                                            alpha: 0.35,
                                          ),
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Container(
                                            width: 112,
                                            height: 112,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              gradient: const LinearGradient(
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                                colors: [
                                                  jadeBright,
                                                  jadePrimary,
                                                ],
                                              ),
                                              border: Border.all(
                                                color: jadeNight,
                                                width: 4,
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.35),
                                                  blurRadius: 20,
                                                  offset: const Offset(0, 8),
                                                ),
                                              ],
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              initial,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 40,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            right: 0,
                                            bottom: 0,
                                            child: Container(
                                              width: 32,
                                              height: 32,
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: jadeNight,
                                                  width: 2.5,
                                                ),
                                              ),
                                              child: const Icon(
                                                Icons.person_rounded,
                                                size: 16,
                                                color: jadeDeep,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 24),

                                  Text(
                                    widget.contactName,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Cuộc gọi nội bộ VinExpress',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.75,
                                      ),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 16),

                                  // Status Pill
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: jadeDeep.withValues(alpha: 0.9),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.2,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: error != null
                                                ? dangerInk
                                                : jadeBright,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            error ??
                                                (_connected
                                                    ? 'Đang gọi • $_durationText'
                                                    : _status),
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: error == null
                                                  ? Colors.white
                                                  : const Color(0xFFFFB4AB),
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Subtle Voice Bars
                                  if (error == null) ...[
                                    const SizedBox(height: 22),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        for (final (h, a) in const [
                                          (8.0, 0.6),
                                          (16.0, 0.8),
                                          (24.0, 1.0),
                                          (12.0, 0.75),
                                          (20.0, 1.0),
                                          (10.0, 0.65),
                                        ])
                                          Container(
                                            width: 4,
                                            height: h,
                                            margin: const EdgeInsets.symmetric(
                                              horizontal: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: jadeBright.withValues(
                                                alpha: a,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],

                                  if (error != null) ...[
                                    const SizedBox(height: 18),
                                    FilledButton.icon(
                                      onPressed: () {
                                        setState(() {
                                          _error = null;
                                          _status = 'Đang kết nối…';
                                        });
                                        _start();
                                      },
                                      style: FilledButton.styleFrom(
                                        backgroundColor: Colors.white,
                                        foregroundColor: jadeDeep,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.refresh_rounded,
                                        size: 18,
                                      ),
                                      label: const Text(
                                        'Thử lại',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),

                        // Bottom Call Control Dock
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: jadeDeep.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 24,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _dockControl(
                                      icon: _muted
                                          ? Icons.mic_off_rounded
                                          : Icons.mic_rounded,
                                      label: _muted
                                          ? 'Đã tắt mic'
                                          : 'Tắt micro',
                                      active: _muted,
                                      onTap: _toggleMute,
                                    ),
                                  ),
                                  if (!kIsWeb) ...[
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _dockControl(
                                        icon: _speaker
                                            ? Icons.volume_up_rounded
                                            : Icons.volume_off_rounded,
                                        label: _speaker
                                            ? 'Đang bật loa'
                                            : 'Loa ngoài',
                                        active: _speaker,
                                        onTap: _toggleSpeaker,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed: _endCall,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: dangerInk,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 52),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.call_end_rounded,
                                    size: 20,
                                  ),
                                  label: const Text(
                                    'Kết thúc cuộc gọi',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topCircleButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    const jadeDeep = Color(0xFF005B4F);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: jadeDeep.withValues(alpha: 0.9),
        shape: CircleBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }

  Widget _dockControl({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    const jadeNight = Color(0xFF062823);
    const jadeDeep = Color(0xFF005B4F);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: active ? Colors.white : jadeNight.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
              ),
              child: Icon(
                icon,
                size: 22,
                color: active ? jadeDeep : Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

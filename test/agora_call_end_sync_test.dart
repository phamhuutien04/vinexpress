import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/screens/shared/agora_voice_call_screen.dart';
import 'package:vinexpress/services/agora_call_service.dart';

class _CallService extends AgoraCallService {
  final events = StreamController<String>.broadcast(sync: true);
  String status = 'DANG_GOI';
  String? watchedId;
  int ended = 0;
  bool answering = false;
  Completer<void>? pendingEnd;

  @override
  Future<AgoraCallCredentials> createCredentials(int orderId, {bool notify = true}) async =>
    AgoraCallCredentials(appId: 'test', token: 'test', channel: 'room', uid: 1,
      orderCode: 'VEX123', callId: answering ? null : 'invite-123');

  @override
  Stream<String> watchInvite(String callId) {
    watchedId = callId;
    return events.stream;
  }

  @override
  Future<String?> getInviteStatus(String callId) async => status;

  @override
  Future<void> endInvite(String? callId) async {
    ended++;
    await pendingEnd?.future;
  }
}

class _Engine extends Fake implements RtcEngine {
  int joins = 0;
  int leaves = 0;
  int releases = 0;
  RtcEngineEventHandler? handler;
  @override
  Future<void> initialize(RtcEngineContext context) async {}
  @override
  void registerEventHandler(RtcEngineEventHandler eventHandler) => handler = eventHandler;
  @override
  Future<void> joinChannel({required String token, required String channelId,
    required int uid, required ChannelMediaOptions options}) async {
    joins++;
    handler?.onJoinChannelSuccess?.call(const RtcConnection(channelId: 'room', localUid: 1), 0);
  }
  @override
  Future<void> leaveChannel({LeaveChannelOptions? options}) async { leaves++; }
  @override
  Future<void> release({bool sync = false}) async { releases++; }
}

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<void> open(WidgetTester tester, _CallService service, _Engine engine,
      {bool answering = false}) async {
    service.answering = answering;
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(
      body: TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AgoraVoiceCallScreen(orderId: 1, contactName: 'Người nhận',
          notifyContact: !answering, callId: answering ? 'invite-123' : null,
          callService: service, engineFactory: () => engine))), child: const Text('Trang đơn hàng')),
    ))));
    await tester.tap(find.text('Trang đơn hàng'));
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
  }

  for (final terminal in ['KET_THUC', 'TU_CHOI']) {
    for (final answering in [false, true]) {
      testWidgets('$terminal closes ${answering ? 'receiver' : 'caller'} once', (tester) async {
        final service = _CallService();
        final engine = _Engine();
        addTearDown(service.events.close);
        await open(tester, service, engine, answering: answering);
        expect(engine.joins, 1);
        expect(service.watchedId, 'invite-123');
        service.events.add('DA_NHAN');
        await tester.pump();
        expect(find.byType(AgoraVoiceCallScreen), findsOneWidget);
        service.events.add(terminal);
        service.events.add(terminal);
        await tester.pumpAndSettle();
        expect(find.byType(AgoraVoiceCallScreen), findsNothing);
        expect(find.text('Trang đơn hàng'), findsOneWidget);
        expect(engine.leaves, 1);
        expect(engine.releases, 1);
        expect(service.ended, 0, reason: 'Remote closure does not echo another end request');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('poll catches a missed realtime end event', (tester) async {
    final service = _CallService();
    final engine = _Engine();
    addTearDown(service.events.close);
    await open(tester, service, engine);
    service.status = 'KET_THUC';
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(AgoraVoiceCallScreen), findsNothing);
    expect(engine.releases, 1);
  });

  testWidgets('rejected before RTC initialization never joins channel', (tester) async {
    final service = _CallService()..status = 'KET_THUC';
    final engine = _Engine();
    addTearDown(service.events.close);
    await open(tester, service, engine);
    expect(find.byType(AgoraVoiceCallScreen), findsNothing);
    expect(engine.joins, 0);
  });

  testWidgets('local hangup exits without waiting for server response', (tester) async {
    final service = _CallService()..pendingEnd = Completer<void>();
    final engine = _Engine();
    addTearDown(service.events.close);
    await open(tester, service, engine);
    await tester.tap(find.byIcon(Icons.call_end_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(AgoraVoiceCallScreen), findsNothing);
    expect(find.text('Trang đơn hàng'), findsOneWidget);
    expect(service.ended, 1);
    expect(engine.releases, 1);
    service.pendingEnd!.complete();
    await tester.pump();
  });
}

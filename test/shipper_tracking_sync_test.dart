import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinexpress/services/shipper_service.dart';
import 'package:vinexpress/services/shipper_tracking_sync.dart';

class _Service extends ShipperService {
  bool failLive = false, failHistory = false;
  Completer<void>? hold;
  final records = <double>[];
  final sources = <String>[];
  @override
  Future<void> updateTrackingLocation({
    required double latitude,
    required double longitude,
    double? accuracyMeters,
  }) async {
    if (failLive) {
      throw const ShipperServiceException('Legacy location RPC failed');
    }
    if (hold != null) await hold!.future;
  }

  @override
  Future<void> recordMovement({
    required int orderId,
    required double latitude,
    required double longitude,
    double? accuracyMeters,
    required String source,
  }) async {
    records.add(latitude);
    sources.add(source);
    if (failHistory) throw const ShipperServiceException('Chưa có SQL 30');
  }
}

ShipperTrackingSample _point(double latitude) => ShipperTrackingSample(
  orderId: 9,
  latitude: latitude,
  longitude: 106,
  source: 'GIA_LAP',
);
void main() {
  test('legacy live location error cannot stop history insertion', () async {
    final service = _Service()..failLive = true;
    final results = <String?>[];
    final sync = ShipperTrackingSync(
      service: service,
      onHistoryResult: results.add,
    );
    await sync.submit(_point(10));
    expect(service.records, [10]);
    expect(service.sources, ['GIA_LAP']);
    expect(results, [null]);
  });
  test(
    'arrival sample queues behind in-flight sample instead of being dropped',
    () async {
      final service = _Service()..hold = Completer<void>();
      final sync = ShipperTrackingSync(
        service: service,
        onHistoryResult: (_) {},
      );
      final first = sync.submit(_point(10));
      await sync.submit(_point(11));
      await sync.submit(_point(12));
      expect(service.records, [10]);
      service.hold!.complete();
      await first;
      expect(service.records, [10, 12]);
    },
  );
  test(
    'history errors are visible and an explicit retry can recover',
    () async {
      final service = _Service()..failHistory = true;
      final results = <String?>[];
      final sync = ShipperTrackingSync(
        service: service,
        onHistoryResult: results.add,
      );
      await sync.submit(_point(10));
      expect(results.last, contains('SQL 30'));
      service.failHistory = false;
      await sync.submit(_point(10));
      expect(results.last, isNull);
    },
  );
  test(
    'disposed screen does not receive late status or record pending sample',
    () async {
      final service = _Service()..hold = Completer<void>();
      final results = <String?>[];
      final sync = ShipperTrackingSync(
        service: service,
        onHistoryResult: results.add,
      );
      final first = sync.submit(_point(10));
      sync.dispose();
      await sync.submit(_point(11));
      service.hold!.complete();
      await first;
      expect(service.records, [10]);
      expect(results, isEmpty);
    },
  );
}

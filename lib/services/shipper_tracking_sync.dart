import 'shipper_service.dart';

class ShipperTrackingSample {
  const ShipperTrackingSample({
    required this.orderId,
    required this.latitude,
    required this.longitude,
    required this.source,
    this.accuracyMeters,
  });
  final int orderId;
  final double latitude, longitude;
  final double? accuracyMeters;
  final String source;
}

/// A small in-memory latest-sample buffer, not a persistent offline queue.
/// A failed legacy live-location RPC must never prevent the history RPC.
class ShipperTrackingSync {
  ShipperTrackingSync({required this.service, required this.onHistoryResult});
  final ShipperService service;
  final void Function(String? error) onHistoryResult;
  ShipperTrackingSample? _pending;
  bool _busy = false, _disposed = false;

  Future<void> submit(ShipperTrackingSample sample) async {
    if (_disposed) return;
    _pending = sample;
    if (_busy) return;
    _busy = true;
    try {
      while (_pending != null && !_disposed) {
        final current = _pending!;
        _pending = null;
        // Launch both independently: no dependency on an older RPC signature.
        await Future.wait([_live(current), _history(current)]);
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _live(ShipperTrackingSample sample) async {
    try {
      await service
          .updateTrackingLocation(
            latitude: sample.latitude,
            longitude: sample.longitude,
            accuracyMeters: sample.accuracyMeters,
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      /* Live map failures do not cancel movement recording. */
    }
  }

  Future<void> _history(ShipperTrackingSample sample) async {
    String? error;
    try {
      await service
          .recordMovement(
            orderId: sample.orderId,
            latitude: sample.latitude,
            longitude: sample.longitude,
            accuracyMeters: sample.accuracyMeters,
            source: sample.source,
          )
          .timeout(const Duration(seconds: 10));
    } on ShipperServiceException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Chưa lưu được hành trình. Kiểm tra mạng và bấm Thử lưu lại.';
    }
    if (!_disposed) onHistoryResult(error);
  }

  void dispose() {
    _disposed = true;
    _pending = null;
  }
}

String? movementPhase(Object? state) => switch (state) {
  'CHO_LAY_HANG' => 'Lấy hàng',
  'DA_LAY_HANG' ||
  'GIAO_CHO_SHIPPER' ||
  'DANG_GIAO_HANG' ||
  'DANG_GIAO' => 'Giao hàng',
  'GIAO_HANG_THAT_BAI' ||
  'GIAO_THAT_BAI' ||
  'DANG_HOAN_HANG' ||
  'HOAN_HANG' ||
  'DA_HOAN_HANG' => 'Hoàn hàng',
  _ => null,
};

bool movementHasCoordinates(Map<String, dynamic> p) {
  final lat = p['vi_do'], lon = p['kinh_do'];
  return lat is num &&
      lon is num &&
      lat.isFinite &&
      lon.isFinite &&
      lat.abs() <= 90 &&
      lon.abs() <= 180;
}

bool movementCanInterpolate(Map<String, dynamic> a, Map<String, dynamic> b) {
  final start = DateTime.tryParse('${a['thoi_gian']}'),
      end = DateTime.tryParse('${b['thoi_gian']}');
  return movementHasCoordinates(a) &&
      movementHasCoordinates(b) &&
      a['nguon'] == b['nguon'] &&
      a['trang_thai_don'] == b['trang_thai_don'] &&
      start != null &&
      end != null &&
      !end.difference(start).isNegative &&
      end.difference(start) <= const Duration(minutes: 5);
}

/// Visual interpolation only; never persisted as a GPS measurement.
Map<String, dynamic> movementReplayPoint(
  List<Map<String, dynamic>> points,
  double progress,
) {
  final bounded = progress.clamp(0, points.length - 1).toDouble();
  final index = bounded.floor();
  final a = points[index];
  if (index >= points.length - 1 ||
      !movementCanInterpolate(a, points[index + 1])) {
    return a;
  }
  final b = points[index + 1], fraction = bounded - index;
  return {
    ...a,
    'vi_do':
        (a['vi_do'] as num) +
        ((b['vi_do'] as num) - (a['vi_do'] as num)) * fraction,
    'kinh_do':
        (a['kinh_do'] as num) +
        ((b['kinh_do'] as num) - (a['kinh_do'] as num)) * fraction,
  };
}

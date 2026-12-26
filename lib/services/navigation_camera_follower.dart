import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Keeps travel direction at the top of the map, smoothing turns across north.
class NavigationCameraFollower {
  double? _rotation;

  void follow(MapController controller, LatLng current, LatLng ahead) {
    if (const Distance().as(LengthUnit.Meter, current, ahead) < 1) {
      controller.move(current, 17);
      return;
    }
    final lat1 = current.latitude * math.pi / 180;
    final lat2 = ahead.latitude * math.pi / 180;
    final delta = (ahead.longitude - current.longitude) * math.pi / 180;
    final bearing = math.atan2(
      math.sin(delta) * math.cos(lat2),
      math.cos(lat1) * math.sin(lat2) -
          math.sin(lat1) * math.cos(lat2) * math.cos(delta),
    ) * 180 / math.pi;
    final target = -bearing;
    final old = _rotation;
    _rotation = old == null
        ? target
        : old + ((target - old + 540) % 360 - 180) * .4;
    controller.moveAndRotate(current, 17, _rotation!);
  }

  void reset() => _rotation = null;
}

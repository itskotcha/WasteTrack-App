import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const double _earthRadiusM = 6371000.0;

double _rad(double deg) => deg * math.pi / 180.0;

/// ระยะทางเส้นตรงระหว่างสองพิกัด (เมตร) ด้วย Haversine Formula
double distanceM(LatLng a, LatLng b) {
  final dLat = _rad(b.latitude - a.latitude);
  final dLng = _rad(b.longitude - a.longitude);
  final s1 = math.sin(dLat / 2);
  final s2 = math.sin(dLng / 2);
  final h = s1 * s1 +
      math.cos(_rad(a.latitude)) * math.cos(_rad(b.latitude)) * s2 * s2;
  return 2 * _earthRadiusM * math.asin(math.sqrt(h));
}

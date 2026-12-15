import 'package:latlong2/latlong.dart';

import 'geo.dart';
import 'models.dart';

/// แนะนำลำดับจุดที่เหลือด้วย Clarke-Wright Savings Algorithm (รถ 1 คัน)
/// แล้วปรับปรุงต่อด้วย 2-opt แบบเส้นทางเปิด
/// จุดเริ่มต้น (depot) = ตำแหน่งปัจจุบันของรถ
///
/// ระยะทาง:
/// - ถ้าส่ง [matrix] มา (ระยะตามถนนจาก OSRM; แถว/คอลัมน์ 0 = depot, i+1 = nodes[i])
///   จะใช้ระยะตามถนนจริง
/// - ถ้าไม่มี (ออฟไลน์/จุดเกิน 100) ใช้ระยะเส้นตรง (Haversine) แทน
///
/// เรียกใหม่ทุกครั้งที่สถานะจุดเปลี่ยน พนักงานจะเก็บตามหรือไม่ก็ได้
/// ถ้าเปลี่ยนเส้นทาง ระบบจะคำนวณจากตำแหน่งใหม่ไปเรื่อย ๆ
List<BinPoint> clarkeWright(LatLng depot, List<BinPoint> nodes,
    {List<List<double>>? matrix}) {
  final n = nodes.length;
  final m = (matrix != null && matrix.length == n + 1) ? matrix : null;

  LatLng posOf(int i) => i < 0 ? depot : nodes[i].pos;
  // ระยะจาก a ไป b (-1 = depot) ถ้าถนนหาไม่เจอใช้เส้นตรงแทน
  double dist(int a, int b) {
    if (m != null) {
      final v = m[a + 1][b + 1];
      if (v.isFinite) return v;
    }
    return distanceM(posOf(a), posOf(b));
  }

  if (n <= 2) {
    final idx = List<int>.generate(n, (i) => i)
      ..sort((a, b) => dist(-1, a).compareTo(dist(-1, b)));
    return [for (final k in idx) nodes[k]];
  }

  // ระยะสมมาตร (ถนนวันเวย์ทำให้ไป-กลับไม่เท่ากัน ใช้ค่าเฉลี่ยในการคิด savings)
  double d0(int i) => (dist(-1, i) + dist(i, -1)) / 2;
  double d(int i, int j) => (dist(i, j) + dist(j, i)) / 2;

  // savings s(i,j) = d(0,i) + d(0,j) - d(i,j)
  final savings = <({int i, int j, double s})>[];
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      savings.add((i: i, j: j, s: d0(i) + d0(j) - d(i, j)));
    }
  }
  savings.sort((a, b) => b.s.compareTo(a.s));

  // เริ่มจากแต่ละจุดเป็นเส้นทางของตัวเอง
  final routes = <int, List<int>>{for (var i = 0; i < n; i++) i: [i]};
  final routeOf = List<int>.generate(n, (i) => i);

  for (final sv in savings) {
    final ri = routeOf[sv.i];
    final rj = routeOf[sv.j];
    if (ri == rj) continue;
    var a = routes[ri]!;
    var b = routes[rj]!;
    // รวมได้เฉพาะเมื่อ i และ j อยู่ปลายเส้นทาง
    final iAtEnd = a.first == sv.i || a.last == sv.i;
    final jAtEnd = b.first == sv.j || b.last == sv.j;
    if (!iAtEnd || !jAtEnd) continue;
    if (a.first == sv.i) a = a.reversed.toList(); // ให้ a จบที่ i
    if (b.last == sv.j) b = b.reversed.toList(); // ให้ b เริ่มที่ j
    final merged = [...a, ...b];
    routes[ri] = merged;
    routes.remove(rj);
    for (final k in b) {
      routeOf[k] = ri;
    }
  }

  var order = <int>[];
  for (final r in routes.values) {
    order.addAll(r);
  }
  // เริ่มจากปลายที่ใกล้รถมากกว่า
  if (dist(-1, order.last) < dist(-1, order.first)) {
    order = order.reversed.toList();
  }
  order = _twoOptIdx(order, dist);
  return [for (final k in order) nodes[k]];
}

/// ปรับปรุงเส้นทางแบบเปิด (รถไม่ต้องวนกลับจุดเริ่ม) ด้วย 2-opt
/// Clarke-Wright คิดแบบเส้นทางปิด จึงอาจให้ลำดับที่ย้อนไปมาเมื่อรถไม่ต้องกลับจุดเริ่ม
List<BinPoint> twoOptOpen(LatLng depot, List<BinPoint> route) {
  LatLng posOf(int i) => i < 0 ? depot : route[i].pos;
  final order = _twoOptIdx(List<int>.generate(route.length, (i) => i),
      (a, b) => distanceM(posOf(a), posOf(b)));
  return [for (final k in order) route[k]];
}

/// 2-opt บนลำดับ index; dist(a, b) โดย -1 = depot
/// ใช้ระยะสมมาตร (เฉลี่ยไป-กลับ) เพื่อคิดผลต่างได้ทันที O(1) ต่อการลอง
/// จุดเยอะ (Day1 = 206 จุด) จะได้ไม่ค้างหน้าจอ
List<int> _twoOptIdx(List<int> start, double Function(int, int) dist) {
  final r = [...start];
  final n = r.length;
  if (n < 3) return r;
  double d(int a, int b) => (dist(a, b) + dist(b, a)) / 2;
  int at(int i) => i < 0 ? -1 : r[i];
  var improved = true;
  var guard = 0;
  while (improved && guard < 50) {
    improved = false;
    guard++;
    for (var i = 0; i < n - 1; i++) {
      for (var k = i + 1; k < n; k++) {
        final prev = at(i - 1);
        final hasNext = k < n - 1;
        final before =
            d(prev, r[i]) + (hasNext ? d(r[k], r[k + 1]) : 0);
        final after =
            d(prev, r[k]) + (hasNext ? d(r[i], r[k + 1]) : 0);
        if (after < before - 0.01) {
          final seg = r.sublist(i, k + 1).reversed.toList();
          r.replaceRange(i, k + 1, seg);
          improved = true;
        }
      }
    }
  }
  return r;
}

/// ระยะทางรวมของเส้นทาง (เมตร) ใช้เปรียบเทียบกับเส้นทางเดิม (K-05)
double routeLengthM(LatLng start, List<BinPoint> route) {
  var total = 0.0;
  var prev = start;
  for (final p in route) {
    total += distanceM(prev, p.pos);
    prev = p.pos;
  }
  return total;
}

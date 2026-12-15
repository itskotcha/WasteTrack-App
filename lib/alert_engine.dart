import 'package:latlong2/latlong.dart';

import 'geo.dart';
import 'models.dart';

/// เลือกว่าจะแจ้งเตือน "จุดไหน" เมื่อมีหลายจุดอยู่ในรัศมี
///
/// กติกา (ตามที่คุยกับอาจารย์ที่ปรึกษา):
/// 1. แจ้งทีละจุดเท่านั้น จุดสองฝั่งถนนจะไม่เด้งพร้อมกัน
/// 2. ให้ความสำคัญกับจุดถัดไป [window] จุดตามลำดับ (เช่น 4, 5, 6)
///    แต่ไม่บังคับให้เรียงเป๊ะ
/// 3. ถ้าพนักงานข้ามไปเก็บจุดอื่นก่อน (เช่น 1-2-3 แล้วไป 6-7)
///    ระบบยังแจ้งจุด 6, 7 ได้ และเมื่อยืนยันแล้วจะตัด 6, 7 ออกจากรายการรอเก็บ
///    พอกลับไปจุด 5 ก็จะแจ้งจุด 5 โดยไม่แจ้ง 6, 7 ซ้ำ
/// 4. สถานะเปลี่ยนเมื่อพนักงานกดยืนยันเท่านั้น (K-04)
class AlertEngine {
  double radius;
  int window;
  double groupRadius;

  /// จุดที่พนักงานกด "ไม่ใช่จุดนี้" จะไม่ถูกแจ้งซ้ำจนกว่าจะออกห่างจากจุดนั้น
  final Set<String> _dismissed = {};

  AlertEngine({this.radius = 20, this.window = 3, this.groupRadius = 8});

  void dismiss(String id) => _dismissed.add(id);

  void reset() => _dismissed.clear();

  /// ลำดับของจุดแรกที่ยังรอเก็บ (จุดที่ "ควร" เก็บต่อไป)
  static int? expectedSeq(List<BinPoint> points) {
    int? best;
    for (final p in points) {
      if (p.status == BinStatus.pending && (best == null || p.seq < best)) {
        best = p.seq;
      }
    }
    return best;
  }

  /// คืนจุดที่ควรแจ้งเตือน ณ ตำแหน่ง [here] หรือ null ถ้าไม่มี
  BinPoint? pick(List<BinPoint> points, LatLng here) {
    // ลืมการกด "ไม่ใช่จุดนี้" เมื่อออกห่างจากจุดนั้นเกิน 1.5 เท่าของรัศมี
    _dismissed.removeWhere((id) {
      for (final p in points) {
        if (p.id == id) return distanceM(here, p.pos) > radius * 1.5;
      }
      return true;
    });

    final expected = expectedSeq(points);
    if (expected == null) return null;

    final inRange = <BinPoint>[
      for (final p in points)
        if (p.status == BinStatus.pending &&
            !_dismissed.contains(p.id) &&
            distanceM(here, p.pos) <= radius)
          p,
    ];
    if (inRange.isEmpty) return null;

    // จุดที่อยู่ในช่วงลำดับถัดไปมาก่อน ถ้าไม่มีก็ยอมให้ข้ามลำดับได้
    final inWindow = <BinPoint>[
      for (final p in inRange)
        if (p.seq < expected + window) p,
    ];
    final pool = inWindow.isNotEmpty ? inWindow : inRange;
    pool.sort((a, b) => a.seq.compareTo(b.seq));
    return pool.first;
  }

  /// จุดที่อยู่ติดกันมาก (ห่างไม่เกิน [groupRadius]) และลำดับใกล้กัน
  /// ใช้สำหรับปุ่ม "เก็บแล้วทั้งกลุ่ม"
  List<BinPoint> groupOf(List<BinPoint> points, BinPoint center) {
    if (groupRadius <= 0) return [];
    final g = <BinPoint>[
      for (final p in points)
        if (p.id != center.id &&
            p.status == BinStatus.pending &&
            (p.seq - center.seq).abs() <= window &&
            distanceM(center.pos, p.pos) <= groupRadius)
          p,
    ];
    g.sort((a, b) => a.seq.compareTo(b.seq));
    return g;
  }
}

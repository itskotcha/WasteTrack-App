import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:wastetrack_proto/alert_engine.dart';
import 'package:wastetrack_proto/geo.dart';
import 'package:wastetrack_proto/models.dart';
import 'package:wastetrack_proto/route_planner.dart';

// 1 เมตรตามแนวเหนือ-ใต้ ~ 0.000009 องศา
const double m = 0.000009;
const LatLng origin = LatLng(19.8400, 99.2100);

BinPoint bin(int seq, double northM, double eastM) => BinPoint(
      id: 'b$seq',
      name: 'P$seq',
      seq: seq,
      lat: origin.latitude + northM * m,
      lng: origin.longitude + eastM * m,
    );

LatLng at(double northM, double eastM) =>
    LatLng(origin.latitude + northM * m, origin.longitude + eastM * m);

void main() {
  test('Haversine: 100 เมตรตามแนวเหนือใต้', () {
    expect(distanceM(at(0, 0), at(100, 0)), closeTo(100, 1.5));
  });

  test('ถังสองฝั่งถนนในรัศมีเดียวกัน แจ้งเตือนจุดตามลำดับก่อน จุดเดียว', () {
    // ซอยแคบ: จุด 1 ฝั่งซ้าย จุด 9 ฝั่งขวา ห่างกัน 6 เมตร (ขาเข้า/ขาออก)
    final pts = [bin(1, 0, 0), bin(9, 0, 6)];
    final e = AlertEngine(radius: 20, window: 3);
    expect(e.pick(pts, at(0, 3))!.seq, 1);
    pts[0].status = BinStatus.collected;
    // ตอนขาออก จุด 1 เก็บแล้ว จึงแจ้งจุด 9
    expect(e.pick(pts, at(0, 3))!.seq, 9);
  });

  test('ข้ามลำดับ 1-2-3 แล้วไป 6-7 แล้วกลับมา 5 (กรณีที่อาจารย์ยกมา)', () {
    // จุดเรียงตามถนน ห่างกันจุดละ 50 เมตร
    final pts = [for (var i = 1; i <= 8; i++) bin(i, i * 50.0, 0)];
    final e = AlertEngine(radius: 20, window: 3);
    for (final s in [1, 2, 3]) {
      final p = e.pick(pts, at(s * 50.0, 0))!;
      expect(p.seq, s);
      p.status = BinStatus.collected;
    }
    // ไปจุด 6 ก่อน: ยังแจ้งได้แม้อยู่นอกช่วงลำดับถัดไป
    final p6 = e.pick(pts, at(300, 0))!;
    expect(p6.seq, 6);
    p6.status = BinStatus.collected;
    final p7 = e.pick(pts, at(350, 0))!;
    expect(p7.seq, 7);
    p7.status = BinStatus.collected;
    // กลับมาที่จุด 5: แจ้งจุด 5 และ 6, 7 ไม่อยู่ในรายการรอเก็บแล้ว
    expect(e.pick(pts, at(250, 0))!.seq, 5);
    expect(AlertEngine.expectedSeq(pts), 4);
    // ผ่านจุด 6 อีกครั้งไม่แจ้งซ้ำ
    expect(e.pick(pts, at(300, 0)), isNull);
  });

  test('กด "ไม่ใช่จุดนี้" แล้วแจ้งจุดถัดไปในรัศมีแทน และไม่แจ้งซ้ำจนกว่าจะออกห่าง', () {
    final pts = [bin(1, 0, 0), bin(2, 0, 10)];
    final e = AlertEngine(radius: 20, window: 3);
    expect(e.pick(pts, at(0, 5))!.seq, 1);
    e.dismiss('b1');
    expect(e.pick(pts, at(0, 5))!.seq, 2);
    // ออกห่าง 100 เมตรแล้วกลับมา จุด 1 แจ้งได้อีก
    expect(e.pick(pts, at(100, 0)), isNull);
    expect(e.pick(pts, at(0, 5))!.seq, 1);
  });

  test('จุดที่ห่างกันไม่กี่เมตรยืนยันเป็นกลุ่มได้', () {
    final pts = [bin(1, 0, 0), bin(2, 0, 3), bin(3, 0, 60)];
    final e = AlertEngine(radius: 20, window: 3, groupRadius: 8);
    final p = e.pick(pts, at(0, 1))!;
    expect(e.groupOf(pts, p).map((b) => b.seq), [2]);
  });

  test('Clarke-Wright: จุดบนเส้นตรงได้ลำดับตามเส้นจากตำแหน่งรถ', () {
    final pts = [bin(3, 300, 0), bin(1, 100, 0), bin(4, 400, 0), bin(2, 200, 0)];
    final route = clarkeWright(at(0, 0), pts);
    expect(route.map((b) => b.seq), [1, 2, 3, 4]);
    expect(routeLengthM(at(0, 0), route), closeTo(400, 5));
  });

  test('Clarke-Wright: ใช้ทุกจุดครบและไม่ซ้ำ', () {
    final pts = [
      for (var i = 1; i <= 12; i++) bin(i, (i * 37 % 11) * 40.0, (i * 53 % 7) * 40.0)
    ];
    final route = clarkeWright(at(0, 0), pts);
    expect(route.length, 12);
    expect(route.map((b) => b.id).toSet().length, 12);
  });

  test('Clarke-Wright: ใช้ระยะตามถนน (matrix) แทนเส้นตรงเมื่อมี', () {
    // a ใกล้ที่สุดแบบเส้นตรง แต่ทางถนนต้องอ้อม (เช่น ข้ามคลองไม่ได้)
    final a = bin(1, 90, 0), b = bin(2, 0, 100), c = bin(3, 0, 200);
    const m = [
      [0.0, 1000.0, 100.0, 200.0],
      [1000.0, 0.0, 150.0, 250.0],
      [100.0, 150.0, 0.0, 100.0],
      [200.0, 250.0, 100.0, 0.0],
    ];
    final route = clarkeWright(at(0, 0), [a, b, c], matrix: m);
    expect(route.map((x) => x.seq), [2, 3, 1]);
  });
}

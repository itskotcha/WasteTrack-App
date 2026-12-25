import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/data/complaint_repository.dart';
import 'package:wastetrack_app/data/truck_repository.dart';

import 'test_helpers.dart';

const _paired = {'role': 'truck', 'truck_vehicle_id': 'v1', 'truck_plate': '82-1234'};

Future<void> _tapKey(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

FakeTruckRepository _truckWithJob() => FakeTruckRepository()
  ..repairs = [
    const RepairJob(
      id: 'c1',
      caseNo: 127,
      type: ComplaintType.litter,
      detail: 'ถุงขยะกองหน้าวัด',
      villageNo: '6',
      siteAddress: 'หน้าวัดแม่คะ',
      nearBin: 'D2-003',
      lat: 18.411,
      lng: 99.411,
      route: 'Day2',
      note: 'เก็บกองหน้าวัดแล้วถ่ายรูปยืนยัน',
      photoCount: 2,
    ),
  ];

void main() {
  testWidgets('M11/M12: เห็นงานแก้ไขปัญหา ถ่ายรูปหลังแก้ไข แล้วปิดเรื่อง', (tester) async {
    final truck = _truckWithJob();
    await pumpWasteTrack(tester, prefs: _paired, truck: truck, photos: true);
    await _tapKey(tester, const Key('ready-go'));
    expect(find.text('งานแก้ไขปัญหา 1 งาน'), findsOneWidget);

    await _tapKey(tester, const Key('repairs-card'));
    expect(find.text('รถ 82-1234 · ได้รับมอบหมาย 1 งาน'), findsOneWidget);
    expect(find.text('ขยะตกค้าง'), findsOneWidget);
    expect(find.text('หมู่ 6 · หน้าวัดแม่คะ · ใกล้ D2-003 · เรื่อง #0127'), findsOneWidget);
    expect(find.text('หัวหน้างาน: เก็บกองหน้าวัดแล้วถ่ายรูปยืนยัน'), findsOneWidget);

    await _tapKey(tester, const ValueKey('repair-report-127'));
    expect(find.text('ผู้แจ้งแนบรูปไว้ 2 รูป (หัวหน้างานดูได้ในหน้ารายละเอียดเรื่อง)'), findsOneWidget);
    // ยังไม่มีรูป → กดไม่ได้
    await _tapKey(tester, const Key('resolve-submit'));
    expect(truck.resolved, isEmpty);

    await _tapKey(tester, const Key('take-photo'));
    await tester.enterText(find.byKey(const Key('resolve-note')), 'เก็บแล้ว 6 ถุง');
    await _tapKey(tester, const Key('resolve-submit'));
    expect(truck.resolved.single, ('c1', 'เก็บแล้ว 6 ถุง', 1));
    expect(find.text('ไม่มีงานค้าง'), findsOneWidget);
  });

  testWidgets('M12: ไม่มีสัญญาณ ส่งไม่ได้ แจ้งให้ลองใหม่', (tester) async {
    final truck = _truckWithJob()..syncOffline = true;
    await pumpWasteTrack(tester, prefs: _paired, truck: truck, photos: true);
    await _tapKey(tester, const Key('ready-go'));
    await _tapKey(tester, const Key('repairs-card'));
    await _tapKey(tester, const ValueKey('repair-report-127'));
    await _tapKey(tester, const Key('take-photo'));
    await _tapKey(tester, const Key('resolve-submit'));
    expect(find.textContaining('ต้องมีสัญญาณเพื่อส่งรูป'), findsOneWidget);
    expect(find.text('รายงานผล'), findsOneWidget);
  });

  testWidgets('M4: งานแก้ไขปัญหาเป็นหมุดบนแผนที่ แตะเพื่อรายงานผล', (tester) async {
    final truck = _truckWithJob();
    await pumpWasteTrack(tester, prefs: _paired, truck: truck, photos: true);
    await _tapKey(tester, const Key('ready-go'));
    await _tapKey(tester, const Key('start-round'));
    await _tapKey(tester, const ValueKey('repair-pin-127'));
    expect(find.text('รายงานผล'), findsOneWidget);
    await _tapKey(tester, const Key('take-photo'));
    await _tapKey(tester, const Key('resolve-submit'));
    expect(truck.resolved, hasLength(1));
    expect(find.byKey(const ValueKey('repair-pin-127')), findsNothing);
  });

  testWidgets('M3: ไม่มีงานก็ยังเห็นการ์ด และเข้า M11 ได้', (tester) async {
    await pumpWasteTrack(tester, prefs: _paired, truck: FakeTruckRepository());
    await _tapKey(tester, const Key('ready-go'));
    expect(find.text('งานแก้ไขปัญหา · ไม่มีงานค้าง'), findsOneWidget);
    await _tapKey(tester, const Key('repairs-card'));
    expect(find.text('ไม่มีงานค้าง'), findsOneWidget);
  });
}

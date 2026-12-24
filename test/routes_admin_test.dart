import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:wastetrack_app/app.dart';
import 'package:wastetrack_app/data/route_admin_repository.dart';

import 'test_helpers.dart';

Future<void> _openDay2(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await pumpWasteTrack(tester);
  await tester.tap(find.text('เจ้าหน้าที่'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('email-field')), 'admin@test');
  await tester.enterText(find.byKey(const Key('password-field')), 'pass1234');
  await tester.tap(find.byKey(const Key('login-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('nav-2')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('route-card-Day2')));
  await tester.pumpAndSettle();
}

FakeRouteAdminRepository get _repo => AppServices.instance.routeAdmin as FakeRouteAdminRepository;

void main() {
  test('รหัสจุดถัดไปและลำดับตามจุดใกล้สุด', () {
    const bins = [
      BinRecord(id: 'a', code: 'MK-02-001', seq: 1, position: LatLng(19.800, 99.2)),
      BinRecord(id: 'c', code: 'MK-02-003', seq: 2, position: LatLng(19.803, 99.2)),
      BinRecord(id: 'b', code: 'MK-02-002', seq: 3, position: LatLng(19.801, 99.2)),
    ];
    expect(suggestNextCode(bins), 'MK-02-004');
    expect(suggestNearestOrder(bins).map((b) => b.id).toList(), ['a', 'b', 'c']);
  });

  testWidgets('S6: รายการเส้นทาง แสดงสถานะยืนยันหมู่สำหรับผู้ดูแลระบบ', (tester) async {
    await _openDay2(tester);
    await tester.tap(find.byTooltip('กลับ'));
    await tester.pumpAndSettle();
    expect(find.text('3 เส้นทาง · ต.แม่คะ'), findsOneWidget);
    expect(find.text('ยืนยันหมู่ 1/4'), findsOneWidget);
    expect(find.text('ทดลอง'), findsOneWidget);
  });

  testWidgets('S7: เสนอลำดับอัตโนมัติแล้วบันทึก', (tester) async {
    await _openDay2(tester);
    expect(find.text('แก้ไข · Day2'), findsOneWidget);
    expect(find.text('หมู่ 6 (คาดไว้)'), findsNWidgets(2));
    expect(find.text('ไม่มีถัง · ปิดใช้งาน'), findsOneWidget);

    await tester.tap(find.byKey(const Key('suggest-order')));
    await tester.pumpAndSettle();
    expect(find.textContaining('ยังไม่บันทึก'), findsOneWidget);
    await tester.tap(find.byKey(const Key('save-order')));
    await tester.pumpAndSettle();
    expect(_repo.calls, ['reorder Day2 b1,b2,b4,b3']);
  });

  testWidgets('S19: ยืนยันหมู่ที่คาดไว้และแก้ชื่อจุด', (tester) async {
    await _openDay2(tester);
    await tester.tap(find.byKey(const ValueKey('bin-MK-02-003')));
    await tester.pumpAndSettle();
    expect(find.text('แก้ไขจุด MK-02-003'), findsOneWidget);
    expect(find.text('คาดไว้ ตรวจแล้วกดบันทึก'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('note-field')), 'หน้าวัด');
    await tester.tap(find.byKey(const Key('save-bin')));
    await tester.pumpAndSettle();
    expect(_repo.calls, ['save b3 Day2 MK-02-003 moo=6 note=หน้าวัด after=null']);
  });

  testWidgets('S13: เพิ่มจุดใหม่ต่อท้ายพร้อมรหัสที่เสนอ', (tester) async {
    await _openDay2(tester);
    await tester.tap(find.byKey(const Key('add-bin')));
    await tester.pumpAndSettle();
    expect(find.text('เพิ่มจุดถังขยะ'), findsOneWidget);
    await tester.tap(find.byKey(const Key('save-bin')));
    await tester.pumpAndSettle();
    expect(_repo.calls, ['save new Day2 MK-02-005 moo=null note=null after=4']);
  });

  testWidgets('S14: ลบจุดต้องเลือกเหตุผล', (tester) async {
    await _openDay2(tester);
    await tester.tap(find.byKey(const ValueKey('bin-MK-02-001')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-bin')));
    await tester.pumpAndSettle();
    expect(find.text('ลบจุด MK-02-001 ออกถาวร?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-delete'))); // ยังไม่เลือกเหตุผล = กดไม่ได้
    await tester.pumpAndSettle();
    expect(_repo.calls, isEmpty);
    await tester.tap(find.byKey(const ValueKey('delete-reason-ปักซ้ำ')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();
    expect(_repo.calls, ['delete b1 ปักซ้ำ']);
  });

  testWidgets('S15: ประวัติจุด', (tester) async {
    await _openDay2(tester);
    await tester.tap(find.byKey(const ValueKey('bin-MK-02-001')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('open-history')));
    await tester.tap(find.byKey(const Key('open-history')));
    await tester.pumpAndSettle();
    expect(find.text('ย้ายหมุด 14 ม.'), findsOneWidget);
    expect(find.text('โดย หัวหน้าฝ่าย (ทดสอบ)'), findsOneWidget);
  });

  testWidgets('S19: แก้พิกัดด้วยตัวเลข และวางพิกัดคู่จาก Google Maps', (tester) async {
    await _openDay2(tester);
    await tester.tap(find.byKey(const ValueKey('bin-MK-02-001')));
    await tester.pumpAndSettle();
    expect(find.text('19.800000'), findsOneWidget);
    expect(find.text('99.200000'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('lat-field')), '19.8x');
    await tester.pump();
    await tester.enterText(find.byKey(const Key('lat-field')), '');
    await tester.pump();
    expect(find.textContaining('พิกัดไม่ถูกต้อง'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('lat-field')), '19.846600, 99.211700');
    await tester.pump();
    expect(find.textContaining('พิกัดไม่ถูกต้อง'), findsNothing);
    await tester.tap(find.byKey(const Key('save-bin')));
    await tester.pumpAndSettle();
    final d = _repo.last!;
    expect(d.position.latitude, closeTo(19.8466, 1e-9));
    expect(d.position.longitude, closeTo(99.2117, 1e-9));
  });
}

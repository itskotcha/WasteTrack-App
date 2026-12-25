import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/data/app_prefs.dart';
import 'package:wastetrack_app/data/truck_repository.dart';

import 'test_helpers.dart';

const _paired = {'role': 'truck', 'truck_vehicle_id': 'v1', 'truck_plate': '82-1234'};

Finder _check(String title) => find.byKey(ValueKey('check-$title'));

Finder _inCheck(String title, String text) =>
    find.descendant(of: _check(title), matching: find.textContaining(text));

Future<void> _tapKey(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<void> _longPressSkip(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('ready-skip')));
  await tester.pumpAndSettle();
  await tester.longPress(find.byKey(const Key('ready-skip')));
  await tester.pumpAndSettle();
}

void main() {
  test('อ่านจุดได้ทั้งหมู่แบบข้อความและตัวเลข', () {
    final b = TruckBin.fromJson({'id': 'x', 'code': 'A', 'seq': 3, 'lat': 18.3, 'lng': 99.5, 'village_moo': '5'});
    expect(b.villageMoo, '5');
    expect(TruckBin.fromJson({'id': 'x', 'code': 'A', 'seq': '4', 'lat': '18.3', 'lng': 99, 'village_moo': 7}).seq, 4);
    expect(TruckBin.fromJson({'id': 'x', 'code': 'A', 'seq': 1, 'lat': 1, 'lng': 2, 'village_moo': 7}).villageMoo, '7');
    expect(TruckBin.fromJson({'id': 'x', 'code': 'A', 'seq': 1, 'lat': 1, 'lng': 2, 'village_moo': null}).villageMoo, isNull);
  });

  testWidgets('M2: ผ่านครบ 6 ข้อ โหลดเส้นทางเอง แล้วกดพร้อมออกงาน', (tester) async {
    final truck = FakeTruckRepository();
    await pumpWasteTrack(tester, prefs: _paired, truck: truck);
    expect(find.text('รถ 82-1234'), findsOneWidget);
    expect(find.textContaining('ผ่านแล้ว 6 / 6'), findsOneWidget);
    expect(_inCheck('ความแม่น GPS', '±4 ม.'), findsOneWidget);
    expect(_inCheck('ข้อมูลเส้นทางในเครื่อง', '4 เส้นทาง 7 จุด'), findsOneWidget);
    expect(truck.calls, containsAll(['session', 'bundle']));
    expect(AppPrefs.instance.truckBundleJson, isNotNull);

    await _tapKey(tester, const Key('ready-go'));
    expect(find.byKey(const Key('today-job')), findsOneWidget);
    expect(find.text('วันที่ 2 · Day2'), findsOneWidget);
  });

  testWidgets('M2: ไม่ผ่าน ปุ่มกดไม่ได้ และแก้ได้จากปุ่มในแถว', (tester) async {
    final checks = FakeTruckChecks()
      ..access = LocationAccess.denied
      ..batteryValue = (12, false);
    await pumpWasteTrack(tester, prefs: _paired, checks: checks);
    expect(find.textContaining('ผ่านแล้ว 3 / 6'), findsOneWidget);
    expect(_inCheck('แบตเตอรี่', 'เสียบชาร์จ'), findsOneWidget);

    // ปุ่มพร้อมออกงานยังกดไม่ได้
    await _tapKey(tester, const Key('ready-go'));
    expect(find.byKey(const Key('today-job')), findsNothing);

    // กดค้างข้ามไม่ได้ เพราะข้อที่ไม่ผ่านไม่ใช่ข้อมูลเส้นทาง
    await _longPressSkip(tester);
    expect(find.textContaining('ข้ามได้เฉพาะ'), findsOneWidget);

    // อนุญาตตำแหน่ง → วัดความแม่นได้
    await _tapKey(tester, const ValueKey('action-สิทธิ์เข้าถึงตำแหน่ง'));
    expect(find.textContaining('ผ่านแล้ว 5 / 6'), findsOneWidget);

    // เสียบชาร์จแล้วตรวจใหม่
    checks.batteryValue = (12, true);
    await _tapKey(tester, const ValueKey('action-แบตเตอรี่'));
    expect(_inCheck('แบตเตอรี่', 'กำลังชาร์จ'), findsOneWidget);
    expect(find.textContaining('ผ่านแล้ว 6 / 6'), findsOneWidget);
  });

  testWidgets('M2: ไม่มีสัญญาณ กดค้างใช้ข้อมูลเส้นทางเดิมได้ ถ้าเคยโหลดไว้', (tester) async {
    // ยังไม่เคยโหลด → ข้ามไม่ได้
    final offline = FakeTruckRepository()..bundleOffline = true;
    await pumpWasteTrack(tester, prefs: _paired, truck: offline);
    expect(_inCheck('ข้อมูลเส้นทางในเครื่อง', 'อัปเดตไม่ได้'), findsOneWidget);
    await _longPressSkip(tester);
    expect(find.textContaining('ต้องอัปเดตอย่างน้อยครั้งแรก'), findsOneWidget);

    // มีข้อมูลของเมื่อวาน → ข้ามได้
    final online = FakeTruckRepository();
    await pumpWasteTrack(tester, prefs: _paired, truck: online);
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    await AppPrefs.instance.setTruckBundle(AppPrefs.instance.truckBundleJson!, yesterday);
    await pumpWasteTrack(tester, prefs: {
      ..._paired,
      'truck_bundle': AppPrefs.instance.truckBundleJson!,
      'truck_bundle_at': yesterday.toIso8601String(),
    }, truck: offline);
    expect(_inCheck('ข้อมูลเส้นทางในเครื่อง', 'อัปเดตไม่ได้'), findsOneWidget);
    await _longPressSkip(tester);
    expect(find.byKey(const Key('today-job')), findsOneWidget);
  });

  testWidgets('M2: ข้อมูลในเครื่องเป็นของวันนี้แล้ว ก็ยังโหลดใหม่ทุกครั้งที่เปิด', (tester) async {
    final first = FakeTruckRepository();
    await pumpWasteTrack(tester, prefs: _paired, truck: first);
    final json = AppPrefs.instance.truckBundleJson!;
    final again = FakeTruckRepository();
    await pumpWasteTrack(tester, prefs: {
      ..._paired,
      'truck_bundle': json,
      'truck_bundle_at': DateTime.now().toIso8601String(),
    }, truck: again);
    expect(again.calls, contains('bundle'));

    // ไม่มีสัญญาณ แต่ข้อมูลเป็นของวันนี้ → ยังผ่าน
    final offline = FakeTruckRepository()..bundleOffline = true;
    await pumpWasteTrack(tester, prefs: {
      ..._paired,
      'truck_bundle': json,
      'truck_bundle_at': DateTime.now().toIso8601String(),
    }, truck: offline);
    expect(find.textContaining('ผ่านแล้ว 6 / 6'), findsOneWidget);
  });

  testWidgets('M2: ข้อมูลค้างจากรอบก่อนส่งเองตอนตรวจ ส่งไม่ได้กดส่งใหม่ได้', (tester) async {
    final offline = FakeTruckRepository()..syncOffline = true;
    await pumpWasteTrack(tester, prefs: {
      ..._paired,
      'truck_pending': ['{"op":"pos","round_id":"r1","lat":18.3,"lng":99.5}'],
    }, truck: offline);
    expect(_inCheck('ข้อมูลค้างส่งจากรอบก่อน', 'ส่งไม่ได้'), findsOneWidget);
    expect(find.textContaining('ผ่านแล้ว 5 / 6'), findsOneWidget);

    offline.syncOffline = false;
    await _tapKey(tester, const ValueKey('action-ข้อมูลค้างส่งจากรอบก่อน'));
    expect(_inCheck('ข้อมูลค้างส่งจากรอบก่อน', 'ไม่มี'), findsOneWidget);
    expect(offline.synced.single['op'], 'pos');
    expect(find.textContaining('ผ่านแล้ว 6 / 6'), findsOneWidget);
  });
}

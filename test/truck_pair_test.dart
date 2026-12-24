import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/data/app_prefs.dart';
import 'package:wastetrack_app/data/truck_repository.dart';

import 'test_helpers.dart';

Finder _input(String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField));

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _openTruck(WidgetTester tester) async {
  await tester.ensureVisible(find.text('มือถือประจำรถ'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('มือถือประจำรถ'));
  await tester.pumpAndSettle();
}

void main() {
  test('อ่าน QR ของแอป', () {
    expect(pairTokenFromQr('WT1:abcd1234'), 'ABCD1234');
    expect(pairTokenFromQr(' WT1:ABCD1234 '), 'ABCD1234');
    expect(pairTokenFromQr('https://example.com'), isNull);
    expect(pairTokenFromQr('WT1:'), isNull);
  });

  testWidgets('M1: กรอกทะเบียน + รหัส ผูกเครื่องแล้วจำไว้', (tester) async {
    final truck = FakeTruckRepository();
    await pumpWasteTrack(tester, truck: truck);
    await _openTruck(tester);
    expect(find.text('ผูกเครื่องนี้กับรถ'), findsOneWidget);

    // ยังไม่กรอก
    await _tapKey(tester, 'pair-button');
    expect(find.text('กรอกทะเบียนรถและรหัสผ่านของรถ'), findsOneWidget);

    // รหัสผิด
    await tester.enterText(_input('plate-field'), '82-1234');
    await tester.enterText(_input('code-field'), 'zzzz');
    await _tapKey(tester, 'pair-button');
    expect(find.text('ทะเบียนหรือรหัสไม่ถูกต้อง'), findsOneWidget);

    // รหัสถูก
    await tester.enterText(_input('code-field'), 'abcd1234');
    await _tapKey(tester, 'pair-button');
    expect(find.byKey(const Key('truck-plate')), findsOneWidget);
    expect(find.text('รถ 82-1234'), findsWidgets);
    expect(AppPrefs.instance.truckVehicleId, 'v1');
    expect(AppPrefs.instance.role, AppRole.truck);
    expect(truck.calls, contains('code 82-1234 abcd1234'));
  });

  testWidgets('M1: สแกน QR ผูกเครื่องได้ และ QR อื่นแจ้งเตือน', (tester) async {
    final truck = FakeTruckRepository();
    await pumpWasteTrack(tester, truck: truck, qr: 'https://example.com');
    await _openTruck(tester);
    await _tapKey(tester, 'scan-qr');
    expect(find.byKey(const Key('pair-error')), findsOneWidget);
    expect(truck.calls, isEmpty);

    await pumpWasteTrack(tester, truck: truck, qr: 'WT1:ABCD1234');
    await _openTruck(tester);
    await _tapKey(tester, 'scan-qr');
    expect(truck.calls, contains('token ABCD1234'));
    expect(find.byKey(const Key('truck-plate')), findsOneWidget);
  });

  testWidgets('เปิดแอปครั้งถัดไป: ผูกอยู่ไปหน้ารถเลย ถูกยกเลิกกลับ M1', (tester) async {
    const paired = {'role': 'truck', 'truck_vehicle_id': 'v1', 'truck_plate': '82-1234'};

    final ok = FakeTruckRepository();
    await pumpWasteTrack(tester, prefs: paired, truck: ok);
    expect(find.byKey(const Key('truck-plate')), findsOneWidget);
    expect(ok.calls, contains('session'));

    final offline = FakeTruckRepository()..throwOffline = true;
    await pumpWasteTrack(tester, prefs: paired, truck: offline);
    expect(find.byKey(const Key('truck-plate')), findsOneWidget);

    final removed = FakeTruckRepository()..sessionResult = null;
    await pumpWasteTrack(tester, prefs: paired, truck: removed);
    expect(find.byKey(const Key('pair-notice')), findsOneWidget);
    expect(AppPrefs.instance.truckVehicleId, isNull);
  });
}

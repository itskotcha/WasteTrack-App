import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

const _paired = {'role': 'truck', 'truck_vehicle_id': 'v1', 'truck_plate': '82-1234'};

Future<void> _tapKey(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<(FakeTruckRepository, FakeTruckChecks)> _startRound(WidgetTester tester) async {
  final t = FakeTruckRepository();
  final checks = FakeTruckChecks();
  await pumpWasteTrack(tester, prefs: _paired, truck: t, checks: checks);
  await _tapKey(tester, const Key('ready-go'));
  await _tapKey(tester, const Key('start-round'));
  return (t, checks);
}

Future<void> _gps(WidgetTester tester, FakeTruckChecks checks, double lat, double lng, {double acc = 4}) async {
  checks.emit(lat, lng, accuracy: acc);
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('M8: รายการจุด ค้นหา กรอง แล้วแตะไปที่จุด', (tester) async {
    final (_, checks) = await _startRound(tester);
    await _tapKey(tester, const Key('round-menu'));
    await _tapKey(tester, const Key('menu-list'));
    expect(find.text('รอเก็บ 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('bin-row-D2-001')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('bins-search')), 'D2-003');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bin-row-D2-001')), findsNothing);
    await _tapKey(tester, const ValueKey('bin-row-D2-003'));
    expect(find.text('จุด D2-003'), findsOneWidget);

    // เก็บแล้วหายจากตัวกรอง "รอเก็บ" (ต้องอยู่ในรัศมีก่อน)
    await _gps(tester, checks, 18.41005, 99.41);
    await _tapKey(tester, const Key('mark-collected'));
    await _tapKey(tester, const Key('round-menu'));
    await _tapKey(tester, const Key('menu-list'));
    expect(find.text('รอเก็บ 2'), findsOneWidget);
    expect(find.text('เก็บแล้ว 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('bin-row-D2-003')), findsNothing);
  });

  testWidgets('M7: แจ้งตำแหน่งจริง ต้อง GPS แม่นพอ แล้วส่งคำขอ', (tester) async {
    final (truck, checks) = await _startRound(tester);
    // GPS ไม่แม่น → ส่งไม่ได้
    await _gps(tester, checks, 18.41008, 99.41, acc: 25);
    expect(find.text('ถึงจุด D2-003'), findsOneWidget);
    await _tapKey(tester, const Key('report-location'));
    expect(find.textContaining('ห่างจากหมุดเดิม'), findsOneWidget);
    expect(find.textContaining('GPS ยังไม่แม่นพอ'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('location-send'))).onPressed, isNull);
    await tester.tap(find.text('ยกเลิก').last);
    await tester.pumpAndSettle();

    // GPS แม่น → ส่งได้
    await _gps(tester, checks, 18.41008, 99.41, acc: 4);
    await _tapKey(tester, const Key('report-location'));
    await _tapKey(tester, const Key('location-send'));
    final req = truck.synced.where((o) => o['op'] == 'location').single;
    expect(req['bin_id'], 'b23');
    expect(req['accuracy_m'], 4);
    expect(find.textContaining('รอหัวหน้างานอนุมัติ'), findsOneWidget);
  });

  testWidgets('M9: แจ้งเหตุขัดข้อง พักรอบ (ไม่แจ้งเตือนจุด) แล้วกลับมาเก็บต่อ', (tester) async {
    final (truck, checks) = await _startRound(tester);
    await _gps(tester, checks, 18.4101, 99.4101);
    await _tapKey(tester, const Key('panel-close'));
    await _tapKey(tester, const Key('round-menu'));
    await _tapKey(tester, const Key('menu-incident'));
    expect(find.textContaining('ใกล้จุด D2-003'), findsOneWidget);
    await _tapKey(tester, const ValueKey('kind-รถเต็ม ต้องไปทิ้ง'));
    await _tapKey(tester, const Key('incident-send'));

    final inc = truck.synced.where((o) => o['op'] == 'incident').single;
    expect(inc['kind'], 'รถเต็ม ต้องไปทิ้ง');
    expect(inc['pause'], true);
    expect(inc['near_bin'], 'D2-003');
    expect(find.byKey(const Key('pause-banner')), findsOneWidget);

    // พักอยู่: เข้าใกล้จุดก็ไม่แจ้ง
    await _gps(tester, checks, 18.40001, 99.40001);
    expect(find.byKey(const Key('arrive-panel')), findsNothing);

    await _tapKey(tester, const Key('resume-round'));
    expect(truck.synced.where((o) => o['op'] == 'resume').single['incident_id'], inc['id']);
    expect(find.byKey(const Key('pause-banner')), findsNothing);
    expect(find.byKey(const Key('arrive-panel')), findsOneWidget);
  });

  testWidgets('S2: หัวหน้างานเห็นเหตุขัดข้องและกดรับทราบ', (tester) async {
    await pumpWasteTrack(tester);
    await tester.tap(find.text('เจ้าหน้าที่'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('email-field')), 'admin@test');
    await tester.enterText(find.byKey(const Key('password-field')), 'pass1234');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('incidents-card')), findsOneWidget);
    expect(find.textContaining('82-1234 · รถเสีย · พักรอบอยู่'), findsOneWidget);
    await _tapKey(tester, const ValueKey('ack-i1'));
    expect(find.text('รับทราบแล้ว'), findsOneWidget);
  });
}

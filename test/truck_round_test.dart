import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/data/admin_repository.dart';
import 'package:wastetrack_app/data/round_engine.dart';
import 'package:wastetrack_app/data/truck_repository.dart';

import 'test_helpers.dart';

const _paired = {'role': 'truck', 'truck_vehicle_id': 'v1', 'truck_plate': '82-1234'};

Future<void> _tapKey(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

/// เปิดแอป → M2 → M3 → เริ่มงาน Day2 (3 จุด)
Future<(FakeTruckRepository, FakeTruckChecks)> _startRound(WidgetTester tester,
    {FakeTruckRepository? truck}) async {
  final t = truck ?? FakeTruckRepository();
  final checks = FakeTruckChecks();
  await pumpWasteTrack(tester, prefs: _paired, truck: t, checks: checks);
  await _tapKey(tester, const Key('ready-go'));
  await _tapKey(tester, const Key('start-round'));
  return (t, checks);
}

Future<void> _gps(WidgetTester tester, FakeTruckChecks checks, double lat, double lng) async {
  checks.emit(lat, lng);
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  test('แจ้งเตือนเฉพาะจุดค้างถัดไปตามลำดับ และรวมจุดที่อยู่ใกล้กันเป็นกลุ่ม', () {
    const bins = [
      TruckBin(id: 'a', code: 'A', seq: 1, lat: 18.40, lng: 99.40),
      TruckBin(id: 'b', code: 'B', seq: 2, lat: 18.40005, lng: 99.40002),
      TruckBin(id: 'c', code: 'C', seq: 3, lat: 18.41, lng: 99.41),
      TruckBin(id: 'd', code: 'D', seq: 4, lat: 18.42, lng: 99.42),
    ];
    final s = RoundSession(id: 'r', route: 'X', workDate: DateTime(2026, 12, 25), startedAt: DateTime(2026, 12, 25));
    GpsFix at(double lat, double lng) => GpsFix(lat: lat, lng: lng, accuracy: 4, at: DateTime(2026, 12, 25));
    const cfg = AppSettings(alertRadiusM: 20, lookaheadPoints: 2, groupRadiusM: 8);

    final t = alertFor(bins, s, at(18.40001, 99.40001), cfg)!;
    expect(t.bin.code, anyOf('A', 'B'));
    expect(t.group.length, 1);
    // D อยู่นอก 2 จุดถัดไป แม้รถอยู่ตรงนั้นก็ไม่แจ้ง
    expect(alertFor(bins, s, at(18.42, 99.42), cfg), isNull);
    // จุดที่กด "ไม่ใช่จุดนี้" ไม่แจ้งซ้ำ
    expect(alertFor(bins, s, at(18.40, 99.40), cfg, dismissed: {'a', 'b'}), isNull);
    // เก็บ A B แล้ว → C เป็นจุดถัดไป
    s.marks['a'] = BinMark(status: MarkStatus.collected, at: DateTime(2026));
    s.marks['b'] = BinMark(status: MarkStatus.collected, at: DateTime(2026));
    expect(nextPending(bins, s)!.code, 'C');
    expect(alertFor(bins, s, at(18.41, 99.41), cfg)!.bin.code, 'C');
    expect(formatDistance(120), '120 ม.');
    expect(formatDistance(1234), '1.2 กม.');
  });

  testWidgets('M4/M5: ถึงจุด เก็บทั้งกลุ่ม เก็บไม่ได้ แล้วจบรอบ (M10)', (tester) async {
    final (truck, checks) = await _startRound(tester);
    expect(find.text('เหลือ 3 / 3 จุด'), findsOneWidget);
    expect(find.textContaining('ถัดไป: D2-001 (ลำดับ 1)'), findsOneWidget);
    expect(truck.synced.where((o) => o['op'] == 'start'), hasLength(1));

    // รถถึงจุดที่ 1 (จุดที่ 2 อยู่ห่างราว 6 ม.)
    await _gps(tester, checks, 18.40001, 99.40001);
    expect(find.byKey(const Key('arrive-panel')), findsOneWidget);
    expect(find.textContaining('ถึงจุด D2-00'), findsOneWidget);
    expect(find.text('เก็บแล้วทั้งกลุ่ม 2 จุด (1, 2)'), findsOneWidget);
    await _tapKey(tester, const Key('mark-group'));
    expect(find.text('เหลือ 1 / 3 จุด'), findsOneWidget);
    expect(find.byKey(const Key('arrive-panel')), findsNothing);
    expect(truck.synced.where((o) => o['op'] == 'event' && o['status'] == 'collected'), hasLength(2));

    // จุดที่ 3: เก็บไม่ได้ (M6)
    await _gps(tester, checks, 18.41, 99.41);
    expect(find.text('ถึงจุด D2-003'), findsOneWidget);
    await _tapKey(tester, const Key('mark-failed'));
    expect(find.text('เก็บ D2-003 ไม่ได้ เพราะ…'), findsOneWidget);
    await _tapKey(tester, const ValueKey('fail-ไม่มีขยะ'));
    expect(find.text('เหลือ 0 / 3 จุด'), findsOneWidget);
    expect(truck.synced.last['reason'], 'ไม่มีขยะ');

    // สรุปและจบรอบ
    await _tapKey(tester, const Key('go-summary'));
    expect(find.descendant(of: find.byKey(const Key('kpi-collected')), matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('kpi-failed')), matching: find.text('1')), findsOneWidget);
    expect(find.text('ส่งข้อมูลครบแล้ว'), findsOneWidget);
    await _tapKey(tester, const Key('confirm-end'));
    expect(truck.synced.last['op'], 'end');

    // กลับมาหน้างานวันนี้ แสดงความคืบหน้าจากในเครื่อง
    expect(find.text('งานวันนี้'), findsOneWidget);
    expect(find.text('2 / 3 จุด'), findsOneWidget);
    expect(find.text('เก็บครบแล้ว · เปิดดู'), findsOneWidget);
    await _tapKey(tester, const Key('start-round'));
    expect(find.byKey(const Key('summary-ended')), findsOneWidget);
  });

  testWidgets('M4: ไม่มีสัญญาณ เก็บไว้ในเครื่องแล้วส่งทีหลัง', (tester) async {
    final offline = FakeTruckRepository()..syncOffline = true;
    final (truck, checks) = await _startRound(tester, truck: offline);
    expect(checks.screenOn, isTrue); // กันจอดับระหว่างเก็บ
    await _gps(tester, checks, 18.41, 99.41);
    await _tapKey(tester, const Key('mark-collected'));
    expect(find.textContaining('ค้างส่ง'), findsOneWidget);
    expect(SyncQueue.count, greaterThanOrEqualTo(2)); // start + event (+ pos)
    expect(truck.synced, isEmpty);

    truck.syncOffline = false;
    await _tapKey(tester, const Key('sync-button'));
    expect(SyncQueue.count, 0);
    expect(truck.synced.first['op'], 'start');
    expect(truck.synced.where((o) => o['op'] == 'event'), hasLength(1));

    await pumpWasteTrack(tester, prefs: _paired, truck: truck, checks: checks);
    expect(checks.screenOn, isFalse); // ออกจากหน้าแผนที่แล้วปล่อยจอ
  });

  testWidgets('M5: แตะหมุดเอง ข้ามจุด แล้วเลิกทำ · ไม่ใช่จุดนี้', (tester) async {
    final (_, checks) = await _startRound(tester);
    // อยู่ไกล: เปิดดูได้ แต่บันทึกไม่ได้
    await _tapKey(tester, const ValueKey('pin-D2-003'));
    expect(find.text('จุด D2-003'), findsOneWidget);
    expect(find.byKey(const Key('too-far')), findsOneWidget);
    await _tapKey(tester, const Key('mark-skipped'));
    expect(find.text('เหลือ 3 / 3 จุด'), findsOneWidget);
    await _gps(tester, checks, 18.39, 99.39);
    expect(find.textContaining('อยู่ห่าง 3.1 กม.'), findsOneWidget);
    // เข้ามาในรัศมี: บันทึกได้
    await _gps(tester, checks, 18.41005, 99.41);
    expect(find.byKey(const Key('too-far')), findsNothing);
    await _tapKey(tester, const Key('mark-skipped'));
    expect(find.text('เหลือ 2 / 3 จุด'), findsOneWidget);
    await tester.tap(find.text('เลิกทำ'));
    await tester.pumpAndSettle();
    expect(find.text('เหลือ 3 / 3 จุด'), findsOneWidget);

    // ไม่ใช่จุดนี้: ปิดแผง และไม่แจ้งจุดนั้นซ้ำขณะยังอยู่ใกล้
    await _gps(tester, checks, 18.41, 99.41);
    expect(find.text('ถึงจุด D2-003'), findsOneWidget);
    await _tapKey(tester, const Key('mark-notthis'));
    expect(find.byKey(const Key('arrive-panel')), findsNothing);
    await _gps(tester, checks, 18.41001, 99.41001);
    expect(find.byKey(const Key('arrive-panel')), findsNothing);
    // ออกห่างแล้วกลับมา แจ้งอีกครั้ง
    await _gps(tester, checks, 18.415, 99.415);
    await _gps(tester, checks, 18.41, 99.41);
    expect(find.text('ถึงจุด D2-003'), findsOneWidget);
  });

  testWidgets('ติดตั้งแอปใหม่: ต่อรอบเดิมจากเซิร์ฟเวอร์', (tester) async {
    final truck = FakeTruckRepository()
      ..serverRound = {
        'id': '11111111-1111-1111-1111-111111111111',
        'started_at': DateTime.now().subtract(const Duration(hours: 1)).toUtc().toIso8601String(),
        'ended_at': null,
        'statuses': [
          {'bin_id': 'b21', 'status': 'collected', 'at': DateTime.now().toUtc().toIso8601String()},
        ],
      };
    final (t, _) = await _startRound(tester, truck: truck);
    expect(find.text('เหลือ 2 / 3 จุด'), findsOneWidget);
    expect(t.synced.where((o) => o['op'] == 'start'), isEmpty);
  });

  testWidgets('เส้นทางทดลอง: บันทึกได้แม้ไม่อยู่ในรัศมี', (tester) async {
    final checks = FakeTruckChecks();
    await pumpWasteTrack(tester, prefs: _paired, truck: FakeTruckRepository(), checks: checks);
    await _tapKey(tester, const Key('ready-go'));
    await _tapKey(tester, const Key('trial-route'));
    await _tapKey(tester, const ValueKey('pin-T01'));
    expect(find.byKey(const Key('too-far')), findsNothing);
    await _tapKey(tester, const Key('mark-collected'));
    expect(find.text('เหลือ 0 / 1 จุด'), findsOneWidget);
  });
}

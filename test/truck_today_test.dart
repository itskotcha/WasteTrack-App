import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/data/app_prefs.dart';
import 'package:wastetrack_app/data/round_engine.dart';
import 'package:wastetrack_app/data/truck_plan.dart';
import 'package:wastetrack_app/data/truck_repository.dart';

import 'test_helpers.dart';

const _paired = {'role': 'truck', 'truck_vehicle_id': 'v1', 'truck_plate': '82-1234'};

Future<void> _tapKey(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

/// เปิดแอป → M2 ผ่านครบ → M3
Future<FakeTruckRepository> _openToday(WidgetTester tester,
    {bool holiday = false, bool off = false, bool makeup = false, bool done = false}) async {
  final truck = FakeTruckRepository()
    ..todayHoliday = holiday
    ..todayOff = off
    ..todayMakeup = makeup
    ..todayDone = done;
  await pumpWasteTrack(tester, prefs: _paired, truck: truck);
  await _tapKey(tester, const Key('ready-go'));
  return truck;
}

void main() {
  testWidgets('M3: งานตามตาราง ตารางสัปดาห์ และเริ่มงาน', (tester) async {
    await _openToday(tester);
    expect(find.text('งานวันนี้'), findsOneWidget);
    expect(find.text('วันที่ 2 · Day2'), findsOneWidget);
    expect(find.textContaining('หมู่ 6, 14, 9 · 3 จุด · เริ่ม 03:00'), findsOneWidget);
    expect(find.byKey(const Key('makeup-note')), findsNothing);
    // ตารางวันถัดไป
    expect(find.text('วันที่ 3 · Day3'), findsOneWidget);
    expect(find.text('วันที่ 1 · Day1'), findsOneWidget);
    expect(find.byKey(const Key('trial-route')), findsOneWidget);
    // วันที่ไม่ออกงานไม่แสดงในรายการวันทำงานถัดไป
    expect(find.text('วันทำงานถัดไป'), findsOneWidget);
    expect(find.text('ไม่ออกงาน'), findsNothing);

    await _tapKey(tester, const Key('start-round'));
    expect(find.byKey(const Key('round-status')), findsOneWidget);
  });

  testWidgets('M13: วันหยุด เลือกเก็บแทนวันที่ยังไม่ได้เก็บ พร้อมเหตุผล', (tester) async {
    await _openToday(tester, holiday: true);
    expect(find.text('วันนี้งดเก็บ'), findsOneWidget);
    expect(find.textContaining('วันหยุดทดสอบ · Day2 ไปเก็บต่อ'), findsOneWidget);
    expect(find.byKey(const Key('start-round')), findsNothing);
    // ตารางสัปดาห์: พรุ่งนี้เก็บ Day3 แล้วต่อด้วย Day2 ของวันนี้
    expect(find.textContaining('+ Day2 ของ'), findsOneWidget);

    await _tapKey(tester, const Key('choose-makeup'));
    expect(find.textContaining('ไม่มีรอบตามตาราง (วันหยุดทดสอบ)'), findsOneWidget);
    // เลือกวันที่ยังไม่ได้เก็บ (Day3 เมื่อวาน) ไว้ให้ก่อน และแสดงสถานะ
    expect(find.text('ยังไม่ได้เก็บ'), findsOneWidget);
    expect(find.text('เก็บแล้ว 2/2'), findsOneWidget);
    expect(find.text('ล่วงหน้า (ตามตาราง)'), findsNWidgets(2));
    expect(find.text('ตามตารางวันนี้ · งดเก็บ'), findsOneWidget);
    expect(find.text('เริ่มงาน Day3'), findsOneWidget);

    await _tapKey(tester, const ValueKey('reason-รถเสีย'));
    await _tapKey(tester, const Key('day-confirm'));
    // ไปหน้าเก็บ แล้วกลับมา M3
    expect(find.byKey(const Key('round-status')), findsOneWidget);
    await tester.tap(find.byTooltip('กลับ').last);
    await tester.pumpAndSettle();
    expect(find.text('วันที่ 3 · Day3'), findsWidgets);
    expect(find.byKey(const Key('makeup-note')), findsOneWidget);
    expect(find.textContaining('รถเสีย'), findsOneWidget);

    final job = ChosenJob.load(DateTime.now())!;
    expect(job.route, 'Day3');
    expect(job.reason, 'รถเสีย');
    expect(sameDay(job.makeupFor!, DateTime.now().subtract(const Duration(days: 1))), isTrue);
  });

  testWidgets('M13: กลับไปใช้ตามตาราง และที่เลือกไว้เมื่อวานไม่มีผลวันนี้', (tester) async {
    await _openToday(tester);
    await _tapKey(tester, const Key('change-day'));
    expect(find.textContaining('วันนี้ตามตารางเก็บ Day2'), findsOneWidget);
    expect(find.text('เริ่มงาน Day2'), findsOneWidget);
    expect(find.text('เหตุผล'), findsNothing);

    // เลือกวันล่วงหน้า → ต้องมีเหตุผล
    await _tapKey(tester, const ValueKey('day-option-2'));
    expect(find.text('เหตุผล'), findsOneWidget);
    // กลับไปตามตาราง
    await _tapKey(tester, const ValueKey('day-option-4'));
    await _tapKey(tester, const Key('day-confirm'));
    await tester.tap(find.byTooltip('กลับ').last);
    await tester.pumpAndSettle();
    expect(AppPrefs.instance.truckChoice, isNull);

    await ChosenJob.save(DateTime.now().subtract(const Duration(days: 1)),
        TruckJob(route: 'Day1', makeupFor: DateTime(2026, 1, 1), reason: 'อื่น ๆ'));
    expect(ChosenJob.load(DateTime.now()), isNull);
  });

  testWidgets('M3: วันหยุดเมื่อวาน เก็บของวันนี้ก่อน แล้วต่อด้วยรอบที่ค้าง', (tester) async {
    await _openToday(tester, makeup: true);
    expect(find.byKey(const Key('today-job')), findsOneWidget);
    expect(find.text('วันที่ 2 · Day2'), findsOneWidget);
    expect(find.byKey(const Key('makeup-job')), findsOneWidget);
    expect(find.text('วันที่ 1 · Day1'), findsWidgets);
    expect(find.textContaining('ต่อด้วยรอบของ'), findsOneWidget);
    expect(find.textContaining('ชดเชยวันหยุดราชการ'), findsOneWidget);
    // ยังเก็บ Day2 ไม่เสร็จ → เริ่มรอบที่ค้างไม่ได้
    expect(find.text('เริ่มได้เมื่อเก็บ Day2 เสร็จ'), findsOneWidget);
    await _tapKey(tester, const Key('start-makeup'));
    expect(find.byKey(const Key('round-status')), findsNothing);

    final jobs = jobsToday(TruckBundle.cached()!, DateTime.now());
    expect(jobs.map((j) => j.route), ['Day2', 'Day1']);
    expect(jobs[1].reason, holidayReason);
  });

  testWidgets('M3: เก็บของวันนี้เสร็จแล้ว เริ่มรอบที่ค้างได้', (tester) async {
    await _openToday(tester, makeup: true, done: true);
    expect(find.text('เก็บครบแล้ว · เปิดดู'), findsOneWidget);
    expect(find.text('เริ่มเก็บ Day1'), findsOneWidget);
    await _tapKey(tester, const Key('start-makeup'));
    expect(find.byKey(const Key('round-status')), findsOneWidget);
  });

  testWidgets('M3: วันเสาร์/อาทิตย์ ไม่ออกงาน', (tester) async {
    await _openToday(tester, off: true);
    expect(find.text('วันนี้ไม่ออกงาน'), findsOneWidget);
    expect(find.textContaining('ไม่ใช่วันทำงาน'), findsOneWidget);
    expect(find.byKey(const Key('choose-makeup')), findsOneWidget);
  });

  testWidgets('M13: เลือกเส้นทางทดลอง เปิดรอบทดลองโดยไม่เปลี่ยนงานวันนี้', (tester) async {
    await _openToday(tester);
    await _tapKey(tester, const Key('change-day'));
    expect(find.text('เส้นทางทดลอง · TEST'), findsOneWidget);
    expect(find.textContaining('ฝึกใช้ ไม่นับในรายงาน'), findsOneWidget);
    await _tapKey(tester, const ValueKey('day-option-5'));
    expect(find.text('เหตุผล'), findsNothing);
    expect(find.text('เริ่มเส้นทางทดลอง'), findsOneWidget);
    await _tapKey(tester, const Key('day-confirm'));
    expect(find.byKey(const Key('round-status')), findsOneWidget);
    expect(find.text('เส้นทางทดลอง'), findsOneWidget);
    expect(AppPrefs.instance.truckChoice, isNull);
    expect(RoundStore.all().single.trial, isTrue);

    await tester.tap(find.byTooltip('กลับ').last);
    await tester.pumpAndSettle();
    expect(find.text('วันที่ 2 · Day2'), findsOneWidget);
  });
}

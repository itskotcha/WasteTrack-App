import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/app.dart';

import 'test_helpers.dart';

Future<void> _openMore(WidgetTester tester) async {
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
  await tester.tap(find.byKey(const ValueKey('nav-4')));
  await tester.pumpAndSettle();
}

FakeAdminRepository get _repo => AppServices.instance.admin as FakeAdminRepository;

void main() {
  testWidgets('S12: ปรับรัศมี ลบสาเหตุ แล้วบันทึก', (tester) async {
    await _openMore(tester);
    await tester.tap(find.byKey(const ValueKey('more-ตั้งค่าการแจ้งเตือน')));
    await tester.pumpAndSettle();
    expect(find.text('20 ม.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('radius-plus')));
    await tester.pump();
    expect(find.text('25 ม.'), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('reason-อื่น ๆ')),
      matching: find.byIcon(Icons.close),
    ));
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-settings')));
    await tester.pumpAndSettle();
    expect(_repo.calls, ['settings radius=25 reasons=3']);
  });

  testWidgets('S11: รถออนไลน์ / ยังไม่ผูก และสร้าง QR ผูกเครื่อง', (tester) async {
    await _openMore(tester);
    await tester.tap(find.byKey(const ValueKey('more-รถและอุปกรณ์')));
    await tester.pumpAndSettle();
    expect(find.text('ออนไลน์'), findsOneWidget);
    expect(find.text('ยังไม่ผูกเครื่อง'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('vehicle-82-5678')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('new-qr-82-5678')));
    await tester.pumpAndSettle();
    expect(_repo.calls, ['qr v2']);
    expect(find.byKey(const Key('pair-qr')), findsOneWidget);
    expect(find.textContaining('AB12CD34'), findsOneWidget);
  });

  testWidgets('S11: เพิ่มรถแล้วกดยกเลิก แอปไม่ล้ม', (tester) async {
    await _openMore(tester);
    await tester.tap(find.byKey(const ValueKey('more-รถและอุปกรณ์')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-vehicle')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('dialog-field')), '84-1441');
    await tester.tap(find.byKey(const Key('dialog-cancel')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('dialog-field')), findsNothing);
    expect(_repo.calls, isEmpty);
  });

  testWidgets('ประวัติการแก้ไขทั้งระบบ', (tester) async {
    await _openMore(tester);
    await tester.tap(find.byKey(const ValueKey('more-ประวัติการแก้ไข')));
    await tester.pumpAndSettle();
    expect(find.text('MK-02-010 · ลบจุด'), findsOneWidget);
    expect(find.text('Day2 · โดย กชพร'), findsOneWidget);
  });

  testWidgets('S10: ตารางงานรายสัปดาห์ งดเก็บ และเปลี่ยนเส้นทางเฉพาะวัน', (tester) async {
    await _openMore(tester);
    await tester.tap(find.byKey(const ValueKey('more-ตารางงาน')));
    await tester.pumpAndSettle();
    expect(find.textContaining('วน Day1 → Day5'), findsOneWidget);
    expect(find.text('82-1234'), findsWidgets);

    // วันที่ 26 ของสัปดาห์นั้นเป็นวันงดเก็บ (ถ้าอยู่ในสัปดาห์ที่แสดง)
    await tester.tap(find.byKey(const ValueKey('next-week')));
    await tester.pumpAndSettle();

    // เสาร์ อาทิตย์ ไม่ออกงาน · จันทร์เป็นวันหยุดราชการ Day1 ไปเก็บต่อวันอังคาร
    expect(find.text('ไม่ออกงาน'), findsNWidgets(2));
    expect(find.textContaining('Day1 ไปเก็บต่อ'), findsOneWidget);
    expect(find.textContaining('+ Day1 (ของ จ.'), findsOneWidget);

    // แตะวันอังคาร -> ตั้งวันหยุดราชการ
    final tuesday = find.byWidgetPredicate(
      (w) => w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith('day-label-'),
    ).at(1);
    await tester.tap(tuesday);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('holiday-name')), 'วันหยุดชดเชย');
    await tester.tap(find.byKey(const Key('holiday-ok')));
    await tester.pumpAndSettle();
    expect(_repo.calls.single, startsWith('holiday '));
    expect(_repo.calls.single, endsWith(' true วันหยุดชดเชย'));

    // แตะเส้นทางของรถ -> เลือก Day5
    final job = find.byWidgetPredicate(
      (w) => w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith('job-'),
    ).first;
    await tester.tap(job);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-Day5')));
    await tester.pumpAndSettle();
    expect(_repo.calls.last, endsWith(' v1 Day5'));

    // เปิดวันเสาร์เป็นวันทำงาน
    await tester.ensureVisible(find.byKey(const ValueKey('workday-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('workday-6')));
    await tester.pumpAndSettle();
    expect(_repo.calls.last, endsWith('[1, 2, 3, 4, 5, 6]'));
  });
}

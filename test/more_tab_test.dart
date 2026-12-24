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

  testWidgets('ประวัติการแก้ไขทั้งระบบ', (tester) async {
    await _openMore(tester);
    await tester.tap(find.byKey(const ValueKey('more-ประวัติการแก้ไข')));
    await tester.pumpAndSettle();
    expect(find.text('MK-02-010 · ลบจุด'), findsOneWidget);
    expect(find.text('Day2 · โดย กชพร'), findsOneWidget);
  });
}

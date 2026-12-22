import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/app.dart';

import 'test_helpers.dart';

Future<void> _login(WidgetTester tester) async {
  await pumpWasteTrack(tester);
  await tester.tap(find.text('เจ้าหน้าที่'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('email-field')), 'admin@test');
  await tester.enterText(find.byKey(const Key('password-field')), 'pass1234');
  await tester.tap(find.byKey(const Key('login-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('nav-1')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('S16: รายการเรื่องแจ้ง กรองตามสถานะ', (tester) async {
    await _login(tester);
    expect(find.text('แจ้งปัญหาขยะ 2'), findsOneWidget);
    expect(find.text('ใหม่ 1'), findsOneWidget);
    expect(find.text('ขยะตกค้าง'), findsOneWidget);
    expect(find.text('ถังเสียหาย'), findsOneWidget);
    expect(find.text('หมู่ 6 · หน้าวัดแม่คะ'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('filter-new')));
    await tester.pumpAndSettle();
    expect(find.text('ถังเสียหาย'), findsNothing);
    expect(find.text('ขยะตกค้าง'), findsOneWidget);
  });

  testWidgets('S17: แนะนำเส้นทางที่ผ่านหมู่ 6 แล้วมอบหมายงาน', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await _login(tester);

    await tester.tap(find.byKey(const ValueKey('complaint-1')));
    await tester.pumpAndSettle();
    expect(find.text('เรื่อง #0001'), findsOneWidget);
    expect(find.text('"ถุงขยะกองหน้าวัด"'), findsOneWidget);
    expect(find.text('x-xxxx-xxxxx-45-0'), findsOneWidget);
    expect(find.textContaining('แนะนำ'), findsOneWidget); // Day2 ผ่านหมู่ 6

    await tester.enterText(find.byKey(const Key('assign-note')), 'ถ่ายรูปยืนยัน');
    await tester.tap(find.byKey(const Key('assign-button')));
    await tester.pumpAndSettle();

    final repo = AppServices.instance.complaintAdmin as FakeComplaintAdminRepository;
    expect(repo.calls, ['assign c1 Day2 ถ่ายรูปยืนยัน']);
    expect(find.text('แจ้งปัญหาขยะ 2'), findsOneWidget); // กลับมาหน้ารายการ
  });

  testWidgets('S17: ปิดเรื่องพร้อมบันทึก', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await _login(tester);

    await tester.tap(find.byKey(const ValueKey('complaint-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('resolve-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('resolve-note')), 'เก็บแล้ว');
    await tester.tap(find.byKey(const Key('resolve-confirm')));
    await tester.pumpAndSettle();

    final repo = AppServices.instance.complaintAdmin as FakeComplaintAdminRepository;
    expect(repo.calls, ['resolve c1 เก็บแล้ว']);
  });
}

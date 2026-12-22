import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/app.dart';

import 'test_helpers.dart';

Future<void> _openRequests(WidgetTester tester) async {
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
  await tester.tap(find.byKey(const ValueKey('nav-1')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('segment-1')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('S4: รายการคำขอ และเตือนเมื่อย้ายน้อยกว่าความคลาดเคลื่อน GPS', (tester) async {
    await _openRequests(tester);
    expect(find.text('แก้ตำแหน่งหมุด 2'), findsOneWidget);
    expect(find.text('รออนุมัติ 2'), findsOneWidget);
    expect(find.text('T05 · เส้นทางทดลอง'), findsOneWidget);
    expect(find.text('T118 · Day1 · หมู่ 1'), findsOneWidget);
    expect(find.text('ย้ายน้อยกว่าความคลาดเคลื่อน GPS'), findsOneWidget); // เฉพาะ T118
    expect(find.textContaining('ย้าย 14 ม.'), findsOneWidget);
  });

  testWidgets('S5: อนุมัติย้ายหมุด', (tester) async {
    await _openRequests(tester);
    await tester.tap(find.byKey(const ValueKey('request-T05')));
    await tester.pumpAndSettle();
    expect(find.text('คำขอ · T05'), findsOneWidget);
    expect(find.text('±4 ม. (ผ่านเกณฑ์ ≤10)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('approve-button')));
    await tester.pumpAndSettle();
    final repo = AppServices.instance.locationRequests as FakeLocationRequestRepository;
    expect(repo.calls, ['approve q1 false']);
    expect(find.text('รออนุมัติ 2'), findsOneWidget); // กลับมาหน้ารายการ
  });

  testWidgets('S5: ปฏิเสธคำขอ', (tester) async {
    await _openRequests(tester);
    await tester.tap(find.byKey(const ValueKey('request-T118')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reject-button')));
    await tester.pumpAndSettle();
    final repo = AppServices.instance.locationRequests as FakeLocationRequestRepository;
    expect(repo.calls, ['reject q2']);
  });
}

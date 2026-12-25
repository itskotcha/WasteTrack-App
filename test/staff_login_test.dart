import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/app.dart';
import 'package:wastetrack_app/data/app_prefs.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('S1: รหัสผิดขึ้นข้อความ รหัสถูกเข้าหน้าหลักและเห็นป้ายผู้ดูแลระบบ', (tester) async {
    await pumpWasteTrack(tester);
    await tester.tap(find.text('เจ้าหน้าที่'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();
    expect(find.text('กรอกอีเมลและรหัสผ่าน'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('email-field')), 'admin@test');
    await tester.enterText(find.byKey(const Key('password-field')), 'wrong');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();
    expect(find.text('อีเมลหรือรหัสผ่านไม่ถูกต้อง'), findsOneWidget);
    expect(AppPrefs.instance.role, isNull);

    await tester.enterText(find.byKey(const Key('password-field')), 'pass1234');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();
    // S2 ภาพรวมวันนี้
    expect(find.text('ภาพรวมวันนี้'), findsOneWidget);
    expect(find.text('67%'), findsOneWidget); // 200/300
    expect(find.text('200 / 300'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('1 คันขาดสัญญาณ'), findsOneWidget);
    expect(find.text('ส่วนใหญ่: เข้าไม่ถึง'), findsOneWidget);
    expect(find.text('เก่าสุด 2 วัน'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('กำลังเก็บ'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('กำลังเก็บ'), findsOneWidget);
    expect(find.text('ขาดสัญญาณ 10 นาที'), findsOneWidget);
    expect(find.text('2'), findsWidgets); // ป้ายเรื่องแจ้งใหม่

    // แท็บเพิ่มเติม: ชื่อบัญชีและป้ายผู้ดูแลระบบ
    await tester.tap(find.byKey(const ValueKey('nav-4')));
    await tester.pumpAndSettle();
    expect(find.text('กชพร วงศ์ใหญ่'), findsOneWidget);
    expect(find.byKey(const Key('admin-badge')), findsOneWidget);
    expect(AppPrefs.instance.role, AppRole.staff);
    expect(AppPrefs.instance.staffEmail, 'admin@test');

    // ออกจากระบบจากเมนู -> กลับหน้าแรก และล้างการล็อกอิน
    await tester.tap(find.byTooltip('เมนู'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ออกจากระบบ / เปลี่ยนการใช้งาน'));
    await tester.pumpAndSettle();
    expect(find.text('ระบบติดตามรถขยะ อบต.แม่คะ'), findsOneWidget);
    expect(await AppServices.instance.auth.current(), isNull);
  });

  testWidgets('เปิดแอปเป็นเจ้าหน้าที่แต่ยังไม่ล็อกอิน -> S1, กดกลับไปหน้าแรก', (tester) async {
    await pumpWasteTrack(tester, prefs: {'role': 'staff'});
    expect(find.text('สำหรับหัวหน้างาน'), findsOneWidget);
    await tester.tap(find.byTooltip('กลับ'));
    await tester.pumpAndSettle();
    expect(find.text('ระบบติดตามรถขยะ อบต.แม่คะ'), findsOneWidget);
    expect(AppPrefs.instance.role, isNull);
  });
}

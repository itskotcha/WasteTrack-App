import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('หน้าแรกแสดงการ์ดเลือกการใช้งานครบ 3 แบบ', (tester) async {
    await pumpWasteTrack(tester);
    expect(find.text('ระบบติดตามรถขยะ อบต.แม่คะ'), findsOneWidget);
    expect(find.text('ประชาชน'), findsOneWidget);
    expect(find.text('เจ้าหน้าที่'), findsOneWidget);
    expect(find.text('มือถือประจำรถ'), findsOneWidget);
  });

  testWidgets('ปุ่มสลับธีมเปลี่ยนโหมดมืดเป็นสว่าง', (tester) async {
    final (controller, _, _) = await pumpWasteTrack(tester);
    expect(controller.isDark, isTrue);
    await tester.tap(find.byTooltip('สลับโหมดสว่าง/มืด'));
    await tester.pumpAndSettle();
    expect(controller.isDark, isFalse);
  });

  testWidgets('แตะการ์ดเจ้าหน้าที่แล้วเปิดหน้าเข้าสู่ระบบ และกดกลับได้', (tester) async {
    await pumpWasteTrack(tester);
    await tester.tap(find.text('เจ้าหน้าที่'));
    await tester.pumpAndSettle();
    expect(find.text('สำหรับหัวหน้างาน'), findsOneWidget);
    await tester.tap(find.byTooltip('กลับ'));
    await tester.pumpAndSettle();
    expect(find.text('มือถือประจำรถ'), findsOneWidget);
  });

  testWidgets('แตะโลโก้แล้วขึ้นข้อมูลแอป', (tester) async {
    await pumpWasteTrack(tester);
    await tester.tap(find.byKey(const Key('app-logo')));
    await tester.pumpAndSettle();
    expect(find.text('ระบบติดตามรถเก็บขยะ'), findsOneWidget);
  });
}

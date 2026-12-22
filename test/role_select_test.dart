import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/app.dart';
import 'package:wastetrack_app/theme/theme_controller.dart';

void main() {
  Future<ThemeController> pumpApp(WidgetTester tester) async {
    final controller = ThemeController(ThemeMode.dark);
    await tester.pumpWidget(WasteTrackApp(themeController: controller));
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('หน้าแรกแสดงการ์ดเลือกการใช้งานครบ 3 แบบ', (tester) async {
    await pumpApp(tester);
    expect(find.text('ระบบติดตามรถขยะ อบต.แม่คะ'), findsOneWidget);
    expect(find.text('ประชาชน'), findsOneWidget);
    expect(find.text('เจ้าหน้าที่'), findsOneWidget);
    expect(find.text('มือถือประจำรถ'), findsOneWidget);
  });

  testWidgets('ปุ่มสลับธีมเปลี่ยนโหมดมืดเป็นสว่าง', (tester) async {
    final controller = await pumpApp(tester);
    expect(controller.isDark, isTrue);
    await tester.tap(find.byTooltip('สลับโหมดสว่าง/มืด'));
    await tester.pumpAndSettle();
    expect(controller.isDark, isFalse);
  });

  testWidgets('แตะการ์ดประชาชนแล้วเปิดหน้าถัดไป และกดกลับได้', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('ประชาชน'));
    await tester.pumpAndSettle();
    expect(find.text('กำลังพัฒนา'), findsOneWidget);
    await tester.tap(find.byTooltip('กลับ'));
    await tester.pumpAndSettle();
    expect(find.text('มือถือประจำรถ'), findsOneWidget);
  });

  testWidgets('แตะโลโก้แล้วขึ้นข้อมูลแอป', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('app-logo')));
    await tester.pumpAndSettle();
    expect(find.text('ระบบติดตามรถเก็บขยะ'), findsOneWidget);
  });
}

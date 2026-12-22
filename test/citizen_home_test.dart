import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/data/app_prefs.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('เลือกประชาชนครั้งแรก: ขึ้นให้เลือกวันเก็บ แล้วแสดงสถานะรถ', (tester) async {
    await pumpWasteTrack(tester);
    await tester.tap(find.text('ประชาชน'));
    await tester.pumpAndSettle();

    // ยังไม่เคยเลือกวันเก็บ -> แผ่นเลือกวันขึ้นเอง
    expect(find.text('เลือกวันเก็บขยะ'), findsOneWidget);
    expect(find.text('หมู่ 6, 14, 9 · 3 จุด'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('day-Day2')));
    await tester.pumpAndSettle();

    expect(find.text('วันที่ 2 · หมู่ 6, 14, 9'), findsOneWidget);
    expect(find.text('รถกำลังเก็บเส้นทางวันที่ 2'), findsOneWidget);
    expect(find.text('สด'), findsOneWidget);
    expect(find.textContaining('เก็บแล้ว 1 จาก 3 จุด'), findsOneWidget);
    expect(AppPrefs.instance.role, AppRole.citizen);
    expect(AppPrefs.instance.citizenRoute, 'Day2');
  });

  testWidgets('เปิดแอปครั้งถัดไปเข้าหน้าประชาชนเลย และเปลี่ยนการใช้งานจากเมนูได้', (tester) async {
    await pumpWasteTrack(tester, prefs: {'role': 'citizen', 'citizen_route': 'Day1'});
    expect(find.text('รถกำลังเก็บเส้นทางวันที่ 1'), findsOneWidget);

    await tester.tap(find.byTooltip('เมนู'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ออกจากระบบ / เปลี่ยนการใช้งาน'));
    await tester.pumpAndSettle();

    expect(find.text('ระบบติดตามรถขยะ อบต.แม่คะ'), findsOneWidget);
    expect(AppPrefs.instance.role, isNull);
  });
}

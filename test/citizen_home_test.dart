import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/data/app_prefs.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('เลือกประชาชนครั้งแรก: ขึ้นให้เลือกหมู่บ้าน แล้วแสดงสถานะรถ', (tester) async {
    await pumpWasteTrack(tester);
    await tester.tap(find.text('ประชาชน'));
    await tester.pumpAndSettle();

    // ยังไม่เคยเลือกหมู่บ้าน -> แผ่นเลือกหมู่บ้านขึ้นเอง
    expect(find.text('เลือกหมู่บ้าน'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('village-6')));
    await tester.pumpAndSettle();

    expect(find.text('หมู่ 6 บ้านแม่คะ'), findsOneWidget);
    expect(find.text('รถกำลังเก็บในหมู่ 6'), findsOneWidget);
    expect(find.text('สด'), findsOneWidget);
    expect(find.textContaining('เก็บแล้ว 1 จาก 3 จุด'), findsOneWidget);
    expect(AppPrefs.instance.role, AppRole.citizen);
    expect(AppPrefs.instance.citizenMoo, '6');
  });

  testWidgets('เปิดแอปครั้งถัดไปเข้าหน้าประชาชนเลย และเปลี่ยนการใช้งานจากเมนูได้', (tester) async {
    await pumpWasteTrack(tester, prefs: {'role': 'citizen', 'citizen_moo': '1'});
    expect(find.text('รถกำลังเก็บในหมู่ 1'), findsOneWidget);

    await tester.tap(find.byTooltip('เมนู'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ออกจากระบบ / เปลี่ยนการใช้งาน'));
    await tester.pumpAndSettle();

    expect(find.text('ระบบติดตามรถขยะ อบต.แม่คะ'), findsOneWidget);
    expect(AppPrefs.instance.role, isNull);
  });
}

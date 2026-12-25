import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/data/complaint_repository.dart';

import 'test_helpers.dart';

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('C1: เจ้าหน้าที่เคาน์เตอร์บันทึกเรื่องแทนประชาชน แล้วดูรายการวันนี้', (tester) async {
    final complaints = (await pumpWasteTrack(tester)).$3;
    await _tap(tester, find.text('เจ้าหน้าที่'));
    await tester.enterText(find.byKey(const Key('email-field')), 'counter@test');
    await tester.enterText(find.byKey(const Key('password-field')), 'pass1234');
    await _tap(tester, find.byKey(const Key('login-button')));

    expect(find.text('บันทึกแทนประชาชน'), findsOneWidget);
    expect(find.text('เจ้าหน้าที่: สุดา'), findsOneWidget);
    expect(find.text('บันทึกวันนี้ 0 เรื่อง ›'), findsOneWidget);

    // ยังไม่กรอก → เตือน ไม่บันทึก
    await _tap(tester, find.byKey(const Key('counter-save')));
    expect(find.text('กรอกชื่อผู้แจ้ง'), findsWidgets);
    expect(complaints.counter, isEmpty);

    await tester.enterText(find.byKey(const Key('counter-name')), 'นางบัวผัน');
    await tester.enterText(find.byKey(const Key('counter-phone')), '089-123-4521');
    await _tap(tester, find.byKey(const Key('counter-village')));
    await _tap(tester, find.byKey(const ValueKey('village-14')));
    expect(find.text('หมู่ 14'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('counter-save')));
    expect(find.text('เลือกประเภทปัญหาก่อน'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('type-broken_bin')));
    await tester.enterText(find.byKey(const Key('counter-detail')), 'ถังหน้าบ้านแตก ซอย 3');
    await _tap(tester, find.byKey(const Key('counter-save')));

    final d = complaints.last!;
    expect(d.atCounter, isTrue);
    expect(d.reporter.name, 'นางบัวผัน');
    expect(d.reporter.citizenId, isEmpty);
    expect(d.site.villageNo, '14');
    expect(d.type, ComplaintType.brokenBin);
    expect(find.text('บันทึกเรื่อง #0200 แล้ว'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('counter-next')));
    // ฟอร์มว่างพร้อมเรื่องถัดไป และนับเพิ่ม
    expect(find.text('นางบัวผัน'), findsNothing);
    expect(find.text('บันทึกวันนี้ 1 เรื่อง ›'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('counter-today')));
    expect(find.text('#0200 · ถังเสียหาย'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('counter-rec-200')));
    expect(find.text('เคาน์เตอร์ อบต. (เจ้าหน้าที่บันทึกแทน)'), findsOneWidget);
    expect(find.text('เลขบัตรประชาชน'), findsNothing);
  });
}

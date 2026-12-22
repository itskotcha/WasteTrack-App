import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:wastetrack_app/data/app_prefs.dart';
import 'package:wastetrack_app/data/complaint_repository.dart';
import 'package:wastetrack_app/screens/citizen/receipt_screen.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('แจ้งปัญหาขยะ: กรอก ส่ง ได้เลขที่เรื่อง แล้วเปิดใบรับเรื่อง', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final (_, _, complaints) =
        await pumpWasteTrack(tester, prefs: {'role': 'citizen', 'citizen_route': 'Day2'});

    await tester.tap(find.text('แจ้งปัญหาขยะ'));
    await tester.pumpAndSettle();
    expect(find.text('ข้อมูลผู้แจ้ง'), findsOneWidget);

    // ยังไม่กรอกผู้แจ้ง -> ส่งไม่ได้ และขึ้นข้อความใต้ช่อง
    await tester.tap(find.text('ส่งเรื่อง'));
    await tester.pumpAndSettle();
    expect(find.text('กรอกชื่อ-นามสกุล'), findsOneWidget);
    expect(find.text('กรอกเลขบัตรประจำตัวประชาชน'), findsOneWidget);
    expect(complaints.last, isNull);

    await tester.enterText(find.byKey(const Key('name-field')), 'สมศรี ใจดี');
    await tester.enterText(find.byKey(const Key('citizen-id-field')), '1234567890123');
    await tester.pumpAndSettle();
    expect(find.text('เลขบัตรไม่ถูกต้อง ตรวจสอบอีกครั้ง'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('citizen-id-field')), '1101700203450');
    await tester.enterText(find.byKey(const Key('phone-field')), '0812345678');
    await tester.enterText(find.byKey(const Key('line-field')), 'somsri');
    await tester.pumpAndSettle();
    expect(find.text('เลขบัตรไม่ถูกต้อง ตรวจสอบอีกครั้ง'), findsNothing);

    await tester.tap(find.text('ส่งเรื่อง'));
    await tester.pumpAndSettle();
    expect(find.text('เลือกประเภทปัญหาก่อน'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('type-broken_bin')));
    await tester.tap(find.byKey(const ValueKey('type-broken_bin')));
    await tester.enterText(find.byKey(const Key('detail-field')), 'ฝาถังแตก');
    await tester.ensureVisible(find.byKey(const Key('service-check')));
    await tester.tap(find.byKey(const Key('service-check')));
    await tester.enterText(find.byKey(const Key('village-no-field')), '6');
    await tester.pumpAndSettle();
    expect(find.textContaining('ใกล้จุด MK-02-002'), findsOneWidget);

    await tester.tap(find.text('ส่งเรื่อง'));
    await tester.pumpAndSettle();

    final d = complaints.last!;
    expect(d.type, ComplaintType.brokenBin);
    expect(d.detail, 'ฝาถังแตก');
    expect(d.reporter.name, 'สมศรี ใจดี');
    expect(d.reporter.citizenId, '1101700203450');
    expect(d.reporter.phone, '0812345678');
    expect(d.reporter.lineId, 'somsri');
    expect(d.reporter.email, isNull);
    expect(d.site.wantsService, isTrue);
    expect(d.site.villageNo, '6');
    // จำชื่อไว้ใช้ครั้งหน้า แต่ไม่จำเลขบัตร
    expect(AppPrefs.instance.reporterField('name'), 'สมศรี ใจดี');
    expect(AppPrefs.instance.reporterField('citizen_id'), isNull);
    expect(d.routeCode, 'Day2');

    // P3
    expect(find.text('ส่งเรื่องเรียบร้อย'), findsOneWidget);
    expect(find.text('เลขที่เรื่อง #0128'), findsOneWidget);

    await tester.tap(find.text('กลับหน้าแรก'));
    await tester.pumpAndSettle();
    expect(find.textContaining('รถกำลังเก็บเส้นทางวันที่ 2'), findsOneWidget);
  });

  testWidgets('ใบรับเรื่องแสดงข้อมูลครบ', (tester) async {
    await pumpWasteTrack(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    final receipt = ComplaintReceipt(
      caseNo: 7,
      createdAt: DateTime(2026, 12, 23, 9, 30),
      draft: const ComplaintDraft(
        reporter: Reporter(name: 'สมศรี ใจดี', citizenId: '1101700203450', phone: '0812345678'),
        type: ComplaintType.litter,
        detail: '',
        position: LatLng(19.84, 99.21),
        place: 'วันที่ 2 · ใกล้จุด MK-02-003 (40 ม.)',
      ),
    );
    nav.push(MaterialPageRoute(builder: (_) => ReceiptScreen(receipt: receipt)));
    await tester.pumpAndSettle();
    expect(find.text('ใบรับเรื่อง #0007'), findsOneWidget);
    expect(find.text('ใบรับแจ้งปัญหาขยะ'), findsOneWidget);
    expect(find.text('ขยะตกค้าง'), findsOneWidget);
    expect(find.text('ไม่มีรูปแนบ'), findsOneWidget);
    expect(find.text('สมศรี ใจดี'), findsOneWidget);
    expect(find.text('x-xxxx-xxxxx-45-0'), findsOneWidget);
  });
}

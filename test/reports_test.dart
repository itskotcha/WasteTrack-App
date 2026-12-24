import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wastetrack_app/data/report_repository.dart';

import 'test_helpers.dart';

Future<void> _openReports(WidgetTester tester) async {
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
  await tester.tap(find.byKey(const ValueKey('nav-3')));
  await tester.pumpAndSettle();
}

void main() {
  test('CSV รายรอบมี BOM และหัวตารางภาษาไทย', () {
    final r = SupervisorReport(
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 24),
      expected: 100,
      collected: 90,
      roundRows: [
        RoundRow(route: 'Day2', startedAt: DateTime(2026, 12, 20, 5, 7), expected: 100, collected: 90, skipped: 8, failed: 2),
      ],
    );
    final csv = r.toCsv();
    expect(csv.startsWith('\uFEFFเส้นทาง,เริ่ม'), isTrue);
    expect(csv, contains('Day2,2026-12-20 05:07,,100,90,8,2,90.0'));
  });

  testWidgets('S8: ตัวเลขสรุป สาเหตุ และต่อเส้นทาง', (tester) async {
    await _openReports(tester);
    expect(find.text('90.0%'), findsWidgets); // ตัวเลขสรุปและแถว Day2
    expect(find.text('180 / 200'), findsOneWidget);
    expect(find.text('เฉลี่ย 3:42 ชม.'), findsOneWidget);
    expect(find.text('ข้าม 15 · เก็บไม่ได้ 5'), findsOneWidget);
    expect(find.text('9.8 ม.'), findsOneWidget);
    expect(find.text('เข้าไม่ถึง'), findsOneWidget);
    expect(find.text('90.0% · 2 รอบ'), findsOneWidget);
  });

  testWidgets('S18: สรุปรายหมู่บ้าน', (tester) async {
    await _openReports(tester);
    await tester.ensureVisible(find.byKey(const Key('open-villages')));
    await tester.tap(find.byKey(const Key('open-villages')));
    await tester.pumpAndSettle();
    expect(find.text('หมู่ 6 บ้านแม่คะ'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });
}

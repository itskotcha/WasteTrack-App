import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wastetrack_app/app.dart';
import 'package:wastetrack_app/data/app_prefs.dart';
import 'package:wastetrack_app/data/citizen_repository.dart';
import 'package:wastetrack_app/data/complaint_repository.dart';
import 'package:wastetrack_app/data/device_services.dart';
import 'package:wastetrack_app/data/models.dart';
import 'package:wastetrack_app/theme/theme_controller.dart';

/// ข้อมูลปลอมแทน Supabase สำหรับเทสต์
class FakeCitizenRepository implements CitizenRepository {
  int statusCalls = 0;

  static const _days = [
    CollectionDay(code: 'Day1', name: 'วันที่ 1', villages: '1, 13, 10', total: 3),
    CollectionDay(code: 'Day2', name: 'วันที่ 2', villages: '6, 14, 9', total: 3),
  ];

  @override
  Future<List<CollectionDay>> days() async => _days;

  @override
  Future<RouteStatus> routeStatus(String code) async {
    statusCalls++;
    final now = DateTime.now();
    return RouteStatus(
      day: _days.firstWhere((d) => d.code == code),
      total: 3,
      collected: 1,
      roundStartedAt: now.subtract(const Duration(hours: 1)),
      updatedAt: now,
      truck: TruckPosition(const LatLng(19.84, 99.21), now),
      bins: [
        BinPoint(
          id: 'a',
          code: 'MK-02-001',
          seq: 1,
          position: const LatLng(19.84, 99.21),
          status: BinStatus.collected,
          statusAt: now,
        ),
        const BinPoint(
          id: 'b',
          code: 'MK-02-002',
          seq: 2,
          position: LatLng(19.841, 99.211),
          status: BinStatus.pending,
        ),
        const BinPoint(
          id: 'c',
          code: 'MK-02-003',
          seq: 3,
          position: LatLng(19.842, 99.212),
          status: BinStatus.pending,
        ),
      ],
    );
  }
}

/// รับเรื่องแบบไม่ต่อเน็ต: เก็บเรื่องล่าสุดไว้ตรวจ
class FakeComplaintRepository implements ComplaintRepository {
  ComplaintDraft? last;

  @override
  Future<ComplaintReceipt> submit(ComplaintDraft draft) async {
    last = draft;
    return ComplaintReceipt(caseNo: 128, createdAt: DateTime(2026, 12, 23, 9, 30), draft: draft);
  }
}

/// GPS อยู่ใกล้จุด MK-02-002
class FakeDeviceServices implements DeviceServices {
  @override
  Future<LatLng?> currentPosition() async => const LatLng(19.8411, 99.2111);

  @override
  Future<ComplaintPhoto?> pickPhoto({required bool camera}) async => null;
}

/// เปิดแอปในเทสต์ พร้อมค่าที่จำไว้ในเครื่อง (ถ้ามี)
Future<(ThemeController, FakeCitizenRepository, FakeComplaintRepository)> pumpWasteTrack(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  await AppPrefs.load();
  final repo = FakeCitizenRepository();
  final complaints = FakeComplaintRepository();
  AppServices.instance = AppServices(
    citizen: repo,
    complaints: complaints,
    device: FakeDeviceServices(),
    showMap: false,
  );
  final controller = ThemeController(ThemeMode.dark);
  await tester.pumpWidget(WasteTrackApp(themeController: controller));
  await tester.pumpAndSettle();
  return (controller, repo, complaints);
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/admin_repository.dart';
import 'data/app_prefs.dart';
import 'data/auth_repository.dart';
import 'data/citizen_repository.dart';
import 'data/complaint_admin_repository.dart';
import 'data/complaint_repository.dart';
import 'data/device_services.dart';
import 'data/location_request_repository.dart';
import 'data/report_repository.dart';
import 'data/route_admin_repository.dart';
import 'data/supervisor_repository.dart';
import 'data/truck_repository.dart';
import 'screens/citizen/citizen_home_screen.dart';
import 'screens/entry/role_select_screen.dart';
import 'screens/staff/staff_gate.dart';
import 'screens/truck/qr_scan_screen.dart';
import 'screens/truck/truck_gate.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

/// ที่เก็บข้อมูลที่ใช้ทั้งแอป (เปลี่ยนเป็นของปลอมได้ตอนเทสต์)
class AppServices {
  AppServices({
    CitizenRepository? citizen,
    ComplaintRepository? complaints,
    DeviceServices? device,
    AuthRepository? auth,
    SupervisorRepository? supervisor,
    ComplaintAdminRepository? complaintAdmin,
    LocationRequestRepository? locationRequests,
    RouteAdminRepository? routeAdmin,
    ReportRepository? reports,
    AdminRepository? admin,
    TruckRepository? truck,
    TruckChecks? truckChecks,
    QrScanner? scanQr,
    this.showMap = true,
  })  : auth = auth ?? SupabaseAuthRepository(),
        supervisor = supervisor ?? SupabaseSupervisorRepository(),
        complaintAdmin = complaintAdmin ?? SupabaseComplaintAdminRepository(),
        locationRequests = locationRequests ?? SupabaseLocationRequestRepository(),
        routeAdmin = routeAdmin ?? SupabaseRouteAdminRepository(),
        reports = reports ?? SupabaseReportRepository(),
        admin = admin ?? SupabaseAdminRepository(),
        truck = truck ?? SupabaseTruckRepository(),
        truckChecks = truckChecks ?? RealTruckChecks(),
        scanQr = scanQr ?? openQrScanner,
        citizen = citizen ?? SupabaseCitizenRepository(),
        complaints = complaints ?? SupabaseComplaintRepository(),
        device = device ?? RealDeviceServices();

  final AuthRepository auth;
  final SupervisorRepository supervisor;
  final ComplaintAdminRepository complaintAdmin;
  final LocationRequestRepository locationRequests;
  final RouteAdminRepository routeAdmin;
  final ReportRepository reports;
  final AdminRepository admin;
  final TruckRepository truck;
  final TruckChecks truckChecks;

  /// เปิดกล้องสแกน QR (เทสต์แทนด้วยค่าคงที่)
  final QrScanner scanQr;
  final CitizenRepository citizen;
  final ComplaintRepository complaints;
  final DeviceServices device;
  final bool showMap;

  static late AppServices instance;
}

class WasteTrackApp extends StatelessWidget {
  const WasteTrackApp({super.key, required this.themeController});

  final ThemeController themeController;

  @override
  Widget build(BuildContext context) {
    return ThemeScope(
      controller: themeController,
      child: ListenableBuilder(
        listenable: themeController,
        builder: (context, _) {
          final dark = themeController.isDark;
          return MaterialApp(
            title: 'WasteTrack',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: themeController.mode,
            builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                  .copyWith(statusBarColor: Colors.transparent),
              child: child!,
            ),
            home: homeForRole(AppPrefs.instance.role),
          );
        },
      ),
    );
  }
}

/// หน้าเริ่มต้นตามบทบาทที่จำไว้ (ยังไม่เคยเลือก = หน้าแรก E1)
Widget homeForRole(AppRole? role) => switch (role) {
      AppRole.citizen => CitizenHomeScreen(
          repository: AppServices.instance.citizen,
          showMap: AppServices.instance.showMap,
        ),
      AppRole.staff => const StaffGate(),
      AppRole.truck => const TruckGate(),
      _ => const RoleSelectScreen(),
    };

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wastetrack_app/app.dart';
import 'package:wastetrack_app/data/admin_repository.dart';
import 'package:wastetrack_app/data/app_prefs.dart';
import 'package:wastetrack_app/data/auth_repository.dart';
import 'package:wastetrack_app/data/citizen_repository.dart';
import 'package:wastetrack_app/data/complaint_admin_repository.dart';
import 'package:wastetrack_app/data/complaint_repository.dart';
import 'package:wastetrack_app/data/device_services.dart';
import 'package:wastetrack_app/data/location_request_repository.dart';
import 'package:wastetrack_app/data/report_repository.dart';
import 'package:wastetrack_app/data/route_admin_repository.dart';
import 'package:wastetrack_app/data/supervisor_repository.dart';
import 'package:wastetrack_app/data/round_engine.dart';
import 'package:wastetrack_app/data/truck_repository.dart';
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
  final counter = <CounterRecord>[];

  @override
  Future<ComplaintReceipt> submitAtCounter(ComplaintDraft draft) async {
    last = draft;
    final r = ComplaintReceipt(caseNo: 200 + counter.length, createdAt: DateTime(2026, 12, 25, 9, 5), draft: draft);
    counter.insert(0, CounterRecord(receipt: r, status: 'new'));
    return r;
  }

  @override
  Future<List<CounterRecord>> counterToday() async => List.of(counter);

  @override
  Future<ComplaintReceipt> submit(ComplaintDraft draft) async {
    last = draft;
    return ComplaintReceipt(caseNo: 128, createdAt: DateTime(2026, 12, 23, 9, 30), draft: draft);
  }
}

/// GPS อยู่ใกล้จุด MK-02-002
class FakeDeviceServices implements DeviceServices {
  FakeDeviceServices({this.photos = false});

  /// true = กล้องคืนรูป PNG 1x1
  final bool photos;

  @override
  Future<LatLng?> currentPosition() async => const LatLng(19.8411, 99.2111);

  @override
  Future<ComplaintPhoto?> pickPhoto({required bool camera}) async => photos
      ? ComplaintPhoto(base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='))
      : null;
}

/// บัญชีทดสอบ: admin@test / pass1234 (หัวหน้าฝ่าย + ผู้ดูแลระบบ)
class FakeAuthRepository implements AuthRepository {
  StaffAccount? signedIn;

  @override
  Future<StaffAccount?> current() async => signedIn;

  @override
  Future<StaffAccount> signIn(String email, String password) async {
    if (email == 'counter@test' && password == 'pass1234') {
      return signedIn = const StaffAccount(
        email: 'counter@test',
        displayName: 'สุดา',
        role: StaffRole.counter,
      );
    }
    if (email != 'admin@test' || password != 'pass1234') {
      throw const AuthFailure('อีเมลหรือรหัสผ่านไม่ถูกต้อง');
    }
    return signedIn = const StaffAccount(
      email: 'admin@test',
      displayName: 'กชพร วงศ์ใหญ่',
      role: StaffRole.supervisor,
      isAdmin: true,
    );
  }

  @override
  Future<void> signOut() async => signedIn = null;
}

/// ภาพรวมวันนี้: 2 รอบ (Day1 กำลังเก็บ, Day2 ขาดสัญญาณ 10 นาที), คำขอค้าง 1, เรื่องแจ้งใหม่ 2
class FakeSupervisorRepository implements SupervisorRepository {
  @override
  Future<SupervisorOverview> overview({DateTime? date}) async {
    final now = DateTime.now();
    return SupervisorOverview(
      date: DateTime(now.year, now.month, now.day),
      updatedAt: now,
      rounds: [
        RoundSummary(
          id: 'r1',
          routeCode: 'Day1',
          routeName: 'วันที่ 1',
          deviceId: 'abcdef123',
          startedAt: now.subtract(const Duration(hours: 1)),
          total: 200,
          collected: 150,
          lastSeen: now,
          truck: TruckPosition(const LatLng(19.84, 99.21), now),
        ),
        RoundSummary(
          id: 'r2',
          routeCode: 'Day2',
          routeName: 'วันที่ 2',
          deviceId: '999999',
          startedAt: now.subtract(const Duration(hours: 2)),
          total: 100,
          collected: 50,
          failed: 3,
          lastSeen: now.subtract(const Duration(minutes: 10)),
        ),
      ],
      bins: const [],
      failedTotal: 3,
      topFailedReason: 'เข้าไม่ถึง',
      pendingRequests: 1,
      oldestRequestAt: now.subtract(const Duration(days: 2, hours: 1)),
      newComplaints: 2,
      incidents: [
        TruckIncident(
          id: 'i1',
          kind: 'รถเสีย',
          plate: '82-1234',
          nearBin: 'D2-003',
          pause: true,
          createdAt: now.subtract(const Duration(minutes: 5)),
          acknowledgedAt: acked.contains('i1') ? now : null,
        ),
      ],
    );
  }

  final acked = <String>[];

  @override
  Future<void> acknowledgeIncident(String id) async => acked.add(id);
}

/// เรื่องแจ้ง 2 เรื่อง: #0001 ใหม่ (หมู่ 6), #0002 แก้ไขแล้ว
class FakeComplaintAdminRepository implements ComplaintAdminRepository {
  final calls = <String>[];
  late List<ComplaintRecord> items = [
    ComplaintRecord(
      id: 'c1',
      caseNo: 1,
      type: ComplaintType.litter,
      status: ComplaintStatus.newCase,
      createdAt: DateTime.now(),
      detail: 'ถุงขยะกองหน้าวัด',
      place: 'วันที่ 2 · ใกล้จุด MK-02-003 (12 ม.)',
      villageNo: '6',
      siteAddress: 'หน้าวัดแม่คะ',
      reporter: 'สมศรี ใจดี',
      phone: '0812345678',
      citizenId: '1101700203450',
    ),
    ComplaintRecord(
      id: 'c2',
      caseNo: 2,
      type: ComplaintType.brokenBin,
      status: ComplaintStatus.resolved,
      createdAt: DateTime(2026, 11, 27, 8, 40),
      channel: 'counter',
    ),
  ];

  @override
  Future<List<ComplaintRecord>> list() async => items;

  @override
  Future<Map<String, String>> photoUrls(List<String> paths) async => const {};

  @override
  Future<void> assign(String id, String routeCode, String? note) async =>
      calls.add('assign $id $routeCode $note');

  @override
  Future<void> resolve(String id, String? note) async => calls.add('resolve $id $note');
}

/// คำขอแก้ตำแหน่ง: T05 ย้าย ~14 ม. (GPS ±4), T118 ย้าย ~3 ม. (GPS ±8 = น้อยกว่าความคลาดเคลื่อน)
class FakeLocationRequestRepository implements LocationRequestRepository {
  final calls = <String>[];

  @override
  Future<List<LocationRequest>> list({required bool pending}) async {
    if (!pending) return const [];
    final now = DateTime.now();
    return [
      LocationRequest(
        id: 'q1',
        binCode: 'T05',
        binSeq: 5,
        routeCode: 'TEST',
        routeName: 'เส้นทางทดลอง',
        current: const LatLng(19.84, 99.21),
        reported: const LatLng(19.840127, 99.21),
        accuracy: 4,
        status: 'pending',
        createdAt: now,
      ),
      LocationRequest(
        id: 'q2',
        binCode: 'T118',
        binSeq: 118,
        routeCode: 'Day1',
        routeName: 'วันที่ 1',
        villageMoo: '1',
        current: const LatLng(19.85, 99.22),
        reported: const LatLng(19.850027, 99.22),
        accuracy: 8,
        status: 'pending',
        createdAt: now,
      ),
    ];
  }

  @override
  Future<void> approve(String id, {LatLng? adjusted}) async => calls.add('approve $id ${adjusted != null}');

  @override
  Future<void> reject(String id) async => calls.add('reject $id');
}

/// เส้นทาง Day2 มี 4 จุด เรียงสลับกันอยู่ (MK-02-003 อยู่ไกลสุดแต่ลำดับ 2)
class FakeRouteAdminRepository implements RouteAdminRepository {
  final calls = <String>[];
  BinDraft? last;

  @override
  Future<List<RouteInfo>> routes() async => const [
        RouteInfo(code: 'Day1', name: 'วันที่ 1', villages: '1, 13, 10', active: 206, mooConfirmed: 206),
        RouteInfo(code: 'Day2', name: 'วันที่ 2', villages: '6, 14, 9', active: 4, mooConfirmed: 1),
        RouteInfo(code: 'TEST', name: 'เส้นทางทดลอง', active: 43),
      ];

  @override
  Future<List<BinRecord>> bins(String routeCode) async => const [
        BinRecord(id: 'b1', code: 'MK-02-001', seq: 1, position: LatLng(19.800, 99.200), villageMoo: '6'),
        BinRecord(id: 'b3', code: 'MK-02-003', seq: 2, position: LatLng(19.803, 99.200), villageMooGuess: '6'),
        BinRecord(id: 'b2', code: 'MK-02-002', seq: 3, position: LatLng(19.801, 99.200), villageMooGuess: '6'),
        BinRecord(id: 'b4', code: 'MK-02-004', seq: 4, position: LatLng(19.802, 99.200), active: false, hasBin: false),
      ];

  @override
  Future<List<String>> villages() async => [for (var i = 1; i <= 15; i++) '$i'];

  @override
  Future<String> save(BinDraft d) async {
    last = d;
    calls.add('save ${d.id ?? 'new'} ${d.routeCode} ${d.code} moo=${d.villageMoo} note=${d.note} after=${d.afterSeq}');
    return d.id ?? 'new-id';
  }

  @override
  Future<void> delete(String binId, String reason) async => calls.add('delete $binId $reason');

  @override
  Future<int> reorder(String routeCode, List<String> binIds) async {
    calls.add('reorder $routeCode ${binIds.join(',')}');
    return 2;
  }

  @override
  Future<List<BinEdit>> history(String binId) async => [
        BinEdit(action: 'move', createdAt: DateTime(2026, 12, 23, 9), by: 'หัวหน้าฝ่าย (ทดสอบ)', moveM: 14),
      ];
}

/// รายงาน: 2 รอบ เก็บ 180/200 · หมู่ 6 เก็บ 80% แจ้ง 3 · หมู่ 14 เก็บ 100%
class FakeReportRepository implements ReportRepository {
  final calls = <String>[];

  @override
  Future<SupervisorReport> report(DateTime from, DateTime to, {String? route}) async {
    calls.add('report ${route ?? 'all'}');
    return SupervisorReport(
      from: from,
      to: to,
      route: route,
      rounds: 2,
      roundsEnded: 2,
      avgMinutes: 222,
      expected: 200,
      collected: 180,
      skipped: 15,
      failed: 5,
      requestsApproved: 4,
      avgPinErrorM: 9.84,
      reasons: const [ReasonCount('เข้าไม่ถึง', 12), ReasonCount('ไม่มีขยะ', 8)],
      perRoute: const [RouteReport(code: 'Day2', name: 'วันที่ 2', rounds: 2, expected: 200, collected: 180)],
      villages: const [
        VillageReport(moo: '6', name: 'บ้านแม่คะ', expected: 100, collected: 80, complaints: 3),
        VillageReport(moo: '14', expected: 100, collected: 100, complaints: 0),
      ],
      roundRows: [
        RoundRow(route: 'Day2', startedAt: DateTime(2026, 12, 20, 5), expected: 100, collected: 90, skipped: 8, failed: 2),
      ],
    );
  }
}

/// รถ 2 คัน: 82-1234 ผูกแล้วออนไลน์, 82-5678 ยังไม่ผูก
class FakeAdminRepository implements AdminRepository {
  final calls = <String>[];
  AppSettings saved = AppSettings.defaults;
  String? token;

  @override
  Future<AppSettings> settings() async => saved;

  @override
  Future<void> saveSettings(AppSettings s) async {
    saved = s;
    calls.add('settings radius=${s.alertRadiusM} reasons=${s.failReasons.length}');
  }

  @override
  Future<List<Vehicle>> vehicles() async => [
        Vehicle(id: 'v1', plate: '82-1234', deviceId: 'd1', deviceModel: 'RMX3521', lastSeen: DateTime.now()),
        Vehicle(
          id: 'v2',
          plate: '82-5678',
          pairToken: token,
          pairExpires: token == null ? null : DateTime.now().add(const Duration(minutes: 10)),
        ),
      ];

  @override
  Future<void> saveVehicle({String? id, required String plate, String? note}) async => calls.add('add $plate');

  @override
  Future<void> newPairToken(String vehicleId) async {
    token = 'AB12CD34';
    calls.add('qr $vehicleId');
  }

  @override
  Future<void> unpair(String vehicleId) async => calls.add('unpair $vehicleId');

  @override
  Future<Schedule> schedule(DateTime from, DateTime to) async => Schedule(
        anchor: DateTime(2026, 11, 30),
        routes: const ['Day1', 'Day2', 'Day3', 'Day4', 'Day5'],
        startTime: '03:00',
        workWeekdays: workWeekdays,
        days: [
          for (var i = 0; i < 7; i++)
            () {
              final day = from.add(Duration(days: i));
              if (!workWeekdays.contains(day.weekday)) return ScheduleDay(day: day, off: true);
              if (day.weekday == 1) {
                // วันจันทร์เป็นวันหยุดราชการ → Day1 ไปเก็บต่อวันอังคาร
                return ScheduleDay(day: day, holiday: true, holidayName: 'ทดสอบ', deferred: [
                  DeferredJob(vehicleKey: 'v1', route: 'Day1', toDay: day.add(const Duration(days: 1))),
                ]);
              }
              return ScheduleDay(day: day, jobs: [
                ScheduleJob(
                  vehicleKey: 'v1',
                  plate: '82-1234',
                  route: 'Day${i % 5 + 1}',
                  makeupRoute: day.weekday == 2 ? 'Day1' : null,
                  makeupFor: day.weekday == 2 ? day.subtract(const Duration(days: 1)) : null,
                ),
              ]);
            }(),
        ],
      );

  List<int> workWeekdays = [1, 2, 3, 4, 5];

  @override
  Future<void> setHoliday(DateTime day, {String? name, required bool on}) async =>
      calls.add('holiday ${day.day} $on ${name ?? ''}');

  @override
  Future<void> setOverride(DateTime day, String vehicleKey, String? route) async =>
      calls.add('override ${day.day} $vehicleKey $route');

  @override
  Future<void> saveScheduleConfig({required DateTime anchor, required String startTime, List<int>? workWeekdays}) async =>
      calls.add('rotation ${anchor.day} $startTime${workWeekdays == null ? '' : ' $workWeekdays'}');

  @override
  Future<List<EditLogEntry>> recentEdits() async => [
        EditLogEntry(
          edit: BinEdit(action: 'delete', createdAt: DateTime(2026, 12, 24, 9), by: 'กชพร', reason: 'ปักซ้ำ'),
          binCode: 'MK-02-010',
          routeCode: 'Day2',
        ),
      ];
}

/// เปิดแอปในเทสต์ พร้อมค่าที่จำไว้ในเครื่อง (ถ้ามี)
/// มือถือประจำรถปลอม: รหัสถูกคือ 82-1234 / ABCD1234
class FakeTruckRepository implements TruckRepository {
  final calls = <String>[];

  /// ผลของ session(): null = ถูกยกเลิก, throwOffline = จำลองไม่มีเน็ต
  TruckVehicle? sessionResult = const TruckVehicle(id: 'v1', plate: '82-1234');
  bool throwOffline = false;

  @override
  Future<TruckVehicle> pairWithToken(String token) async {
    calls.add('token $token');
    if (token != 'ABCD1234') throw const TruckPairException('QR ไม่ถูกต้องหรือหมดอายุ');
    return const TruckVehicle(id: 'v1', plate: '82-1234');
  }

  @override
  Future<TruckVehicle> pairWithCode(String plate, String code) async {
    calls.add('code $plate $code');
    if (plate != '82-1234' || code.toUpperCase() != 'ABCD1234') {
      throw const TruckPairException('ทะเบียนหรือรหัสไม่ถูกต้อง');
    }
    return const TruckVehicle(id: 'v1', plate: '82-1234');
  }

  /// โหลดข้อมูลเส้นทางไม่ได้ (จำลองไม่มีสัญญาณ)
  bool bundleOffline = false;

  /// ข้อมูลรอบเก็บที่ส่งขึ้นเซิร์ฟเวอร์แล้ว
  final synced = <Map<String, dynamic>>[];

  /// ส่งข้อมูลรอบเก็บไม่ได้ (จำลองไม่มีสัญญาณ)
  bool syncOffline = false;

  /// รอบที่มีอยู่บนเซิร์ฟเวอร์ (จำลองติดตั้งแอปใหม่แล้วกลับมาเก็บต่อ)
  Map<String, dynamic>? serverRound;

  /// งานแก้ไขปัญหาที่มอบหมาย (M11)
  List<RepairJob> repairs = [];

  /// งานที่ปิดแล้ว: (id, หมายเหตุ, จำนวนรูป)
  final resolved = <(String, String?, int)>[];

  @override
  Future<List<RepairJob>> repairJobs() async => repairs;

  @override
  Future<void> resolveRepair(String id, {String? note, required List<ComplaintPhoto> photos}) async {
    if (syncOffline) throw Exception('offline');
    resolved.add((id, note, photos.length));
    repairs = [for (final r in repairs) if (r.id != id) r];
  }

  @override
  Future<void> sync(List<Map<String, dynamic>> ops) async {
    if (syncOffline) throw Exception('offline');
    synced.addAll(ops);
  }

  @override
  Future<Map<String, dynamic>?> roundState(String route, DateTime workDate, DateTime? makeupFor) async =>
      serverRound;

  /// วันนี้เป็นวันหยุดราชการ (Day2 ของวันนี้ไปเก็บต่อพรุ่งนี้)
  bool todayHoliday = false;

  /// วันนี้ไม่ใช่วันทำงาน (ศุกร์/อาทิตย์)
  bool todayOff = false;

  /// วันนี้มีรอบค้างจากวันหยุดเมื่อวาน (Day1) ต้องเก็บต่อ
  bool todayMakeup = false;

  /// เก็บของวันนี้ (Day2) เสร็จแล้ว
  bool todayDone = false;

  @override
  Future<TruckBundle> downloadBundle() async {
    calls.add('bundle');
    if (bundleOffline) throw Exception('offline');
    final now = DateTime.now();
    String d(int offset) {
      final t = DateTime(now.year, now.month, now.day).add(Duration(days: offset));
      return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
    }

    Map<String, dynamic> job(int offset, String route, {String? makeup, int? makeupFor}) => {
          'day': d(offset),
          'holiday': false,
          'jobs': [
            {
              'vehicle_key': 'v1',
              'plate': '82-1234',
              'route': route,
              'override': false,
              if (makeup != null) 'makeup': {'route': makeup, 'for_day': d(makeupFor!)},
            },
          ],
        };
    final json = {
      'vehicle': {'id': 'v1', 'plate': '82-1234'},
      'settings': {'gps_accept_m': 30},
      'routes': [
        {
          'code': 'Day1',
          'name': 'วันที่ 1',
          'villages': '1, 13, 10',
          'bins': [
            {'id': 'b1', 'code': 'D1-001', 'seq': 1, 'lat': 18.3, 'lng': 99.5},
            {'id': 'b2', 'code': 'D1-002', 'seq': 2, 'lat': 18.31, 'lng': 99.51, 'village_moo': '5'},
          ],
        },
        {
          'code': 'Day2',
          'name': 'วันที่ 2',
          'villages': '6, 14, 9',
          'bins': [
            // D2-001 กับ D2-002 ห่างกันราว 6 ม. (เก็บพร้อมกันเป็นกลุ่มได้) D2-003 อยู่ไกลออกไป
            {'id': 'b21', 'code': 'D2-001', 'seq': 1, 'lat': 18.40, 'lng': 99.40},
            {'id': 'b22', 'code': 'D2-002', 'seq': 2, 'lat': 18.40005, 'lng': 99.40002},
            {'id': 'b23', 'code': 'D2-003', 'seq': 3, 'lat': 18.41, 'lng': 99.41},
          ],
        },
        {
          'code': 'Day3',
          'name': 'วันที่ 3',
          'bins': [
            {'id': 'b3', 'code': 'D3-001', 'seq': 1, 'lat': 18.2, 'lng': 99.4},
          ],
        },
        {
          'code': 'TEST',
          'name': 'ทดลอง',
          'bins': [
            {'id': 't1', 'code': 'T01', 'seq': 1, 'lat': 18.6, 'lng': 99.6},
          ],
        },
      ],
      'schedule': {
        'anchor': '2026-12-01',
        'routes': ['Day1', 'Day2', 'Day3'],
        'start_time': '03:00',
        'days': [
          job(-2, 'Day1'),
          job(-1, 'Day3'),
          if (todayHoliday)
            {
              'day': d(0),
              'holiday': true,
              'holiday_name': 'วันหยุดทดสอบ',
              'jobs': [],
              'deferred': [
                {'vehicle_key': 'v1', 'route': 'Day2', 'to_day': d(1)},
              ],
            }
          else if (todayOff)
            {'day': d(0), 'off': true, 'jobs': []}
          else if (todayMakeup)
            job(0, 'Day2', makeup: 'Day1', makeupFor: -1)
          else
            job(0, 'Day2'),
          if (todayHoliday) job(1, 'Day3', makeup: 'Day2', makeupFor: 0) else job(1, 'Day3'),
          job(2, 'Day1'),
          {'day': d(3), 'off': true, 'jobs': []},
          job(4, 'TEST'),
        ],
      },
      'progress': [
        {'day': d(-2), 'route': 'Day1', 'total': 2, 'collected': 2, 'ended': true},
        if (todayDone) {'day': d(0), 'route': 'Day2', 'total': 0, 'collected': 0, 'ended': true},
      ],
    };
    await AppPrefs.instance.setTruckBundle(jsonEncode(json), now);
    return TruckBundle.fromJson(json, now);
  }

  @override
  Future<TruckVehicle?> session() async {
    calls.add('session');
    if (throwOffline) throw Exception('offline');
    return sessionResult;
  }
}

/// ผลตรวจในเครื่องปลอม (ค่าเริ่มต้นผ่านทุกข้อ)
class FakeTruckChecks implements TruckChecks {
  bool screenOn = false;

  @override
  Future<void> keepScreenOn(bool on) async => screenOn = on;

  LocationAccess access = LocationAccess.granted;
  bool gps = true;
  double? accuracy = 4;
  (int, bool) batteryValue = (84, false);
  int openedSettings = 0;

  @override
  Future<LocationAccess> locationAccess({bool request = false}) async {
    if (request && access == LocationAccess.denied) access = LocationAccess.granted;
    return access;
  }

  @override
  Future<bool> gpsEnabled() async => gps;

  @override
  Future<double?> gpsAccuracy() async => accuracy;

  @override
  Future<(int, bool)> battery() async => batteryValue;

  @override
  Future<void> openLocationSettings() async => openedSettings++;

  @override
  Future<void> openAppSettings() async => openedSettings++;

  final _fixes = StreamController<GpsFix>.broadcast();

  @override
  Stream<GpsFix> positions() => _fixes.stream;

  /// จำลองตำแหน่งรถ
  void emit(double lat, double lng, {double accuracy = 4}) =>
      _fixes.add(GpsFix(lat: lat, lng: lng, accuracy: accuracy, at: DateTime.now()));
}

Future<(ThemeController, FakeCitizenRepository, FakeComplaintRepository)> pumpWasteTrack(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  FakeTruckRepository? truck,
  FakeTruckChecks? checks,
  String? qr,
  bool photos = false,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  await AppPrefs.load();
  final repo = FakeCitizenRepository();
  final complaints = FakeComplaintRepository();
  AppServices.instance = AppServices(
    citizen: repo,
    complaints: complaints,
    device: FakeDeviceServices(photos: photos),
    auth: FakeAuthRepository(),
    supervisor: FakeSupervisorRepository(),
    complaintAdmin: FakeComplaintAdminRepository(),
    locationRequests: FakeLocationRequestRepository(),
    routeAdmin: FakeRouteAdminRepository(),
    reports: FakeReportRepository(),
    admin: FakeAdminRepository(),
    truck: truck ?? FakeTruckRepository(),
    truckChecks: checks ?? FakeTruckChecks(),
    scanQr: (_) async => qr,
    showMap: false,
  );
  final controller = ThemeController(ThemeMode.dark);
  await tester.pumpWidget(const SizedBox()); // เริ่มใหม่ทุกครั้ง ไม่ใช้ state ของแอปก่อนหน้า
  await tester.pumpWidget(WasteTrackApp(themeController: controller));
  await tester.pumpAndSettle();
  return (controller, repo, complaints);
}

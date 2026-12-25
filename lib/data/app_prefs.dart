import 'package:shared_preferences/shared_preferences.dart';

/// บทบาทที่เลือกไว้ที่หน้าแรก (เลือกครั้งเดียว แอปจำไว้)
enum AppRole { citizen, staff, truck }

/// ค่าที่จำไว้ในเครื่อง
class AppPrefs {
  AppPrefs._(this._p);

  static AppPrefs? _instance;
  static AppPrefs get instance => _instance!;

  final SharedPreferences _p;

  static Future<AppPrefs> load() async {
    return _instance = AppPrefs._(await SharedPreferences.getInstance());
  }

  AppRole? get role => switch (_p.getString('role')) {
        'citizen' => AppRole.citizen,
        'staff' => AppRole.staff,
        'truck' => AppRole.truck,
        _ => null,
      };

  Future<void> setRole(AppRole? r) async {
    if (r == null) {
      await _p.remove('role');
    } else {
      await _p.setString('role', r.name);
    }
  }

  /// วันเก็บ (เส้นทาง) ที่ประชาชนเลือกดู เช่น 'Day2'
  String? get citizenRoute => _p.getString('citizen_route');
  Future<void> setCitizenRoute(String code) => _p.setString('citizen_route', code);

  /// อีเมลเจ้าหน้าที่ที่ล็อกอินครั้งก่อน (ไม่เก็บรหัสผ่าน)
  String? get staffEmail => _p.getString('staff_email');
  Future<void> setStaffEmail(String v) => _p.setString('staff_email', v);

  /// ข้อมูลผู้แจ้งที่กรอกครั้งก่อน (ไม่เก็บเลขบัตรประชาชนไว้ในเครื่อง)
  String? reporterField(String key) => _p.getString('reporter_$key');
  Future<void> setReporterField(String key, String value) => value.isEmpty
      ? _p.remove('reporter_$key').then((_) {})
      : _p.setString('reporter_$key', value).then((_) {});

  /// มือถือประจำรถ: รหัสเครื่อง (สุ่มครั้งแรก) และรถที่ผูกอยู่
  String? get truckDeviceId => _p.getString('truck_device_id');
  Future<void> setTruckDeviceId(String v) => _p.setString('truck_device_id', v);
  String? get truckVehicleId => _p.getString('truck_vehicle_id');
  String? get truckPlate => _p.getString('truck_plate');
  Future<void> setTruckVehicle(String? id, String? plate) async {
    if (id == null) {
      await _p.remove('truck_vehicle_id');
      await _p.remove('truck_plate');
    } else {
      await _p.setString('truck_vehicle_id', id);
      await _p.setString('truck_plate', plate ?? '');
    }
  }

  /// ชุดข้อมูลเส้นทางของรถที่โหลดเก็บไว้ (JSON) และเวลาที่โหลด
  String? get truckBundleJson => _p.getString('truck_bundle');
  DateTime? get truckBundleAt {
    final v = _p.getString('truck_bundle_at');
    return v == null ? null : DateTime.tryParse(v);
  }

  Future<void> setTruckBundle(String json, DateTime at) async {
    await _p.setString('truck_bundle', json);
    await _p.setString('truck_bundle_at', at.toIso8601String());
  }

  /// ข้อมูลรอบเก็บที่ยังส่งไม่ได้ (คิวออฟไลน์ แต่ละรายการเป็น JSON)
  List<String> get truckPending => _p.getStringList('truck_pending') ?? const [];
  Future<void> setTruckPending(List<String> v) => _p.setStringList('truck_pending', v).then((_) {});
  int get truckPendingCount => truckPending.length;

  /// รอบเก็บในเครื่อง 7 วันล่าสุด (JSON)
  String? get truckRounds => _p.getString('truck_rounds');
  Future<void> setTruckRounds(String v) => _p.setString('truck_rounds', v).then((_) {});

  /// งานที่เลือกใน M13 (JSON พร้อมวันที่ ใช้ได้เฉพาะวันนั้น)
  String? get truckChoice => _p.getString('truck_choice');
  Future<void> setTruckChoice(String? v) =>
      v == null ? _p.remove('truck_choice').then((_) {}) : _p.setString('truck_choice', v).then((_) {});
}

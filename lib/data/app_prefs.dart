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

  /// หมู่บ้านที่ประชาชนเลือกดู
  String? get citizenMoo => _p.getString('citizen_moo');
  Future<void> setCitizenMoo(String moo) => _p.setString('citizen_moo', moo);
}

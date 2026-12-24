import 'backend.dart';
import 'route_admin_repository.dart';

/// S12 · ค่าที่มือถือประจำรถทุกเครื่องใช้ (มีผลตั้งแต่รอบถัดไป)
class AppSettings {
  const AppSettings({
    this.alertRadiusM = 20,
    this.lookaheadPoints = 3,
    this.groupRadiusM = 8,
    this.gpsAcceptM = 30,
    this.requestMinAccuracyM = 10,
    this.failReasons = defaultReasons,
  });

  static const defaultReasons = ['ไม่มีขยะ', 'เข้าไม่ถึง / รถเข้าไม่ได้', 'ถังเสียหาย', 'อื่น ๆ'];
  static const defaults = AppSettings();

  final int alertRadiusM;
  final int lookaheadPoints;
  final int groupRadiusM;
  final int gpsAcceptM;
  final int requestMinAccuracyM;
  final List<String> failReasons;

  AppSettings copyWith({
    int? alertRadiusM,
    int? lookaheadPoints,
    int? groupRadiusM,
    int? gpsAcceptM,
    int? requestMinAccuracyM,
    List<String>? failReasons,
  }) =>
      AppSettings(
        alertRadiusM: alertRadiusM ?? this.alertRadiusM,
        lookaheadPoints: lookaheadPoints ?? this.lookaheadPoints,
        groupRadiusM: groupRadiusM ?? this.groupRadiusM,
        gpsAcceptM: gpsAcceptM ?? this.gpsAcceptM,
        requestMinAccuracyM: requestMinAccuracyM ?? this.requestMinAccuracyM,
        failReasons: failReasons ?? this.failReasons,
      );

  Map<String, dynamic> toJson() => {
        'alert_radius_m': alertRadiusM,
        'lookahead_points': lookaheadPoints,
        'group_radius_m': groupRadiusM,
        'gps_accept_m': gpsAcceptM,
        'request_min_accuracy_m': requestMinAccuracyM,
        'fail_reasons': failReasons,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    int i(String k, int d) => (j[k] as num?)?.toInt() ?? d;
    return AppSettings(
      alertRadiusM: i('alert_radius_m', 20),
      lookaheadPoints: i('lookahead_points', 3),
      groupRadiusM: i('group_radius_m', 8),
      gpsAcceptM: i('gps_accept_m', 30),
      requestMinAccuracyM: i('request_min_accuracy_m', 10),
      failReasons: [for (final r in (j['fail_reasons'] as List? ?? defaultReasons)) '$r'],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettings && '${other.toJson()}' == '${toJson()}';

  @override
  int get hashCode => '${toJson()}'.hashCode;
}

/// S11 · รถ 1 คันกับมือถือประจำรถ 1 เครื่อง
class Vehicle {
  const Vehicle({
    required this.id,
    required this.plate,
    this.note,
    this.deviceId,
    this.deviceModel,
    this.osVersion,
    this.appVersion,
    this.pairToken,
    this.pairExpires,
    this.lastSeen,
  });

  final String id;
  final String plate;
  final String? note;
  final String? deviceId;
  final String? deviceModel;
  final String? osVersion;
  final String? appVersion;
  final String? pairToken;
  final DateTime? pairExpires;
  final DateTime? lastSeen;

  static const onlineWithin = Duration(minutes: 5);

  bool get isPaired => deviceId != null;
  bool isOnline(DateTime now) => lastSeen != null && now.difference(lastSeen!) <= onlineWithin;

  /// ข้อความใน QR ที่มือถือประจำรถสแกน (หน้า M1)
  String? get pairPayload => pairToken == null ? null : 'WT1:$pairToken';

  factory Vehicle.fromJson(Map<String, dynamic> j) {
    DateTime? t(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();
    return Vehicle(
      id: j['id'] as String,
      plate: j['plate'] as String,
      note: j['note'] as String?,
      deviceId: j['device_id'] as String?,
      deviceModel: j['device_model'] as String?,
      osVersion: j['os_version'] as String?,
      appVersion: j['app_version'] as String?,
      pairToken: j['pair_token'] as String?,
      pairExpires: t(j['pair_expires']),
      lastSeen: t(j['last_seen']),
    );
  }
}

/// ประวัติการแก้ไขทั้งระบบหนึ่งรายการ
class EditLogEntry {
  const EditLogEntry({required this.edit, required this.binCode, required this.routeCode});
  final BinEdit edit;
  final String binCode;
  final String routeCode;
}

abstract class AdminRepository {
  Future<AppSettings> settings();
  Future<void> saveSettings(AppSettings s);
  Future<List<Vehicle>> vehicles();
  Future<void> saveVehicle({String? id, required String plate, String? note});
  Future<void> newPairToken(String vehicleId);
  Future<void> unpair(String vehicleId);
  Future<List<EditLogEntry>> recentEdits();
}

class SupabaseAdminRepository implements AdminRepository {
  @override
  Future<AppSettings> settings() async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final row = await Backend.client.from('app_settings').select('data').eq('id', 1).maybeSingle();
    return row == null ? AppSettings.defaults : AppSettings.fromJson(Map<String, dynamic>.from(row['data'] as Map));
  }

  @override
  Future<void> saveSettings(AppSettings s) async {
    await Backend.client.rpc('save_app_settings', params: {'p': s.toJson()});
  }

  @override
  Future<List<Vehicle>> vehicles() async {
    final res = await Backend.client.rpc('supervisor_vehicles');
    return [for (final v in (res as List? ?? const [])) Vehicle.fromJson(Map<String, dynamic>.from(v as Map))];
  }

  @override
  Future<void> saveVehicle({String? id, required String plate, String? note}) async {
    await Backend.client.rpc('save_vehicle', params: {
      'p': {if (id != null) 'id': id, 'plate': plate, 'note': note},
    });
  }

  @override
  Future<void> newPairToken(String vehicleId) async {
    await Backend.client.rpc('new_pair_token', params: {'p_vehicle': vehicleId});
  }

  @override
  Future<void> unpair(String vehicleId) async {
    await Backend.client.rpc('unpair_vehicle', params: {'p_vehicle': vehicleId});
  }

  @override
  Future<List<EditLogEntry>> recentEdits() async {
    final res = await Backend.client.rpc('recent_bin_edits', params: {'p_limit': 200});
    return [
      for (final e in (res as List? ?? const []))
        EditLogEntry(
          edit: BinEdit.fromJson(Map<String, dynamic>.from(e as Map)),
          binCode: e['bin_code'] as String,
          routeCode: e['route_code'] as String,
        ),
    ];
  }
}

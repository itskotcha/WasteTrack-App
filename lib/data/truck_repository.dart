import 'dart:convert';
import 'dart:math';

import 'package:battery_plus/battery_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_version.dart';
import 'admin_repository.dart';
import 'complaint_repository.dart';
import 'round_engine.dart';
import 'app_prefs.dart';

/// รถที่เครื่องนี้ผูกอยู่
class TruckVehicle {
  const TruckVehicle({required this.id, required this.plate});

  final String id;
  final String plate;

  static TruckVehicle fromJson(Map<String, dynamic> j) =>
      TruckVehicle(id: j['vehicle_id'] as String, plate: j['plate'] as String);
}

/// จุดเก็บในชุดข้อมูลของรถ
class TruckBin {
  const TruckBin({
    required this.id,
    required this.code,
    required this.seq,
    required this.lat,
    required this.lng,
    this.hasBin = true,
    this.note,
    this.villageMoo,
  });

  final String id;
  final String code;
  final int seq;
  final double lat;
  final double lng;
  final bool hasBin;
  final String? note;
  final String? villageMoo;

  /// รับได้ทั้งตัวเลขและข้อความ (คอลัมน์หมู่ในฐานข้อมูลเป็นข้อความ เช่น '5')
  static num? _num(Object? v) => v is num ? v : num.tryParse('${v ?? ''}'.trim());

  static TruckBin fromJson(Map<String, dynamic> j) => TruckBin(
        id: '${j['id']}',
        code: '${j['code']}',
        seq: _num(j['seq'])?.toInt() ?? 0,
        lat: _num(j['lat'])!.toDouble(),
        lng: _num(j['lng'])!.toDouble(),
        hasBin: j['has_bin'] != false,
        note: j['note'] as String?,
        villageMoo: j['village_moo']?.toString(),
      );
}

class TruckRoute {
  const TruckRoute({required this.code, required this.name, this.villages, this.bins = const []});
  final String code;
  final String name;
  final String? villages;
  final List<TruckBin> bins;

  static TruckRoute fromJson(Map<String, dynamic> j) => TruckRoute(
        code: j['code'] as String,
        name: j['name'] as String,
        villages: j['villages'] as String?,
        bins: [for (final b in (j['bins'] as List? ?? const [])) TruckBin.fromJson(Map<String, dynamic>.from(b as Map))],
      );
}

/// ความคืบหน้าของรอบที่เก็บไปแล้ว (นับตามวันที่เป็นงาน ถ้าทำแทนวันอื่น makeupOn คือวันที่ทำจริง)
class DayProgress {
  const DayProgress({
    required this.day,
    required this.route,
    required this.total,
    this.collected = 0,
    this.failed = 0,
    this.skipped = 0,
    this.ended = false,
    this.makeupOn,
  });

  final DateTime day;
  final String route;
  final int total;
  final int collected;
  final int failed;
  final int skipped;
  final bool ended;
  final DateTime? makeupOn;

  int get done => collected + failed + skipped;
  bool get complete => ended || (total > 0 && done >= total);

  static DayProgress fromJson(Map<String, dynamic> j) => DayProgress(
        day: DateTime.parse(j['day'] as String),
        route: j['route'] as String,
        total: (j['total'] as num?)?.toInt() ?? 0,
        collected: (j['collected'] as num?)?.toInt() ?? 0,
        failed: (j['failed'] as num?)?.toInt() ?? 0,
        skipped: (j['skipped'] as num?)?.toInt() ?? 0,
        ended: j['ended'] == true,
        makeupOn: j['makeup_on'] == null ? null : DateTime.parse(j['makeup_on'] as String),
      );
}

/// ข้อมูลที่รถเก็บไว้ในเครื่อง (ใช้ได้ตอนไม่มีสัญญาณ): ค่าตั้ง เส้นทาง จุด และตารางงาน 14 วัน
class TruckBundle {
  const TruckBundle({
    required this.vehicleId,
    required this.plate,
    required this.settings,
    required this.routes,
    required this.schedule,
    required this.downloadedAt,
    this.progress = const [],
  });

  final String vehicleId;
  final String plate;
  final AppSettings settings;
  final List<TruckRoute> routes;
  final Schedule? schedule;
  final DateTime downloadedAt;
  final List<DayProgress> progress;

  TruckRoute? route(String code) {
    for (final r in routes) {
      if (r.code == code) return r;
    }
    return null;
  }

  int get binCount => routes.fold(0, (n, r) => n + r.bins.length);

  /// อัปเดตวันนี้หรือยัง (ข้อมูลเมื่อวานถือว่าเก่า)
  bool isFresh(DateTime now) =>
      downloadedAt.year == now.year && downloadedAt.month == now.month && downloadedAt.day == now.day;

  static TruckBundle fromJson(Map<String, dynamic> j, DateTime downloadedAt) {
    final v = Map<String, dynamic>.from(j['vehicle'] as Map);
    final s = j['settings'];
    final sch = j['schedule'];
    return TruckBundle(
      vehicleId: v['id'] as String,
      plate: v['plate'] as String,
      settings: s == null ? AppSettings.defaults : AppSettings.fromJson(Map<String, dynamic>.from(s as Map)),
      routes: [for (final r in (j['routes'] as List? ?? const [])) TruckRoute.fromJson(Map<String, dynamic>.from(r as Map))],
      schedule: sch == null ? null : Schedule.fromJson(Map<String, dynamic>.from(sch as Map)),
      downloadedAt: downloadedAt,
      progress: [
        for (final p in (j['progress'] as List? ?? const [])) DayProgress.fromJson(Map<String, dynamic>.from(p as Map)),
      ],
    );
  }

  /// ชุดข้อมูลที่เก็บไว้ในเครื่องล่าสุด (null ถ้ายังไม่เคยโหลด หรืออ่านไม่ได้)
  static TruckBundle? cached() {
    final raw = AppPrefs.instance.truckBundleJson;
    final at = AppPrefs.instance.truckBundleAt;
    if (raw == null || at == null) return null;
    try {
      return fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map), at);
    } catch (_) {
      return null;
    }
  }
}

/// M11 · งานแก้ไขปัญหาจากเรื่องแจ้งที่หัวหน้างานมอบหมาย
class RepairJob {
  const RepairJob({
    required this.id,
    required this.caseNo,
    required this.type,
    this.detail,
    this.place,
    this.siteAddress,
    this.villageNo,
    this.lat,
    this.lng,
    this.route,
    this.note,
    this.nearBin,
    this.photoCount = 0,
  });

  final String id;
  final int caseNo;
  final ComplaintType type;
  final String? detail;
  final String? place;
  final String? siteAddress;
  final String? villageNo;
  final double? lat;
  final double? lng;
  final String? route;

  /// ข้อความจากหัวหน้างานตอนมอบหมาย
  final String? note;
  final String? nearBin;
  final int photoCount;

  String get caseLabel => '#${caseNo.toString().padLeft(4, '0')}';

  /// "หมู่ 6 · หน้าวัดแม่คะ · ใกล้ T61"
  String get where => [
        if (villageNo != null && villageNo!.isNotEmpty) 'หมู่ $villageNo',
        if (siteAddress != null && siteAddress!.isNotEmpty) siteAddress!,
        if (nearBin != null) 'ใกล้ $nearBin',
      ].join(' · ');

  static RepairJob fromJson(Map<String, dynamic> j) => RepairJob(
        id: j['id'] as String,
        caseNo: (j['case_no'] as num).toInt(),
        type: ComplaintType.values.firstWhere((t) => t.value == j['type'], orElse: () => ComplaintType.other),
        detail: j['detail'] as String?,
        place: j['place'] as String?,
        siteAddress: j['site_address'] as String?,
        villageNo: j['village_no']?.toString(),
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        route: j['route'] as String?,
        note: j['note'] as String?,
        nearBin: j['near_bin'] as String?,
        photoCount: (j['photo_count'] as num?)?.toInt() ?? 0,
      );
}

/// อ่านข้อความจาก QR ของหน้า S11 (WT1:<รหัส 8 ตัว>) คืน null ถ้าไม่ใช่ QR ของแอป
String? pairTokenFromQr(String raw) {
  final m = RegExp(r'^WT1:([A-Za-z0-9]{6,12})$').firstMatch(raw.trim());
  return m?.group(1)!.toUpperCase();
}

/// ข้อผิดพลาดที่แสดงให้คนขับอ่านได้เลย
class TruckPairException implements Exception {
  const TruckPairException(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class TruckRepository {
  /// ผูกด้วยรหัสจาก QR
  Future<TruckVehicle> pairWithToken(String token);

  /// ผูกด้วยทะเบียน + รหัสที่กรอกเอง
  Future<TruckVehicle> pairWithCode(String plate, String code);

  /// เครื่องนี้ยังผูกกับรถอยู่ไหม (null = หัวหน้างานยกเลิกแล้ว)
  /// โยน error ถ้าออฟไลน์ ให้ผู้เรียกใช้ค่าที่จำไว้แทน
  Future<TruckVehicle?> session();

  /// โหลดชุดข้อมูลเส้นทางใหม่แล้วเก็บไว้ในเครื่อง
  Future<TruckBundle> downloadBundle();

  /// ส่งข้อมูลรอบเก็บ (start / event / pos / end) ส่งซ้ำได้
  Future<void> sync(List<Map<String, dynamic>> ops);

  /// M11 · งานแก้ไขปัญหาที่ยังไม่ปิด
  Future<List<RepairJob>> repairJobs();

  /// M12 · อัปโหลดรูปหลังแก้ไขแล้วปิดเรื่อง (ต้องมีสัญญาณ)
  Future<void> resolveRepair(String id, {String? note, required List<ComplaintPhoto> photos});

  /// รอบล่าสุดของเส้นทางนี้ในวันทำงานนี้บนเซิร์ฟเวอร์ (ใช้ต่อรอบหลังติดตั้งแอปใหม่) null = ยังไม่มี
  Future<Map<String, dynamic>?> roundState(String route, DateTime workDate, DateTime? makeupFor);
}

/// ผลตรวจสิทธิ์ตำแหน่ง
enum LocationAccess { granted, denied, deniedForever }

/// สิ่งที่ตรวจในเครื่องก่อนออกงาน (M2) แยกไว้เพื่อเทสต์ได้
abstract class TruckChecks {
  Future<LocationAccess> locationAccess({bool request = false});
  Future<bool> gpsEnabled();

  /// ความแม่น GPS ตอนนี้ (เมตร) หรือ null ถ้าหาตำแหน่งไม่ได้
  Future<double?> gpsAccuracy();

  /// แบตเตอรี่ (%) และกำลังชาร์จอยู่ไหม
  Future<(int, bool)> battery();

  Future<void> openLocationSettings();
  Future<void> openAppSettings();

  /// ตำแหน่งต่อเนื่องระหว่างเก็บ
  Stream<GpsFix> positions();

  /// กันจอดับระหว่างเก็บ (เปิดเมื่ออยู่หน้าแผนที่ ปิดเมื่อออก)
  Future<void> keepScreenOn(bool on);
}

/// รหัสประจำเครื่อง (สุ่มครั้งแรกแล้วจำไว้) และรุ่นเครื่อง
class DeviceIdentity {
  static String id() {
    final saved = AppPrefs.instance.truckDeviceId;
    if (saved != null) return saved;
    final r = Random.secure();
    final v = List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
    AppPrefs.instance.setTruckDeviceId(v);
    return v;
  }

  static Future<(String?, String?)> modelAndOs() async {
    try {
      final a = await DeviceInfoPlugin().androidInfo;
      return (a.model, 'Android ${a.version.release}');
    } catch (_) {
      return (null, null);
    }
  }
}

class SupabaseTruckRepository implements TruckRepository {
  SupabaseClient get _db => Supabase.instance.client;

  Future<TruckVehicle> _pair(String fn, Map<String, dynamic> params) async {
    final (model, os) = await DeviceIdentity.modelAndOs();
    try {
      final r = await _db.rpc(fn, params: {
        ...params,
        'p_device_id': DeviceIdentity.id(),
        'p_model': model,
        'p_os': os,
        'p_app': appVersion,
      });
      return TruckVehicle.fromJson(Map<String, dynamic>.from(r as Map));
    } on PostgrestException catch (e) {
      throw TruckPairException(e.message);
    } catch (_) {
      throw const TruckPairException('เชื่อมต่อไม่ได้ ตรวจสัญญาณอินเทอร์เน็ตแล้วลองใหม่');
    }
  }

  @override
  Future<TruckVehicle> pairWithToken(String token) => _pair('pair_device', {'p_token': token});

  @override
  Future<TruckVehicle> pairWithCode(String plate, String code) =>
      _pair('pair_device_code', {'p_plate': plate, 'p_code': code});

  @override
  Future<TruckBundle> downloadBundle() async {
    final r = await _db.rpc('truck_bundle', params: {'p_device_id': DeviceIdentity.id()});
    final now = DateTime.now();
    final map = Map<String, dynamic>.from(r as Map);
    final TruckBundle b;
    try {
      b = TruckBundle.fromJson(map, now);
    } catch (e) {
      debugPrint('truck_bundle อ่านข้อมูลไม่ได้: $e');
      rethrow;
    }
    await AppPrefs.instance.setTruckBundle(jsonEncode(map), now);
    return b;
  }

  @override
  Future<void> sync(List<Map<String, dynamic>> ops) async {
    await _db.rpc('truck_sync', params: {'p_device_id': DeviceIdentity.id(), 'p_ops': ops});
  }

  @override
  Future<List<RepairJob>> repairJobs() async {
    final r = await _db.rpc('truck_jobs', params: {'p_device_id': DeviceIdentity.id()});
    return [for (final j in (r as List? ?? const [])) RepairJob.fromJson(Map<String, dynamic>.from(j as Map))];
  }

  @override
  Future<void> resolveRepair(String id, {String? note, required List<ComplaintPhoto> photos}) async {
    final paths = <String>[];
    for (final p in photos) {
      final path = 'resolutions/$id/${newUuid()}.${p.extension}';
      await _db.storage.from('complaint-photos').uploadBinary(path, p.bytes);
      paths.add(path);
    }
    await _db.rpc('truck_resolve_complaint', params: {
      'p_device_id': DeviceIdentity.id(),
      'p_id': id,
      'p_note': note,
      'p_photos': paths,
    });
  }

  @override
  Future<Map<String, dynamic>?> roundState(String route, DateTime workDate, DateTime? makeupFor) async {
    String d(DateTime t) => '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
    final r = await _db.rpc('truck_round_state', params: {
      'p_device_id': DeviceIdentity.id(),
      'p_route': route,
      'p_work_date': d(workDate),
      'p_makeup_for': makeupFor == null ? null : d(makeupFor),
    });
    return r == null ? null : Map<String, dynamic>.from(r as Map);
  }

  @override
  Future<TruckVehicle?> session() async {
    final r = await _db.rpc('truck_session', params: {'p_device_id': DeviceIdentity.id(), 'p_app': appVersion});
    return r == null ? null : TruckVehicle.fromJson(Map<String, dynamic>.from(r as Map));
  }
}

class RealTruckChecks implements TruckChecks {
  @override
  Future<void> keepScreenOn(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (_) {}
  }

  @override
  Future<LocationAccess> locationAccess({bool request = false}) async {
    try {
      var p = await Geolocator.checkPermission();
      if (request && p == LocationPermission.denied) p = await Geolocator.requestPermission();
      return switch (p) {
        LocationPermission.always || LocationPermission.whileInUse => LocationAccess.granted,
        LocationPermission.deniedForever => LocationAccess.deniedForever,
        _ => LocationAccess.denied,
      };
    } catch (_) {
      return LocationAccess.denied;
    }
  }

  @override
  Future<bool> gpsEnabled() async {
    try {
      return await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<double?> gpsAccuracy() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 20),
        ),
      );
      return pos.accuracy;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<(int, bool)> battery() async {
    final b = Battery();
    try {
      final level = await b.batteryLevel;
      final state = await b.batteryState;
      return (level, state == BatteryState.charging || state == BatteryState.full);
    } catch (_) {
      return (100, false);
    }
  }

  @override
  Future<void> openLocationSettings() => Geolocator.openLocationSettings().then((_) {});

  @override
  Future<void> openAppSettings() => Geolocator.openAppSettings().then((_) {});

  @override
  Stream<GpsFix> positions() => Geolocator.getPositionStream(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 2,
          intervalDuration: const Duration(seconds: 1),
        ),
      ).map((p) => GpsFix(
            lat: p.latitude,
            lng: p.longitude,
            accuracy: p.accuracy,
            speed: p.speed < 0 ? null : p.speed,
            at: p.timestamp,
          ));
}

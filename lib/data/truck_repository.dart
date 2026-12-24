import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_version.dart';
import 'app_prefs.dart';

/// รถที่เครื่องนี้ผูกอยู่
class TruckVehicle {
  const TruckVehicle({required this.id, required this.plate});

  final String id;
  final String plate;

  static TruckVehicle fromJson(Map<String, dynamic> j) =>
      TruckVehicle(id: j['vehicle_id'] as String, plate: j['plate'] as String);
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
  Future<TruckVehicle?> session() async {
    final r = await _db.rpc('truck_session', params: {'p_device_id': DeviceIdentity.id(), 'p_app': appVersion});
    return r == null ? null : TruckVehicle.fromJson(Map<String, dynamic>.from(r as Map));
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'models.dart';

class RouteInfo {
  final String id;
  final String code;
  final String name;
  final String? villages;

  RouteInfo({required this.id, required this.code, required this.name, this.villages});

  factory RouteInfo.fromRow(Map<String, dynamic> r) => RouteInfo(
        id: r['id'] as String,
        code: r['code'] as String,
        name: r['name'] as String,
        villages: r['villages'] as String?,
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'code': code, 'name': name, 'villages': villages};
}

/// ติดต่อ Supabase
/// การเขียนทุกอย่างผ่านคิวในเครื่องก่อน ถ้าไม่มีสัญญาณ (เช่น หมู่ 4)
/// ข้อมูลจะค้างในคิวและส่งเองเมื่อกลับมามีสัญญาณ
class Repo {
  Repo._();
  static final Repo instance = Repo._();

  static const _kQueue = 'sync_queue';
  static const _kDevice = 'device_id';

  final _uuid = const Uuid();
  final ValueNotifier<int> pendingCount = ValueNotifier<int>(0);
  final ValueNotifier<bool> online = ValueNotifier<bool>(true);

  List<Map<String, dynamic>> _queue = [];
  bool _flushing = false;
  Timer? _timer;
  late SharedPreferences _sp;
  late String deviceId;

  SupabaseClient get _db => Supabase.instance.client;

  String newId() => _uuid.v4();

  Future<void> init() async {
    _sp = await SharedPreferences.getInstance();
    deviceId = _sp.getString(_kDevice) ?? newId();
    await _sp.setString(_kDevice, deviceId);
    final raw = _sp.getString(_kQueue);
    if (raw != null) {
      _queue = [
        for (final e in jsonDecode(raw) as List<dynamic>)
          Map<String, dynamic>.from(e as Map)
      ];
    }
    pendingCount.value = _queue.length;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => flush());
    unawaited(flush());
  }

  // ---------------------------------------------------------------- read

  Future<List<RouteInfo>> fetchRoutes() async {
    try {
      final rows = await _db.from('routes').select().order('code');
      online.value = true;
      final list = [for (final r in rows) RouteInfo.fromRow(r)];
      await _sp.setString('routes', jsonEncode([for (final r in list) r.toJson()]));
      return list;
    } catch (_) {
      online.value = false;
      final raw = _sp.getString('routes');
      if (raw == null) rethrow;
      return [
        for (final e in jsonDecode(raw) as List<dynamic>)
          RouteInfo.fromRow(Map<String, dynamic>.from(e as Map))
      ];
    }
  }

  /// จุดของเส้นทาง + สถานะของรอบปัจจุบัน
  Future<List<BinPoint>> fetchBins(String routeId, String roundId) async {
    List<BinPoint> bins;
    try {
      final rows = await _db
          .from('bins')
          .select()
          .eq('route_id', routeId)
          .eq('active', true)
          .order('seq');
      online.value = true;
      bins = [for (final r in rows) BinPoint.fromRow(r)];
      await _sp.setString('bins_$routeId', jsonEncode([for (final b in bins) b.toJson()]));
      // สถานะที่บันทึกไว้บนเซิร์ฟเวอร์ (ถ้าเปิดรอบเดิมต่อ)
      final st = await _db
          .from('round_bin_status')
          .select('bin_id, status, reason')
          .eq('round_id', roundId);
      final byId = {for (final b in bins) b.id: b};
      for (final r in st) {
        final b = byId[r['bin_id'] as String];
        if (b != null) {
          b.status = BinStatus.values.byName(r['status'] as String);
          b.reason = r['reason'] as String?;
        }
      }
    } catch (_) {
      online.value = false;
      final raw = _sp.getString('bins_$routeId');
      if (raw == null) rethrow;
      bins = [
        for (final e in jsonDecode(raw) as List<dynamic>)
          BinPoint.fromJson(Map<String, dynamic>.from(e as Map))
      ];
    }
    // สถานะในเครื่องใหม่กว่าเสมอ (อาจยังค้างอยู่ในคิว)
    final local = _sp.getString('status_$roundId');
    if (local != null) {
      final m = Map<String, dynamic>.from(jsonDecode(local) as Map);
      for (final b in bins) {
        final s = m[b.id];
        if (s is Map) {
          b.status = BinStatus.values.byName(s['status'] as String);
          b.reason = s['reason'] as String?;
        }
      }
    }
    bins.sort((a, b) => a.seq.compareTo(b.seq));
    return bins;
  }

  // --------------------------------------------------------------- rounds

  String? savedRound(String routeId) => _sp.getString('round_$routeId');

  /// เปิดรอบเดิมต่อ หรือเริ่มรอบใหม่ (ปิดรอบเดิม)
  Future<String> openRound(String routeId, {bool forceNew = false}) async {
    final old = savedRound(routeId);
    if (old != null && !forceNew) return old;
    if (old != null) {
      _enqueue({
        'kind': 'update',
        'table': 'collection_rounds',
        'id': old,
        'row': {'ended_at': DateTime.now().toUtc().toIso8601String()},
      });
    }
    final id = newId();
    _enqueue({
      'kind': 'upsert',
      'table': 'collection_rounds',
      'row': {
        'id': id,
        'route_id': routeId,
        'device_id': deviceId,
        'started_at': DateTime.now().toUtc().toIso8601String(),
      },
    });
    await _sp.setString('round_$routeId', id);
    return id;
  }

  // ---------------------------------------------------------------- write

  Future<void> recordStatus({
    required String roundId,
    required BinPoint bin,
    double? lat,
    double? lng,
    double? accuracy,
  }) async {
    _enqueue({
      'kind': 'upsert',
      'table': 'collection_events',
      'row': {
        'id': newId(),
        'round_id': roundId,
        'bin_id': bin.id,
        'status': bin.status.name,
        'reason': bin.reason,
        'lat': lat,
        'lng': lng,
        'accuracy_m': accuracy,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      },
    });
    final key = 'status_$roundId';
    final m = Map<String, dynamic>.from(
        jsonDecode(_sp.getString(key) ?? '{}') as Map);
    m[bin.id] = {'status': bin.status.name, 'reason': bin.reason};
    await _sp.setString(key, jsonEncode(m));
  }

  void addBin(String routeId, BinPoint b) {
    _enqueue({
      'kind': 'upsert',
      'table': 'bins',
      'row': {
        'id': b.id,
        'route_id': routeId,
        'code': b.name,
        'seq': b.seq,
        'lat': b.lat,
        'lng': b.lng,
        'has_bin': b.hasBin,
      },
    });
  }

  void updateBin(String id, Map<String, dynamic> fields) {
    _enqueue({'kind': 'update', 'table': 'bins', 'id': id, 'row': fields});
  }

  // ------------------------------------------------- location requests

  /// คนเก็บแจ้งว่าหมุดไม่ตรงถัง: บันทึกเป็นคำขอ (ยังไม่ย้ายจุด) ผ่านคิว ส่งได้แม้ออฟไลน์
  void requestLocationFix({
    required String binId,
    String? roundId,
    required double lat,
    required double lng,
    required double accuracy,
  }) {
    _enqueue({
      'kind': 'upsert',
      'table': 'bin_location_requests',
      'row': {
        'id': newId(),
        'bin_id': binId,
        'round_id': roundId,
        'device_id': deviceId,
        'lat': lat,
        'lng': lng,
        'accuracy_m': accuracy,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      },
    });
  }

  /// สำหรับหน้าหัวหน้างาน (ต้องออนไลน์)
  Future<List<Map<String, dynamic>>> fetchLocationRequests(
      {required bool pending}) async {
    final rows = await _db
        .from('location_request_view')
        .select()
        .inFilter('status',
            pending ? ['pending'] : ['approved', 'rejected', 'reverted'])
        .order('created_at', ascending: false)
        .limit(200);
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  /// action = approve | reject | revert
  Future<void> decideLocationRequest(String id, String action) async {
    await _db.rpc('${action}_location_request', params: {'req': id});
  }

  /// ตำแหน่งรถ ส่งตรง ไม่เข้าคิว (ถ้าส่งไม่ได้ก็ข้ามไป)
  Future<void> sendTruck(String roundId, double lat, double lng,
      double accuracy, double speed) async {
    try {
      await _db.from('truck_locations').insert({
        'round_id': roundId,
        'lat': lat,
        'lng': lng,
        'accuracy_m': accuracy,
        'speed_mps': speed,
      });
      online.value = true;
    } catch (_) {
      online.value = false;
    }
  }

  // ---------------------------------------------------------------- queue

  void _enqueue(Map<String, dynamic> op) {
    _queue.add(op);
    _saveQueue();
    unawaited(flush());
  }

  Future<void> _saveQueue() async {
    pendingCount.value = _queue.length;
    await _sp.setString(_kQueue, jsonEncode(_queue));
  }

  Future<void> flush() async {
    if (_flushing || _queue.isEmpty) return;
    _flushing = true;
    try {
      while (_queue.isNotEmpty) {
        final op = _queue.first;
        try {
          final table = op['table'] as String;
          final row = Map<String, dynamic>.from(op['row'] as Map);
          if (op['kind'] == 'update') {
            await _db.from(table).update(row).eq('id', op['id'] as String);
          } else {
            await _db.from(table).upsert(row);
          }
          online.value = true;
        } on PostgrestException catch (e) {
          // เซิร์ฟเวอร์ปฏิเสธ (ข้อมูลผิด) ทิ้งรายการนี้เพื่อไม่ให้คิวค้าง
          debugPrint('sync rejected: ${e.message} op=$op');
        } catch (_) {
          online.value = false; // ไม่มีสัญญาณ ลองใหม่รอบหน้า
          break;
        }
        _queue.removeAt(0);
        await _saveQueue();
      }
    } finally {
      _flushing = false;
      pendingCount.value = _queue.length;
    }
  }
}

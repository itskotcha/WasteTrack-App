import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ขอเส้นทางตามถนนจริงจาก OSRM (ข้อมูลถนน OpenStreetMap)
///
/// - [path]  : เส้นที่วิ่งตามถนนผ่านจุดตามลำดับ ใช้วาดเส้นแนะนำ
/// - [table] : ระยะทางตามถนนระหว่างทุกคู่จุด ใช้แทนระยะเส้นตรงใน Clarke-Wright
///
/// ใช้เซิร์ฟเวอร์สาธิตของ OSRM (ฟรี ไม่ต้องสมัคร) สำหรับต้นแบบเท่านั้น
/// ถ้าขอไม่สำเร็จ (ไม่มีเน็ต/เซิร์ฟเวอร์ล่ม) จะคืน null แล้วแอปกลับไปใช้เส้นตรงเหมือนเดิม
/// เส้นที่ขอสำเร็จจะถูกเก็บไว้ในเครื่อง ไปถึงจุดที่ไม่มีสัญญาณก็ยังแสดงได้
class RoadRouter {
  RoadRouter._();
  static final instance = RoadRouter._();

  static const base = 'https://router.project-osrm.org';
  static const profile = 'driving';
  static const maxRoutePoints = 90; // จำนวนจุดสูงสุดต่อการขอเส้นทาง 1 ครั้ง
  static const maxTablePoints = 100; // ข้อจำกัดของเซิร์ฟเวอร์สาธิต

  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  final Map<String, List<LatLng>> _pathMem = {};
  final Map<String, List<List<double>>> _tableMem = {};

  String _coords(List<LatLng> pts) => pts
      .map((p) =>
          '${p.longitude.toStringAsFixed(6)},${p.latitude.toStringAsFixed(6)}')
      .join(';');

  Future<Map<String, dynamic>?> _get(String url) async {
    try {
      final req = await _client.getUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.userAgentHeader, 'WasteTrack-prototype');
      final res = await req.close().timeout(const Duration(seconds: 10));
      final body =
          await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(body) as Map<String, dynamic>;
      if (j['code'] != 'Ok') return null;
      return j;
    } catch (_) {
      return null;
    }
  }

  /// เส้นทางตามถนนผ่าน [pts] ตามลำดับ (จุดแรกคือตำแหน่งรถ)
  /// [cacheKey] ใช้เก็บเส้นล่าสุดไว้ในเครื่องสำหรับตอนไม่มีสัญญาณ
  Future<List<LatLng>?> path(List<LatLng> pts, {String? cacheKey}) async {
    if (pts.length < 2) return null;
    final use = pts.length > maxRoutePoints ? pts.sublist(0, maxRoutePoints) : pts;
    final key = _coords(use);
    final mem = _pathMem[key];
    if (mem != null) return mem;

    final j = await _get('$base/route/v1/$profile/$key'
        '?overview=full&geometries=geojson&continue_straight=false');
    if (j != null) {
      final coords = (j['routes'] as List).first['geometry']['coordinates'] as List;
      final line = [
        for (final c in coords)
          LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble())
      ];
      _pathMem[key] = line;
      if (cacheKey != null) _save(cacheKey, line);
      return line;
    }
    return null;
  }

  /// เส้นล่าสุดที่เคยขอได้ของเส้นทางนี้ (ใช้ตอนออฟไลน์)
  Future<List<LatLng>?> cachedPath(String cacheKey) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final s = sp.getString('roadpath:$cacheKey');
      if (s == null) return null;
      final l = jsonDecode(s) as List;
      return [
        for (final c in l)
          LatLng((c[0] as num).toDouble(), (c[1] as num).toDouble())
      ];
    } catch (_) {
      return null;
    }
  }

  Future<void> _save(String cacheKey, List<LatLng> line) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
          'roadpath:$cacheKey',
          jsonEncode([
            for (final p in line)
              [
                double.parse(p.latitude.toStringAsFixed(6)),
                double.parse(p.longitude.toStringAsFixed(6))
              ]
          ]));
    } catch (_) {}
  }

  /// เมทริกซ์ระยะทางตามถนน (เมตร) ระหว่างทุกคู่ของ [pts]
  /// คืน null ถ้าจุดเกิน [maxTablePoints] หรือขอไม่สำเร็จ
  Future<List<List<double>>?> table(List<LatLng> pts) async {
    if (pts.length < 2 || pts.length > maxTablePoints) return null;
    final key = _coords(pts);
    final mem = _tableMem[key];
    if (mem != null) return mem;
    final j = await _get('$base/table/v1/$profile/$key?annotations=distance');
    if (j == null) return null;
    final raw = j['distances'] as List;
    final m = [
      for (final row in raw)
        [
          for (final v in row as List)
            v == null ? double.infinity : (v as num).toDouble()
        ]
    ];
    _tableMem[key] = m;
    return m;
  }
}

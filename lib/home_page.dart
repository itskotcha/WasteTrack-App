import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'alert_engine.dart';
import 'geo.dart';
import 'models.dart';
import 'points_page.dart';
import 'repo.dart';
import 'road_router.dart';
import 'route_planner.dart';
import 'routes_page.dart';
import 'store.dart';

class HomePage extends StatefulWidget {
  final RouteInfo route;
  const HomePage({super.key, required this.route});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _fallbackCenter = LatLng(19.8435, 99.2174); // ต.แม่คะ

  final _map = MapController();
  final _store = Store();
  final _repo = Repo.instance;
  final _engine = AlertEngine();
  final List<String> _log = [];

  List<BinPoint> _points = [];
  String? _roundId;
  bool _loading = true;
  String? _loadError;
  DateTime _lastTruckSent = DateTime.fromMillisecondsSinceEpoch(0);
  double _speed = 0;
  Settings _settings = Settings();
  LatLng? _here;
  double? _acc;
  bool _simulate = false;
  bool _follow = true;
  bool _mapReady = false;
  String? _gpsError;
  StreamSubscription<Position>? _sub;

  BinPoint? _alert;
  List<BinPoint> _group = [];
  List<BinPoint> _route = [];

  // เส้นแนะนำตามถนนจริง (OSRM) ถ้าขอไม่ได้จะเป็น null แล้ววาดเส้นตรงแทน
  final _roads = RoadRouter.instance;
  List<LatLng>? _roadLine;
  bool _roadOrder = false; // ลำดับคำนวณจากระยะตามถนน
  LatLng? _roadOrigin;
  bool _roadBusy = false;
  int _roadReq = 0;
  DateTime _lastRoadAt = DateTime.fromMillisecondsSinceEpoch(0);

  // พื้นหลังแผนที่: false = OpenStreetMap, true = ภาพดาวเทียม (Esri World Imagery)
  bool _satellite = false;
  static const _kSatellite = 'map_satellite';

  // ---------------------------------------------------------------- setup

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      _satellite = sp.getBool(_kSatellite) ?? false;
    } catch (_) {}
    final s = await _store.loadSettings();
    final log = await _store.loadLog();
    List<BinPoint> pts = [];
    String? err;
    String? roundId;
    try {
      roundId = await _repo.openRound(widget.route.id);
      pts = await _repo.fetchBins(widget.route.id, roundId);
    } catch (e) {
      err = 'โหลดจุดไม่ได้: $e';
    }
    if (!mounted) return;
    setState(() {
      _roundId = roundId;
      _points = pts;
      _settings = s;
      _loading = false;
      _loadError = err;
      _log
        ..clear()
        ..addAll(log);
    });
    _applySettings();
    _recomputeRoute();
    if (_mapReady && pts.isNotEmpty) _map.move(pts.first.pos, 17);
    await _startGps();
  }

  void _applySettings() {
    _engine.radius = _settings.radius;
    _engine.window = _settings.window;
    _engine.groupRadius = _settings.groupRadius;
  }

  Future<void> _startGps() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      setState(() => _gpsError = 'กรุณาเปิด GPS (Location) ในเครื่อง');
      return;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      setState(() => _gpsError = 'แอปไม่ได้รับอนุญาตให้ใช้ตำแหน่ง');
      return;
    }
    await _sub?.cancel();
    _sub = Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 1),
      ),
    ).listen(
      (p) {
        _speed = p.speed;
        if (!_simulate) _onPosition(LatLng(p.latitude, p.longitude), p.accuracy);
      },
      onError: (Object e) => setState(() => _gpsError = 'GPS ผิดพลาด: $e'),
    );
    setState(() => _gpsError = null);
  }

  // ------------------------------------------------------------- position

  void _onPosition(LatLng p, double acc) {
    final first = _here == null;
    setState(() {
      _here = p;
      _acc = acc;
    });
    if (_follow && _mapReady) _map.move(p, _map.camera.zoom);
    if (first) _recomputeRoute();
    // รถขยับห่างจากจุดที่ขอเส้นไว้เกิน 80 ม. -> ขอเส้นตามถนนใหม่ (ไม่ถี่กว่า 15 วินาที)
    final origin = _roadOrigin;
    if (!first &&
        !_roadBusy &&
        origin != null &&
        distanceM(origin, p) > 80 &&
        DateTime.now().difference(_lastRoadAt) > const Duration(seconds: 15)) {
      _refineWithRoads(pathOnly: true);
    }
    // ส่งตำแหน่งรถขึ้น Supabase ทุก 10 วินาที
    final roundId = _roundId;
    final now = DateTime.now();
    if (roundId != null &&
        now.difference(_lastTruckSent) >= const Duration(seconds: 10)) {
      _lastTruckSent = now;
      _repo.sendTruck(roundId, p.latitude, p.longitude, acc, _simulate ? 0 : _speed);
    }
    _evaluate();
  }

  /// ตัดสินว่าจะแจ้งเตือนจุดไหน (ครั้งละจุดเดียว)
  void _evaluate() {
    final here = _here;
    final acc = _acc;
    if (here == null || acc == null) return;
    // ตำแหน่งคลาดเคลื่อนมากเกินไป ไม่ใช้ตัดสินการเข้ารัศมี
    if (acc > _settings.maxAccuracy) return;

    final cur = _alert;
    if (cur != null) {
      final left = distanceM(here, cur.pos) > _settings.radius * 1.5;
      if (cur.status == BinStatus.pending && !left) return; // ยังแสดงจุดเดิมอยู่
      if (cur.status == BinStatus.pending && left) {
        _addLog(cur, 'ออกจากรัศมีโดยไม่ยืนยัน');
      }
      setState(() {
        _alert = null;
        _group = [];
      });
    }

    final pick = _engine.pick(_points, here);
    if (pick != null) {
      setState(() {
        _alert = pick;
        _group = _engine.groupOf(_points, pick);
      });
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
      _addLog(pick, 'แจ้งเตือน');
    }
  }

  void _recomputeRoute() {
    final pending =
        _points.where((b) => b.status == BinStatus.pending).toList();
    final here = _here;
    setState(() {
      if (here == null) {
        _route = pending..sort((a, b) => a.seq.compareTo(b.seq));
      } else {
        _route = clarkeWright(here, pending);
      }
    });
    _refineWithRoads();
  }

  /// ปรับลำดับด้วยระยะตามถนน แล้วขอเส้นที่วิ่งตามถนนมาวาด
  /// [pathOnly] = รถขยับไปไกลแล้ว ขอเส้นใหม่จากตำแหน่งปัจจุบันโดยไม่จัดลำดับใหม่
  Future<void> _refineWithRoads({bool pathOnly = false}) async {
    final here = _here;
    if (here == null || _route.isEmpty) {
      if (_roadLine != null) setState(() => _roadLine = null);
      return;
    }
    final req = ++_roadReq;
    _roadBusy = true;
    _lastRoadAt = DateTime.now();
    var route = _route;
    var roadOrder = _roadOrder;
    try {
      if (!pathOnly) {
        roadOrder = false;
        if (route.length + 1 <= RoadRouter.maxTablePoints) {
          final m = await _roads.table([here, ...route.map((b) => b.pos)]);
          if (req != _roadReq || !mounted) return;
          if (m != null) {
            route = clarkeWright(here, route, matrix: m);
            roadOrder = true;
          }
        }
      }
      final cacheKey = widget.route.id;
      var line = await _roads
          .path([here, ...route.map((b) => b.pos)], cacheKey: cacheKey);
      if (req != _roadReq || !mounted) return;
      // ออฟไลน์ตอนเปิดหน้าครั้งแรก: ใช้เส้นล่าสุดที่เคยเก็บไว้ในเครื่อง
      if (line == null && _roadLine == null) {
        line = await _roads.cachedPath(cacheKey);
        if (req != _roadReq || !mounted) return;
      }
      setState(() {
        _route = route;
        _roadOrder = roadOrder;
        _roadLine = line;
        _roadOrigin = here;
      });
    } finally {
      if (req == _roadReq) _roadBusy = false;
    }
  }

  // -------------------------------------------------------------- actions

  Future<void> _setStatus(List<BinPoint> pts, BinStatus st,
      {String? reason}) async {
    setState(() {
      for (final b in pts) {
        b.status = st;
        b.reason = reason;
        b.doneAt = st == BinStatus.pending ? null : DateTime.now();
      }
      _alert = null;
      _group = [];
    });
    final roundId = _roundId;
    for (final b in pts) {
      _addLog(b, st.label + (reason != null ? ' ($reason)' : ''));
      if (roundId != null) {
        await _repo.recordStatus(
          roundId: roundId,
          bin: b,
          lat: _here?.latitude,
          lng: _here?.longitude,
          accuracy: _acc,
        );
      }
    }
    _recomputeRoute();
    _evaluate(); // อาจมีจุดถัดไปอยู่ในรัศมีแล้ว
  }

  Future<void> _toggleSatellite() async {
    setState(() => _satellite = !_satellite);
    _snack(_satellite
        ? 'ภาพดาวเทียม © Esri, Maxar, Earthstar Geographics'
        : 'แผนที่ © OpenStreetMap contributors');
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_kSatellite, _satellite);
    } catch (_) {}
  }

  /// คนเก็บยืนอยู่ที่ถังจริง -> ส่งพิกัดปัจจุบันเป็น "คำขอแก้ตำแหน่ง"
  /// จุดยังไม่ย้ายจนกว่าหัวหน้างานจะอนุมัติ
  static const _maxFixAccuracy = 10.0;

  Future<void> _reportLocation(BinPoint b) async {
    final here = _here;
    final acc = _acc;
    if (_simulate) {
      _snack('ปิดโหมดจำลองก่อน ต้องใช้ GPS จริง');
      return;
    }
    if (here == null || acc == null || acc > _maxFixAccuracy) {
      _snack('GPS ยังไม่แม่นพอ'
          '${acc != null ? ' (±${acc.toStringAsFixed(0)} ม.)' : ''}'
          ' ต้องดีกว่า ±${_maxFixAccuracy.toStringAsFixed(0)} ม. รอสักครู่แล้วลองใหม่');
      return;
    }
    final moved = distanceM(b.pos, here);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('แจ้งตำแหน่งจริงของ ${b.name}'),
        content: Text(
            'ยืนอยู่ตรงถังจริงใช่ไหม\n\n'
            'ห่างจากหมุดเดิม ${moved.toStringAsFixed(0)} ม. · GPS ±${acc.toStringAsFixed(0)} ม.\n\n'
            'หมุดจะยังไม่ย้ายจนกว่าหัวหน้างานจะอนุมัติ'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ยกเลิก')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ส่งคำขอ')),
        ],
      ),
    );
    if (ok != true) return;
    _repo.requestLocationFix(
      binId: b.id,
      roundId: _roundId,
      lat: here.latitude,
      lng: here.longitude,
      accuracy: acc,
    );
    _addLog(b, 'แจ้งตำแหน่งไม่ตรง (${moved.toStringAsFixed(0)} ม.)');
    _snack('ส่งคำขอแก้ตำแหน่ง ${b.name} ให้หัวหน้างานแล้ว');
  }

  void _notThis() {
    final b = _alert;
    if (b == null) return;
    _engine.dismiss(b.id);
    _addLog(b, 'ไม่ใช่จุดนี้');
    setState(() {
      _alert = null;
      _group = [];
    });
    _evaluate();
  }

  Future<void> _askFail(List<BinPoint> pts) async {
    const reasons = ['ไม่มีขยะ', 'เข้าไม่ถึง / รถเข้าไม่ได้', 'ถังเสียหาย', 'อื่น ๆ'];
    final r = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('สาเหตุที่เก็บไม่ได้')),
          for (final s in reasons)
            ListTile(
              title: Text(s, style: const TextStyle(fontSize: 18)),
              onTap: () => Navigator.pop(ctx, s),
            ),
        ]),
      ),
    );
    if (r != null) await _setStatus(pts, BinStatus.failed, reason: r);
  }

  Future<void> _addPoint(LatLng ll) async {
    final nextSeq = _points.isEmpty
        ? 1
        : _points.map((b) => b.seq).reduce((a, b) => a > b ? a : b) + 1;
    final ctrl = TextEditingController(text: 'P-${nextSeq.toString().padLeft(3, '0')}');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('เพิ่มจุดลำดับที่ $nextSeq'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'ชื่อ / รหัสจุด'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('เพิ่ม')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final b = BinPoint(
      id: _repo.newId(),
      name: name,
      seq: nextSeq,
      lat: ll.latitude,
      lng: ll.longitude,
    );
    setState(() => _points.add(b));
    _addLog(b, 'เพิ่มจุด');
    _repo.addBin(widget.route.id, b);
    _recomputeRoute();
  }

  Future<void> _openList() async {
    // จำค่าก่อนแก้ เพื่อส่งเฉพาะส่วนที่เปลี่ยนขึ้น Supabase
    final before = {
      for (final b in _points) b.id: (seq: b.seq, status: b.status, name: b.name)
    };
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PointsPage(points: _points)),
    );
    final roundId = _roundId;
    final nowIds = {for (final b in _points) b.id};
    for (final id in before.keys) {
      if (!nowIds.contains(id)) _repo.updateBin(id, {'active': false});
    }
    for (final b in _points) {
      final old = before[b.id];
      if (old == null) continue;
      final fields = <String, dynamic>{};
      if (old.seq != b.seq) fields['seq'] = b.seq;
      if (old.name != b.name) fields['code'] = b.name;
      if (fields.isNotEmpty) _repo.updateBin(b.id, fields);
      if (old.status != b.status && roundId != null) {
        _addLog(b, 'แก้สถานะเอง: ${b.status.label}');
        await _repo.recordStatus(roundId: roundId, bin: b);
      }
    }
    _points.sort((a, b) => a.seq.compareTo(b.seq));
    setState(() {
      _alert = null;
      _group = [];
    });
    _recomputeRoute();
    _evaluate();
  }

  Future<void> _openSettings() async {
    final s = Settings.fromJson(_settings.toJson());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('ตั้งค่า'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('รัศมี Geofence: ${s.radius.toStringAsFixed(0)} ม.'),
            Slider(
                value: s.radius,
                min: 5,
                max: 50,
                divisions: 45,
                onChanged: (v) => setD(() => s.radius = v)),
            Text('ดูจุดถัดไป: ${s.window} จุด'),
            Slider(
                value: s.window.toDouble(),
                min: 1,
                max: 5,
                divisions: 4,
                onChanged: (v) => setD(() => s.window = v.round())),
            Text('ยืนยันเป็นกลุ่มเมื่อห่างกันไม่เกิน: ${s.groupRadius.toStringAsFixed(0)} ม. (0 = ปิด)'),
            Slider(
                value: s.groupRadius,
                min: 0,
                max: 20,
                divisions: 20,
                onChanged: (v) => setD(() => s.groupRadius = v)),
            Text('ไม่ใช้ตำแหน่งที่คลาดเกิน: ${s.maxAccuracy.toStringAsFixed(0)} ม.'),
            Slider(
                value: s.maxAccuracy,
                min: 5,
                max: 100,
                divisions: 19,
                onChanged: (v) => setD(() => s.maxAccuracy = v)),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('ยกเลิก')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('บันทึก')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _settings = s);
    _applySettings();
    await _store.saveSettings(s);
    _addLog(null,
        'ตั้งค่า r=${s.radius.toStringAsFixed(0)} w=${s.window} g=${s.groupRadius.toStringAsFixed(0)} acc=${s.maxAccuracy.toStringAsFixed(0)}');
  }

  Future<void> _resetRound() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('เริ่มรอบเก็บใหม่?'),
        content: const Text('ปิดรอบนี้และเปิดรอบใหม่ ทุกจุดจะกลับเป็น "รอเก็บ" (ข้อมูลรอบเดิมยังอยู่ใน Supabase)'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ยกเลิก')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('เริ่มใหม่')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      for (final b in _points) {
        b.status = BinStatus.pending;
        b.reason = null;
        b.doneAt = null;
      }
      _alert = null;
      _group = [];
    });
    _engine.reset();
    _roundId = await _repo.openRound(widget.route.id, forceNew: true);
    _addLog(null, 'เริ่มรอบใหม่');
    _recomputeRoute();
    _evaluate();
  }

  Future<void> _copyLog() async {
    const header = 'time,point_id,name,seq,action,lat,lng,accuracy_m';
    await Clipboard.setData(
        ClipboardData(text: [header, ..._log].join('\n')));
    _snack('คัดลอกบันทึก ${_log.length} บรรทัดแล้ว วางใน Excel/Google Sheets ได้');
  }

  void _addLog(BinPoint? b, String action) {
    String clean(String s) => s.replaceAll(',', ' ');
    final line = [
      DateTime.now().toIso8601String(),
      b?.id ?? '',
      clean(b?.name ?? ''),
      b?.seq.toString() ?? '',
      clean(action),
      _here?.latitude.toStringAsFixed(7) ?? '',
      _here?.longitude.toStringAsFixed(7) ?? '',
      _acc?.toStringAsFixed(1) ?? '',
    ].join(',');
    _log.add(line);
    _store.saveLog(_log);
  }

  void _snack(String msg) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(msg)));

  void _menu(String v) {
    switch (v) {
      case 'addHere':
        {
          final here = _here;
          if (here == null) {
            _snack('ยังไม่ได้ตำแหน่ง GPS');
          } else {
            _addPoint(here);
          }
        }
      case 'list':
        _openList();
      case 'route':
        _recomputeRoute();
        _snack('คำนวณเส้นทางใหม่แล้ว');
      case 'settings':
        _openSettings();
      case 'reset':
        _resetRound();
      case 'copyLog':
        _copyLog();
    }
  }

  // ------------------------------------------------------------------- UI

  Color _statusColor(BinStatus s) => switch (s) {
        BinStatus.pending => Colors.blueGrey,
        BinStatus.collected => Colors.green,
        BinStatus.failed => Colors.red,
        BinStatus.skipped => Colors.orange,
      };

  Widget _binMarker(BinPoint b) {
    final isAlert = _alert?.id == b.id;
    return GestureDetector(
      onTap: () => _openList(),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _statusColor(b.status),
          // จุดไม่มีถังเป็นสี่เหลี่ยม
          shape: b.hasBin ? BoxShape.circle : BoxShape.rectangle,
          border: Border.all(
              color: isAlert ? Colors.yellow : Colors.white,
              width: isAlert ? 4 : 2),
        ),
        child: Text('${b.seq}',
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
      ),
    );
  }

  Widget _infoBar(int pendingCount) {
    final acc = _acc;
    final accColor = acc == null
        ? Colors.grey
        : acc <= 10
            ? Colors.greenAccent
            : acc <= _settings.maxAccuracy
                ? Colors.amber
                : Colors.redAccent;
    final next = _route.isNotEmpty ? _route.first : null;
    final here = _here;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(_simulate ? Icons.touch_app : Icons.satellite_alt,
                size: 18, color: _simulate ? Colors.orange : accColor),
            const SizedBox(width: 6),
            Text(
              _simulate
                  ? 'โหมดจำลอง: แตะแผนที่เพื่อย้ายตำแหน่ง'
                  : acc == null
                      ? 'กำลังหาตำแหน่ง GPS...'
                      : 'GPS ±${acc.toStringAsFixed(0)} ม.',
              style: TextStyle(color: _simulate ? Colors.orange : accColor),
            ),
            const Spacer(),
            Text('เหลือ $pendingCount จุด'),
          ]),
          if (next != null && here != null)
            Text(
              'แนะนำจุดถัดไป: ${next.name} (ลำดับ ${next.seq}) · ${distanceM(here, next.pos).toStringAsFixed(0)} ม.'
              '${_roadLine != null ? (_roadOrder ? ' · ตามถนน' : ' · เส้นตามถนน') : ' · เส้นตรง (ออฟไลน์)'}',
              style: const TextStyle(fontSize: 13),
            ),
          if (_gpsError != null)
            Text(_gpsError!, style: const TextStyle(color: Colors.redAccent)),
        ]),
      ),
    );
  }

  Widget _alertPanel(BinPoint b) {
    final here = _here;
    final d = here == null ? null : distanceM(here, b.pos);
    final groupAll = [b, ..._group];
    return Material(
      color: const Color(0xFF1B5E20),
      elevation: 12,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('ถึงจุด ${b.name}',
                  style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
              Text(
                  'ลำดับที่ ${b.seq}${d != null ? ' · ห่าง ${d.toStringAsFixed(0)} ม.' : ''}',
                  style: const TextStyle(fontSize: 16, color: Colors.white70)),
              const SizedBox(height: 12),
              SizedBox(
                height: 64,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      textStyle: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.bold)),
                  onPressed: () => _setStatus([b], BinStatus.collected),
                  icon: const Icon(Icons.check, size: 32),
                  label: const Text('เก็บแล้ว'),
                ),
              ),
              if (_group.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 56,
                  child: FilledButton.tonal(
                    onPressed: () =>
                        _setStatus(groupAll, BinStatus.collected),
                    child: Text(
                      'เก็บแล้วทั้งกลุ่ม ${groupAll.length} จุด (${groupAll.map((e) => e.seq).join(', ')})',
                      style: const TextStyle(fontSize: 17),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(48)),
                        onPressed: () => _askFail([b]),
                        child: const Text('เก็บไม่ได้'))),
                const SizedBox(width: 8),
                Expanded(
                    child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(48)),
                        onPressed: () => _setStatus([b], BinStatus.skipped),
                        child: const Text('ข้ามจุด'))),
                const SizedBox(width: 8),
                Expanded(
                    child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(48)),
                        onPressed: _notThis,
                        child: const Text('ไม่ใช่จุดนี้'))),
              ]),
              const SizedBox(height: 4),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
                onPressed: () => _reportLocation(b),
                icon: const Icon(Icons.wrong_location_outlined),
                label: const Text('หมุดไม่ตรงถัง? แจ้งตำแหน่งจริงให้หัวหน้างาน'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending =
        _points.where((b) => b.status == BinStatus.pending).toList();
    final here = _here;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.route.name),
        actions: [
          const SyncBadge(),
          IconButton(
            tooltip: _satellite ? 'แผนที่ถนน' : 'ภาพดาวเทียม',
            icon: Icon(_satellite ? Icons.map_outlined : Icons.satellite_alt),
            onPressed: _toggleSatellite,
          ),
          IconButton(
            tooltip: _simulate ? 'กลับไปใช้ GPS จริง' : 'โหมดจำลองตำแหน่ง',
            icon: Icon(_simulate ? Icons.touch_app : Icons.gps_fixed,
                color: _simulate ? Colors.orange : null),
            onPressed: () {
              setState(() => _simulate = !_simulate);
              _snack(_simulate
                  ? 'โหมดจำลอง: แตะแผนที่เพื่อย้ายตำแหน่งรถ'
                  : 'กลับมาใช้ GPS จริง');
            },
          ),
          PopupMenuButton<String>(
            onSelected: _menu,
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'addHere', child: Text('เพิ่มจุดที่ตำแหน่งปัจจุบัน')),
              PopupMenuItem(value: 'list', child: Text('รายการจุด / แก้ลำดับ')),
              PopupMenuItem(value: 'route', child: Text('คำนวณเส้นทางใหม่')),
              PopupMenuItem(value: 'settings', child: Text('ตั้งค่า')),
              PopupMenuItem(value: 'reset', child: Text('เริ่มรอบเก็บใหม่')),
              PopupMenuItem(value: 'copyLog', child: Text('คัดลอกบันทึก (CSV)')),
            ],
          ),
        ],
      ),
      body: Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter:
                _points.isNotEmpty ? _points.first.pos : _fallbackCenter,
            initialZoom: 17,
            onMapReady: () => _mapReady = true,
            onTap: (_, ll) {
              if (_simulate) _onPosition(ll, 5);
            },
            onLongPress: (_, ll) => _addPoint(ll),
            onPositionChanged: (camera, hasGesture) {
              if (hasGesture && _follow) setState(() => _follow = false);
            },
          ),
          children: [
            if (_satellite) ...[
              // ภาพดาวเทียม + ชั้นชื่อถนน (Esri) ใช้ตรวจตำแหน่งถังเทียบหลังคา/ถนนจริง
              TileLayer(
                urlTemplate:
                    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
                userAgentPackageName: 'th.ac.rmutl.wastetrack_proto',
                maxNativeZoom: 19,
              ),
              TileLayer(
                urlTemplate:
                    'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}',
                userAgentPackageName: 'th.ac.rmutl.wastetrack_proto',
                maxNativeZoom: 19,
              ),
            ] else
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'th.ac.rmutl.wastetrack_proto',
              ),
            SimpleAttributionWidget(
              alignment: Alignment.bottomLeft,
              source: Text(_satellite
                  ? 'Esri, Maxar, Earthstar Geographics'
                  : 'OpenStreetMap contributors'),
            ),
            CircleLayer(circles: [
              for (final b in pending)
                CircleMarker(
                  point: b.pos,
                  radius: _settings.radius,
                  useRadiusInMeter: true,
                  color: const Color(0x142196F3),
                  borderColor: const Color(0x662196F3),
                  borderStrokeWidth: 1,
                ),
            ]),
            if (here != null && _route.isNotEmpty)
              PolylineLayer(polylines: [
                if (_roadLine != null) ...[
                  // เส้นตามถนน (OSRM)
                  Polyline(
                    points: [here, ..._roadLine!],
                    strokeWidth: 5,
                    color: const Color(0xDDFFC107),
                  ),
                  // จุดที่เกินจำนวนที่ขอเส้นได้ต่อครั้ง วาดเส้นตรงจาง ๆ ต่อท้าย
                  if (_route.length > RoadRouter.maxRoutePoints - 1)
                    Polyline(
                      points: [
                        for (final b
                            in _route.skip(RoadRouter.maxRoutePoints - 2))
                          b.pos
                      ],
                      strokeWidth: 2,
                      color: const Color(0x66FFC107),
                    ),
                ] else
                  // ขอเส้นตามถนนไม่ได้ (ออฟไลน์) -> เส้นตรงแบบเดิม
                  Polyline(
                    points: [here, ..._route.map((b) => b.pos)],
                    strokeWidth: 3,
                    color: const Color(0x99FFC107),
                    pattern: StrokePattern.dashed(segments: const [12, 8]),
                  ),
              ]),
            MarkerLayer(markers: [
              for (final b in _points)
                Marker(
                    point: b.pos, width: 36, height: 36, child: _binMarker(b)),
              if (here != null)
                Marker(
                  point: here,
                  width: 26,
                  height: 26,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.lightBlueAccent,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                  ),
                ),
            ]),
          ],
        ),
        Positioned(top: 8, left: 8, right: 8, child: _infoBar(pending.length)),
        if (_loading) const Center(child: CircularProgressIndicator()),
        if (_loadError != null)
          Center(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_loadError!, textAlign: TextAlign.center),
              ),
            ),
          ),
        if (_alert != null)
          Positioned(left: 0, right: 0, bottom: 0, child: _alertPanel(_alert!)),
      ]),
      floatingActionButton: _alert == null
          ? FloatingActionButton(
              tooltip: 'กลับมาที่ตำแหน่งรถ',
              onPressed: () {
                setState(() => _follow = true);
                if (here != null && _mapReady) _map.move(here, 18);
              },
              child: const Icon(Icons.my_location),
            )
          : null,
    );
  }
}

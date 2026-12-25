import 'dart:convert';
import 'dart:math';

import 'admin_repository.dart';
import 'app_prefs.dart';
import 'truck_plan.dart';
import 'truck_repository.dart';

/// ตำแหน่งจาก GPS
class GpsFix {
  const GpsFix({required this.lat, required this.lng, required this.accuracy, this.speed, required this.at});
  final double lat;
  final double lng;

  /// ความแม่น (เมตร)
  final double accuracy;

  /// ความเร็ว (เมตร/วินาที)
  final double? speed;
  final DateTime at;
}

/// ระยะทางบนพื้นโลก (เมตร)
double distanceM(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  double rad(double d) => d * pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * r * atan2(sqrt(a), sqrt(1 - a));
}

/// "120 ม." / "1.2 กม."
String formatDistance(double m) => m < 1000 ? '${m.round()} ม.' : '${(m / 1000).toStringAsFixed(1)} กม.';

/// uuid v4 สำหรับรายการที่สร้างในเครื่อง (ส่งซ้ำได้ไม่ซ้ำ)
String newUuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

enum MarkStatus { pending, collected, failed, skipped }

MarkStatus markStatusFrom(String? s) =>
    MarkStatus.values.firstWhere((e) => e.name == s, orElse: () => MarkStatus.pending);

/// ผลของจุดในรอบ
class BinMark {
  const BinMark({required this.status, this.reason, required this.at});
  final MarkStatus status;
  final String? reason;
  final DateTime at;

  Map<String, dynamic> toJson() => {'status': status.name, 'reason': reason, 'at': at.toIso8601String()};
  static BinMark fromJson(Map<String, dynamic> j) => BinMark(
        status: markStatusFrom(j['status'] as String?),
        reason: j['reason'] as String?,
        at: DateTime.tryParse('${j['at']}') ?? DateTime.now(),
      );
}

/// รอบเก็บที่กำลังทำ (เก็บในเครื่อง ใช้ได้ตอนไม่มีสัญญาณ)
class RoundSession {
  RoundSession({
    required this.id,
    required this.route,
    required this.workDate,
    required this.startedAt,
    this.makeupFor,
    this.reason,
    this.trial = false,
    this.endedAt,
    Map<String, BinMark>? marks,
    this.travelledM = 0,
    this.lastLat,
    this.lastLng,
    this.pauseIncidentId,
  }) : marks = marks ?? {};

  final String id;
  final String route;
  final DateTime workDate;
  final DateTime startedAt;
  final DateTime? makeupFor;
  final String? reason;
  final bool trial;
  DateTime? endedAt;
  final Map<String, BinMark> marks;

  /// ระยะทางที่รถวิ่งในรอบนี้ (เมตร)
  double travelledM;
  double? lastLat;
  double? lastLng;

  /// กำลังพักรอบจากการแจ้งเหตุขัดข้อง (M9)
  String? pauseIncidentId;

  bool get paused => pauseIncidentId != null;

  bool get ended => endedAt != null;

  MarkStatus statusOf(String binId) => marks[binId]?.status ?? MarkStatus.pending;

  bool matches(TruckJob job, DateTime day) =>
      route == job.route &&
      sameDay(workDate, day) &&
      ((makeupFor == null && job.makeupFor == null) ||
          (makeupFor != null && job.makeupFor != null && sameDay(makeupFor!, job.makeupFor!)));

  /// นับ: (เก็บแล้ว, ข้าม, เก็บไม่ได้, ค้าง)
  (int, int, int, int) counts(List<TruckBin> bins) {
    var c = 0, s = 0, f = 0, p = 0;
    for (final b in bins) {
      switch (statusOf(b.id)) {
        case MarkStatus.collected:
          c++;
        case MarkStatus.skipped:
          s++;
        case MarkStatus.failed:
          f++;
        case MarkStatus.pending:
          p++;
      }
    }
    return (c, s, f, p);
  }

  /// เพิ่มระยะทางจากตำแหน่งใหม่ (ไม่นับการกระโดดของ GPS ที่ไม่แม่น)
  void addFix(GpsFix fix) {
    if (fix.accuracy > 50) return;
    if (lastLat != null) {
      final d = distanceM(lastLat!, lastLng!, fix.lat, fix.lng);
      if (d < 3) return; // จอดอยู่กับที่
      if (d < 2000) travelledM += d;
    }
    lastLat = fix.lat;
    lastLng = fix.lng;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'route': route,
        'work_date': workDate.toIso8601String(),
        'started_at': startedAt.toIso8601String(),
        'makeup_for': makeupFor?.toIso8601String(),
        'reason': reason,
        'trial': trial,
        'ended_at': endedAt?.toIso8601String(),
        'marks': {for (final e in marks.entries) e.key: e.value.toJson()},
        'distance_m': travelledM,
        'last_lat': lastLat,
        'last_lng': lastLng,
        'pause_incident_id': pauseIncidentId,
      };

  static RoundSession fromJson(Map<String, dynamic> j) => RoundSession(
        id: j['id'] as String,
        route: j['route'] as String,
        workDate: DateTime.parse(j['work_date'] as String),
        startedAt: DateTime.parse(j['started_at'] as String),
        makeupFor: j['makeup_for'] == null ? null : DateTime.parse(j['makeup_for'] as String),
        reason: j['reason'] as String?,
        trial: j['trial'] == true,
        endedAt: j['ended_at'] == null ? null : DateTime.parse(j['ended_at'] as String),
        marks: {
          for (final e in (j['marks'] as Map? ?? const {}).entries)
            '${e.key}': BinMark.fromJson(Map<String, dynamic>.from(e.value as Map)),
        },
        travelledM: (j['distance_m'] as num?)?.toDouble() ?? 0,
        lastLat: (j['last_lat'] as num?)?.toDouble(),
        lastLng: (j['last_lng'] as num?)?.toDouble(),
        pauseIncidentId: j['pause_incident_id'] as String?,
      );
}

/// รอบที่เก็บไว้ในเครื่อง (ทำค้างอยู่ หรือรอบล่าสุดที่จบแล้ววันนี้)
class RoundStore {
  static List<RoundSession> all() {
    final raw = AppPrefs.instance.truckRounds;
    if (raw == null) return [];
    try {
      return [
        for (final r in jsonDecode(raw) as List) RoundSession.fromJson(Map<String, dynamic>.from(r as Map)),
      ];
    } catch (_) {
      return [];
    }
  }

  /// เก็บไว้เฉพาะรอบของ 7 วันล่าสุด
  static Future<void> save(RoundSession s) async {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    final list = [
      for (final r in all())
        if (r.id != s.id && r.workDate.isAfter(cutoff)) r,
      s,
    ];
    await AppPrefs.instance.setTruckRounds(jsonEncode([for (final r in list) r.toJson()]));
  }

  static RoundSession? find(TruckJob job, DateTime day) {
    final m = all().where((r) => r.matches(job, day)).toList();
    return m.isEmpty ? null : m.last;
  }

  /// ความคืบหน้าจากรอบในเครื่อง (ใช้แทนข้อมูลจากเซิร์ฟเวอร์ที่อาจยังไม่ได้ส่ง)
  static DayProgress? progress(TruckBundle b, DateTime day, String route) {
    final r = all()
        .where((s) => !s.trial && s.route == route && sameDay(s.makeupFor ?? s.workDate, day))
        .lastOrNull;
    if (r == null) return null;
    final bins = b.route(route)?.bins ?? const <TruckBin>[];
    final (c, s, f, _) = r.counts(bins);
    return DayProgress(
      day: day,
      route: route,
      total: bins.length,
      collected: c,
      skipped: s,
      failed: f,
      ended: r.ended,
      makeupOn: r.makeupFor == null ? null : r.workDate,
    );
  }
}

/// คิวข้อมูลที่ยังไม่ได้ส่ง (เรียงตามเวลา)
class SyncQueue {
  static List<Map<String, dynamic>> items() => [
        for (final s in AppPrefs.instance.truckPending)
          Map<String, dynamic>.from(jsonDecode(s) as Map),
      ];

  static int get count => AppPrefs.instance.truckPendingCount;

  static Future<void> add(Map<String, dynamic> op) =>
      AppPrefs.instance.setTruckPending([...AppPrefs.instance.truckPending, jsonEncode(op)]);

  static bool _busy = false;

  /// ส่งทีละไม่เกิน 200 รายการ คืนจำนวนที่ยังค้าง (โยน error ถ้าส่งไม่ได้)
  static Future<int> flush(TruckRepository repo) async {
    if (_busy) return count;
    _busy = true;
    try {
      while (true) {
        final all = AppPrefs.instance.truckPending;
        if (all.isEmpty) return 0;
        final batch = all.take(200).toList();
        await repo.sync([for (final s in batch) Map<String, dynamic>.from(jsonDecode(s) as Map)]);
        // ระหว่างส่งอาจมีรายการใหม่เข้ามา ลบเฉพาะที่ส่งไปแล้ว
        final now = AppPrefs.instance.truckPending;
        await AppPrefs.instance.setTruckPending(now.skip(batch.length).toList());
      }
    } finally {
      _busy = false;
    }
  }
}

/// จุดที่ควรแจ้งเตือนตอนนี้ และจุดที่อยู่ใกล้กันที่เก็บพร้อมกันได้
class AlertTarget {
  const AlertTarget({required this.bin, required this.distance, this.group = const []});
  final TruckBin bin;
  final double distance;

  /// จุดค้างอื่นที่อยู่ใกล้ bin (ไม่รวม bin)
  final List<TruckBin> group;
}

/// จุดถัดไปตามลำดับที่ยังไม่ได้เก็บ
TruckBin? nextPending(List<TruckBin> bins, RoundSession s) {
  for (final b in bins) {
    if (s.statusOf(b.id) == MarkStatus.pending) return b;
  }
  return null;
}

/// แจ้งเตือนเมื่อรถเข้าใกล้จุดค้างภายในรัศมี โดยดูเฉพาะ N จุดค้างถัดไปตามลำดับ (กันแจ้งจุดของซอยอื่น)
AlertTarget? alertFor(
  List<TruckBin> bins,
  RoundSession s,
  GpsFix? fix,
  AppSettings cfg, {
  Set<String> dismissed = const {},
}) {
  if (fix == null) return null;
  final pending = [for (final b in bins) if (s.statusOf(b.id) == MarkStatus.pending) b];
  final candidates = pending.take(max(1, cfg.lookaheadPoints));
  TruckBin? best;
  var bestD = double.infinity;
  for (final b in candidates) {
    if (dismissed.contains(b.id)) continue;
    final d = distanceM(fix.lat, fix.lng, b.lat, b.lng);
    if (d <= cfg.alertRadiusM && d < bestD) {
      best = b;
      bestD = d;
    }
  }
  if (best == null) return null;
  return AlertTarget(bin: best, distance: bestD, group: groupAround(best, pending, cfg));
}

/// จุดค้างที่อยู่ห่าง bin ไม่เกินรัศมีกลุ่ม
List<TruckBin> groupAround(TruckBin bin, List<TruckBin> pending, AppSettings cfg) => [
      for (final p in pending)
        if (p.id != bin.id && distanceM(bin.lat, bin.lng, p.lat, p.lng) <= cfg.groupRadiusM) p,
    ];

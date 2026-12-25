import 'package:latlong2/latlong.dart';

import 'backend.dart';
import 'models.dart';

/// รอบเก็บหนึ่งรอบของวันนั้น (เส้นทาง + มือถือประจำรถ)
class RoundSummary {
  const RoundSummary({
    required this.id,
    required this.routeCode,
    required this.routeName,
    required this.deviceId,
    required this.startedAt,
    required this.total,
    required this.collected,
    this.skipped = 0,
    this.failed = 0,
    this.endedAt,
    this.truck,
    this.lastSeen,
  });

  final String id;
  final String routeCode;
  final String routeName;
  final String deviceId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int total;
  final int collected;
  final int skipped;
  final int failed;
  final TruckPosition? truck;
  final DateTime? lastSeen;

  static const lostAfter = Duration(minutes: 5);

  bool get isEnded => endedAt != null;

  /// ไม่มีข้อมูลจากรถเกิน 5 นาทีทั้งที่ยังไม่จบรอบ
  bool isLost(DateTime now) => !isEnded && (lastSeen == null || now.difference(lastSeen!) > lostAfter);
  bool isCollecting(DateTime now) => !isEnded && !isLost(now);

  /// "เครื่อง 1433af"
  String get deviceLabel => 'เครื่อง ${deviceId.length > 6 ? deviceId.substring(0, 6) : deviceId}';

  factory RoundSummary.fromJson(Map<String, dynamic> j) {
    final t = j['truck'] as Map<String, dynamic>?;
    return RoundSummary(
      id: j['id'] as String,
      routeCode: j['route_code'] as String,
      routeName: j['route_name'] as String,
      deviceId: (j['device_id'] as String?) ?? '-',
      startedAt: _time(j['started_at'])!,
      endedAt: _time(j['ended_at']),
      total: (j['total'] as num).toInt(),
      collected: (j['collected'] as num).toInt(),
      skipped: (j['skipped'] as num?)?.toInt() ?? 0,
      failed: (j['failed'] as num?)?.toInt() ?? 0,
      truck: t == null
          ? null
          : TruckPosition(
              LatLng((t['lat'] as num).toDouble(), (t['lng'] as num).toDouble()),
              _time(t['recorded_at'])!,
            ),
      lastSeen: _time(j['last_seen']),
    );
  }
}

class MapBin {
  const MapBin(this.seq, this.position, this.status);
  final int seq;
  final LatLng position;
  final BinStatus status;
}

/// S2 · ภาพรวมวันนี้ (จากฟังก์ชัน supervisor_overview)
/// M9 · เหตุขัดข้องที่รถแจ้งเข้ามา
class TruckIncident {
  const TruckIncident({
    required this.id,
    required this.kind,
    required this.createdAt,
    this.plate,
    this.note,
    this.nearBin,
    this.lat,
    this.lng,
    this.pause = false,
    this.resumedAt,
    this.acknowledgedAt,
  });

  final String id;
  final String kind;
  final DateTime createdAt;
  final String? plate;
  final String? note;
  final String? nearBin;
  final double? lat;
  final double? lng;
  final bool pause;
  final DateTime? resumedAt;
  final DateTime? acknowledgedAt;

  bool get pausedNow => pause && resumedAt == null;

  factory TruckIncident.fromJson(Map<String, dynamic> j) => TruckIncident(
        id: j['id'] as String,
        kind: j['kind'] as String,
        createdAt: _time(j['created_at']) ?? DateTime.now(),
        plate: j['plate'] as String?,
        note: j['note'] as String?,
        nearBin: j['near_bin'] as String?,
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        pause: j['pause'] == true,
        resumedAt: _time(j['resumed_at']),
        acknowledgedAt: _time(j['acknowledged_at']),
      );
}

class SupervisorOverview {
  const SupervisorOverview({
    required this.date,
    required this.rounds,
    required this.bins,
    this.updatedAt,
    this.failedTotal = 0,
    this.topFailedReason,
    this.pendingRequests = 0,
    this.oldestRequestAt,
    this.newComplaints = 0,
    this.incidents = const [],
  });

  final DateTime date;
  final List<TruckIncident> incidents;
  final DateTime? updatedAt;
  final List<RoundSummary> rounds;
  final List<MapBin> bins;
  final int failedTotal;
  final String? topFailedReason;
  final int pendingRequests;
  final DateTime? oldestRequestAt;
  final int newComplaints;

  int get total => rounds.fold(0, (a, r) => a + r.total);
  int get collected => rounds.fold(0, (a, r) => a + r.collected);

  factory SupervisorOverview.fromJson(Map<String, dynamic> j) => SupervisorOverview(
        date: DateTime.parse(j['date'] as String),
        updatedAt: _time(j['updated_at']),
        rounds: [
          for (final r in (j['rounds'] as List? ?? const []))
            RoundSummary.fromJson(Map<String, dynamic>.from(r as Map)),
        ],
        bins: [
          for (final b in (j['bins'] as List? ?? const []))
            MapBin(
              (b['seq'] as num).toInt(),
              LatLng((b['lat'] as num).toDouble(), (b['lng'] as num).toDouble()),
              BinStatus.parse(b['status'] as String?),
            ),
        ],
        failedTotal: (j['failed_total'] as num?)?.toInt() ?? 0,
        topFailedReason: j['top_failed_reason'] as String?,
        pendingRequests: (j['pending_requests'] as num?)?.toInt() ?? 0,
        oldestRequestAt: _time(j['oldest_request_at']),
        newComplaints: (j['new_complaints'] as num?)?.toInt() ?? 0,
        incidents: [
          for (final i in (j['incidents'] as List? ?? const []))
            TruckIncident.fromJson(Map<String, dynamic>.from(i as Map)),
        ],
      );
}

abstract class SupervisorRepository {
  Future<SupervisorOverview> overview({DateTime? date});

  /// หัวหน้างานกดรับทราบเหตุขัดข้อง
  Future<void> acknowledgeIncident(String id);
}

class SupabaseSupervisorRepository implements SupervisorRepository {
  @override
  Future<SupervisorOverview> overview({DateTime? date}) async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final res = await Backend.client.rpc('supervisor_overview', params: {
      if (date != null)
        'p_date': '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    });
    return SupervisorOverview.fromJson(Map<String, dynamic>.from(res as Map));
  }

  @override
  Future<void> acknowledgeIncident(String id) async {
    await Backend.client.rpc('acknowledge_incident', params: {'p_id': id});
  }
}

DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

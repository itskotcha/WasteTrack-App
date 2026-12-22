import 'package:latlong2/latlong.dart';

/// สถานะของจุดเก็บขยะในรอบวันนี้
enum BinStatus {
  pending('ยังไม่ถึง'),
  collected('เก็บแล้ว'),
  skipped('ข้าม'),
  failed('เก็บไม่ได้');

  const BinStatus(this.label);
  final String label;

  static BinStatus parse(String? v) => switch (v) {
        'collected' => BinStatus.collected,
        'skipped' => BinStatus.skipped,
        'failed' => BinStatus.failed,
        _ => BinStatus.pending,
      };
}

/// วันเก็บขยะ = เส้นทางรายวันที่ลงพื้นที่เก็บพิกัดไว้ (Day1–Day5)
class CollectionDay {
  const CollectionDay({required this.code, required this.name, this.villages, this.total = 0});

  final String code;
  final String name;

  /// หมู่ที่รถผ่านในวันนั้น ตามที่บันทึกไว้กับเส้นทาง เช่น "6, 14, 9"
  final String? villages;
  final int total;

  String get villagesLabel => villages == null || villages!.trim().isEmpty ? '' : 'หมู่ ${villages!.trim()}';

  /// "วันที่ 2 · หมู่ 6, 14, 9"
  String get label => villagesLabel.isEmpty ? name : '$name · $villagesLabel';

  factory CollectionDay.fromJson(Map<String, dynamic> j) => CollectionDay(
        code: j['code'] as String,
        name: (j['name'] as String?) ?? j['code'] as String,
        villages: j['villages'] as String?,
        total: (j['total'] as num?)?.toInt() ?? 0,
      );
}

class BinPoint {
  const BinPoint({
    required this.id,
    required this.code,
    required this.seq,
    required this.position,
    required this.status,
    this.statusAt,
    this.note,
  });

  final String id;
  final String code;
  final int seq;
  final LatLng position;
  final BinStatus status;
  final DateTime? statusAt;
  final String? note;

  factory BinPoint.fromJson(Map<String, dynamic> j) => BinPoint(
        id: j['id'] as String,
        code: j['code'] as String,
        seq: (j['seq'] as num).toInt(),
        position: LatLng((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble()),
        status: BinStatus.parse(j['status'] as String?),
        statusAt: _time(j['status_at']),
        note: j['note'] as String?,
      );
}

class TruckPosition {
  const TruckPosition(this.position, this.recordedAt);

  final LatLng position;
  final DateTime recordedAt;

  /// ตำแหน่งที่ส่งมาภายใน 5 นาทีถือว่าเป็นข้อมูลสด
  bool isLive(DateTime now) => now.difference(recordedAt).inMinutes < 5;
}

/// สถานะวันนี้ของเส้นทาง (จากฟังก์ชัน citizen_route_status ใน Supabase)
class RouteStatus {
  const RouteStatus({
    required this.day,
    required this.total,
    required this.collected,
    required this.bins,
    this.roundStartedAt,
    this.roundEndedAt,
    this.updatedAt,
    this.truck,
  });

  final CollectionDay day;
  final int total;
  final int collected;
  final List<BinPoint> bins;
  final DateTime? roundStartedAt;
  final DateTime? roundEndedAt;
  final DateTime? updatedAt;
  final TruckPosition? truck;

  bool get hasRoundToday => roundStartedAt != null;
  bool get isDone => hasRoundToday && (roundEndedAt != null || (total > 0 && collected >= total));
  bool get isCollecting => hasRoundToday && !isDone;

  factory RouteStatus.fromJson(Map<String, dynamic> j) {
    final truck = j['truck'] as Map<String, dynamic>?;
    return RouteStatus(
      day: CollectionDay.fromJson(j),
      total: (j['total'] as num?)?.toInt() ?? 0,
      collected: (j['collected'] as num?)?.toInt() ?? 0,
      roundStartedAt: _time(j['round_started_at']),
      roundEndedAt: _time(j['round_ended_at']),
      updatedAt: _time(j['updated_at']),
      truck: truck == null
          ? null
          : TruckPosition(
              LatLng((truck['lat'] as num).toDouble(), (truck['lng'] as num).toDouble()),
              _time(truck['recorded_at'])!,
            ),
      bins: [
        for (final b in (j['bins'] as List? ?? const []))
          BinPoint.fromJson(Map<String, dynamic>.from(b as Map)),
      ],
    );
  }
}

DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

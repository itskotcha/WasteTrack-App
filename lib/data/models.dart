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

class Village {
  const Village({required this.moo, this.name});

  final String moo;
  final String? name;

  /// "หมู่ 6 บ้านแม่คะ" หรือ "หมู่ 6" ถ้ายังไม่มีชื่อบ้าน
  String get label => name == null || name!.isEmpty ? 'หมู่ $moo' : 'หมู่ $moo $name';

  factory Village.fromJson(Map<String, dynamic> j) =>
      Village(moo: j['moo'].toString(), name: j['name'] as String?);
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

/// สถานะวันนี้ของหมู่บ้าน (จากฟังก์ชัน citizen_village_status ใน Supabase)
class VillageStatus {
  const VillageStatus({
    required this.village,
    required this.total,
    required this.collected,
    required this.bins,
    this.roundStartedAt,
    this.roundEndedAt,
    this.updatedAt,
    this.truck,
  });

  final Village village;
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

  factory VillageStatus.fromJson(Map<String, dynamic> j) {
    final truck = j['truck'] as Map<String, dynamic>?;
    return VillageStatus(
      village: Village(moo: j['moo'].toString(), name: j['name'] as String?),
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

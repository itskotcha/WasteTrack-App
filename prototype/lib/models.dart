import 'package:latlong2/latlong.dart';

enum BinStatus { pending, collected, failed, skipped }

extension BinStatusLabel on BinStatus {
  String get label => switch (this) {
        BinStatus.pending => 'รอเก็บ',
        BinStatus.collected => 'เก็บแล้ว',
        BinStatus.failed => 'เก็บไม่ได้',
        BinStatus.skipped => 'ข้าม',
      };
}

/// จุดถังขยะหนึ่งจุด
/// [seq] = ลำดับการเก็บจริงที่บันทึกไว้ (หัวหน้าฝ่ายแก้ไขได้)
class BinPoint {
  final String id;
  String name;
  int seq;
  double lat;
  double lng;
  BinStatus status;
  String? reason;
  DateTime? doneAt;

  /// false = จุดที่วางขยะไว้แต่ไม่มีถัง
  bool hasBin;
  String? note;

  BinPoint({
    required this.id,
    required this.name,
    required this.seq,
    required this.lat,
    required this.lng,
    this.status = BinStatus.pending,
    this.reason,
    this.doneAt,
    this.hasBin = true,
    this.note,
  });

  /// แถวจากตาราง bins ใน Supabase
  factory BinPoint.fromRow(Map<String, dynamic> r) => BinPoint(
        id: r['id'] as String,
        name: r['code'] as String,
        seq: (r['seq'] as num).toInt(),
        lat: (r['lat'] as num).toDouble(),
        lng: (r['lng'] as num).toDouble(),
        hasBin: (r['has_bin'] as bool?) ?? true,
        note: r['note'] as String?,
      );

  LatLng get pos => LatLng(lat, lng);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'seq': seq,
        'lat': lat,
        'lng': lng,
        'status': status.name,
        'reason': reason,
        'doneAt': doneAt?.toIso8601String(),
        'hasBin': hasBin,
        'note': note,
      };

  factory BinPoint.fromJson(Map<String, dynamic> j) => BinPoint(
        id: j['id'] as String,
        name: j['name'] as String,
        seq: (j['seq'] as num).toInt(),
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        status: BinStatus.values.byName((j['status'] as String?) ?? 'pending'),
        reason: j['reason'] as String?,
        doneAt: j['doneAt'] == null ? null : DateTime.tryParse(j['doneAt'] as String),
        hasBin: (j['hasBin'] as bool?) ?? true,
        note: j['note'] as String?,
      );
}

/// ค่าที่ปรับได้ระหว่างทดลอง
class Settings {
  /// รัศมี Geofence (เมตร)
  double radius;

  /// ดูจุดถัดไปกี่จุดตามลำดับ
  int window;

  /// จุดที่ห่างกันไม่เกินกี่เมตรให้ยืนยันเป็นกลุ่มได้ (0 = ปิด)
  double groupRadius;

  /// ไม่ใช้ตำแหน่งที่คลาดเคลื่อนเกินกี่เมตรในการแจ้งเตือน
  double maxAccuracy;

  Settings({
    this.radius = 20,
    this.window = 3,
    this.groupRadius = 8,
    this.maxAccuracy = 30,
  });

  Map<String, dynamic> toJson() => {
        'radius': radius,
        'window': window,
        'groupRadius': groupRadius,
        'maxAccuracy': maxAccuracy,
      };

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
        radius: (j['radius'] as num?)?.toDouble() ?? 20,
        window: (j['window'] as num?)?.toInt() ?? 3,
        groupRadius: (j['groupRadius'] as num?)?.toDouble() ?? 8,
        maxAccuracy: (j['maxAccuracy'] as num?)?.toDouble() ?? 30,
      );
}

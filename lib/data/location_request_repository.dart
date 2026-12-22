import 'package:latlong2/latlong.dart';

import 'backend.dart';

/// คำขอแก้ตำแหน่งหมุดจากมือถือประจำรถ
class LocationRequest {
  const LocationRequest({
    required this.id,
    required this.binCode,
    required this.binSeq,
    required this.routeCode,
    required this.routeName,
    required this.reported,
    required this.current,
    required this.status,
    required this.createdAt,
    this.deviceId,
    this.villageMoo,
    this.accuracy,
    this.old,
    this.approved,
    this.decidedAt,
  });

  final String id;
  final String binCode;
  final int binSeq;
  final String routeCode;
  final String routeName;
  final String? deviceId;
  final String? villageMoo;

  /// ตำแหน่งที่คนเก็บแจ้งมา
  final LatLng reported;
  final double? accuracy;

  /// ตำแหน่งหมุดตอนนี้
  final LatLng current;

  /// ตำแหน่งเดิมก่อนอนุมัติ (มีเมื่ออนุมัติแล้ว)
  final LatLng? old;

  /// ตำแหน่งที่ใช้จริงหลังอนุมัติ (ถ้าหัวหน้าฝ่ายปรับเอง)
  final LatLng? approved;
  final String status; // pending | approved | rejected | reverted
  final DateTime createdAt;
  final DateTime? decidedAt;

  static const maxGpsError = 10.0;

  bool get isPending => status == 'pending';

  /// หมุดเดิมที่ใช้เทียบ (คำขอค้าง = หมุดตอนนี้)
  LatLng get before => isPending ? current : (old ?? current);

  /// ระยะที่ขอย้าย (เมตร)
  double get distance => const Distance().as(LengthUnit.Meter, before, reported);

  /// ย้ายน้อยกว่าความคลาดเคลื่อนของ GPS เอง อาจไม่ต้องย้ายจริง
  bool get withinGpsError => accuracy != null && distance < accuracy!;
  bool get gpsOk => accuracy != null && accuracy! <= maxGpsError;

  String get title => [
        binCode,
        routeCode == 'TEST' ? routeName : routeCode,
        if (villageMoo != null) 'หมู่ $villageMoo',
      ].join(' · ');

  String get deviceLabel =>
      deviceId == null ? 'มือถือประจำรถ' : 'เครื่อง ${deviceId!.length > 6 ? deviceId!.substring(0, 6) : deviceId}';

  String get statusLabel => switch (status) {
        'approved' => 'อนุมัติแล้ว',
        'rejected' => 'ปฏิเสธ',
        'reverted' => 'ย้อนกลับแล้ว',
        _ => 'รออนุมัติ',
      };

  factory LocationRequest.fromJson(Map<String, dynamic> j) {
    LatLng? p(String a, String b) => j[a] == null || j[b] == null
        ? null
        : LatLng((j[a] as num).toDouble(), (j[b] as num).toDouble());
    return LocationRequest(
      id: j['id'] as String,
      binCode: (j['bin_code'] as String?) ?? '-',
      binSeq: (j['bin_seq'] as num?)?.toInt() ?? 0,
      routeCode: (j['route_code'] as String?) ?? '-',
      routeName: (j['route_name'] as String?) ?? '-',
      deviceId: j['device_id'] as String?,
      villageMoo: j['village_moo'] as String?,
      reported: p('lat', 'lng')!,
      accuracy: (j['accuracy_m'] as num?)?.toDouble(),
      current: p('cur_lat', 'cur_lng')!,
      old: p('old_lat', 'old_lng'),
      approved: p('approved_lat', 'approved_lng'),
      status: (j['status'] as String?) ?? 'pending',
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      decidedAt: j['decided_at'] == null ? null : DateTime.parse(j['decided_at'] as String).toLocal(),
    );
  }
}

abstract class LocationRequestRepository {
  Future<List<LocationRequest>> list({required bool pending});

  /// อนุมัติ (ใส่ [adjusted] เมื่อหัวหน้าฝ่ายปักตำแหน่งเอง) หรือปฏิเสธ
  Future<void> approve(String id, {LatLng? adjusted});
  Future<void> reject(String id);
}

class SupabaseLocationRequestRepository implements LocationRequestRepository {
  @override
  Future<List<LocationRequest>> list({required bool pending}) async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final rows = await Backend.client
        .from('location_request_view')
        .select()
        .inFilter('status', pending ? ['pending'] : ['approved', 'rejected', 'reverted'])
        .order('created_at', ascending: false)
        .limit(200);
    return [for (final r in rows) LocationRequest.fromJson(r)];
  }

  @override
  Future<void> approve(String id, {LatLng? adjusted}) async {
    await Backend.client.rpc('review_location_request', params: {
      'p_id': id,
      'p_action': 'approve',
      'p_lat': adjusted?.latitude,
      'p_lng': adjusted?.longitude,
    });
  }

  @override
  Future<void> reject(String id) async {
    await Backend.client.rpc('review_location_request', params: {'p_id': id, 'p_action': 'reject'});
  }
}

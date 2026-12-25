import 'package:latlong2/latlong.dart';

import 'backend.dart';
import 'complaint_repository.dart';

enum ComplaintStatus {
  newCase('new', 'ใหม่'),
  assigned('assigned', 'มอบหมายแล้ว'),
  resolved('resolved', 'แก้ไขแล้ว');

  const ComplaintStatus(this.value, this.label);
  final String value;
  final String label;

  static ComplaintStatus parse(String? v) => switch (v) {
        'assigned' => ComplaintStatus.assigned,
        'resolved' => ComplaintStatus.resolved,
        _ => ComplaintStatus.newCase,
      };
}

/// เรื่องแจ้งปัญหาขยะหนึ่งเรื่อง (มุมมองหัวหน้าฝ่าย)
class ComplaintRecord {
  const ComplaintRecord({
    required this.id,
    required this.caseNo,
    required this.type,
    required this.status,
    required this.createdAt,
    this.detail,
    this.place,
    this.position,
    this.routeCode,
    this.channel = 'citizen_app',
    this.reporter,
    this.citizenId,
    this.phone,
    this.lineId,
    this.email,
    this.address,
    this.villageName,
    this.villageNo,
    this.siteAddress,
    this.wantsService = false,
    this.photos = const [],
    this.assignedRoute,
    this.assignNote,
    this.assignedAt,
    this.resolvedAt,
    this.resolutionNote,
    this.resolutionPhotos = const [],
  });

  final String id;
  final int caseNo;
  final ComplaintType type;
  final ComplaintStatus status;
  final DateTime createdAt;
  final String? detail;
  final String? place;
  final LatLng? position;
  final String? routeCode;
  final String channel;
  final String? reporter;
  final String? citizenId;
  final String? phone;
  final String? lineId;
  final String? email;
  final String? address;
  final String? villageName;
  final String? villageNo;
  final String? siteAddress;
  final bool wantsService;
  final List<String> photos;
  final String? assignedRoute;
  final String? assignNote;
  final DateTime? assignedAt;
  final DateTime? resolvedAt;
  final String? resolutionNote;

  /// รูปหลังแก้ไขจากมือถือประจำรถ (M12)
  final List<String> resolutionPhotos;

  String get caseLabel => '#${caseNo.toString().padLeft(4, '0')}';
  String get channelLabel => channel == 'counter' ? 'เคาน์เตอร์' : 'ประชาชน';

  /// "หมู่ 6 · หน้าวัดแม่คะ"
  String get locationLabel => [
        if (villageNo != null) 'หมู่ $villageNo',
        if (villageName != null) villageName!,
        siteAddress ?? place ?? '-',
      ].join(' · ');

  String get maskedCitizenId {
    final d = citizenId ?? '';
    return d.length == 13 ? 'x-xxxx-xxxxx-${d.substring(10, 12)}-${d[12]}' : '-';
  }

  factory ComplaintRecord.fromJson(Map<String, dynamic> j) {
    final lat = j['lat'] as num?;
    final lng = j['lng'] as num?;
    return ComplaintRecord(
      id: j['id'] as String,
      caseNo: (j['case_no'] as num).toInt(),
      type: ComplaintType.values.firstWhere(
        (t) => t.value == j['type'],
        orElse: () => ComplaintType.other,
      ),
      status: ComplaintStatus.parse(j['status'] as String?),
      createdAt: _time(j['created_at'])!,
      detail: j['detail'] as String?,
      place: j['place'] as String?,
      position: lat == null || lng == null ? null : LatLng(lat.toDouble(), lng.toDouble()),
      routeCode: j['route_code'] as String?,
      channel: (j['channel'] as String?) ?? 'citizen_app',
      reporter: j['reporter'] as String?,
      citizenId: j['citizen_id'] as String?,
      phone: j['phone'] as String?,
      lineId: j['line_id'] as String?,
      email: j['email'] as String?,
      address: j['address'] as String?,
      villageName: j['village_name'] as String?,
      villageNo: j['village_no'] as String?,
      siteAddress: j['site_address'] as String?,
      wantsService: j['wants_service'] == true,
      photos: [for (final p in (j['photos'] as List? ?? const [])) p as String],
      assignedRoute: j['assigned_route'] as String?,
      assignNote: j['assign_note'] as String?,
      assignedAt: _time(j['assigned_at']),
      resolvedAt: _time(j['resolved_at']),
      resolutionNote: j['resolution_note'] as String?,
      resolutionPhotos: [for (final p in (j['resolution_photos'] as List? ?? const [])) p as String],
    );
  }
}

abstract class ComplaintAdminRepository {
  Future<List<ComplaintRecord>> list();

  /// ลิงก์ชั่วคราวของรูปแนบ (path → url)
  Future<Map<String, String>> photoUrls(List<String> paths);
  Future<void> assign(String id, String routeCode, String? note);
  Future<void> resolve(String id, String? note);
}

class SupabaseComplaintAdminRepository implements ComplaintAdminRepository {
  @override
  Future<List<ComplaintRecord>> list() async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final rows = await Backend.client
        .from('complaints')
        .select()
        .order('created_at', ascending: false)
        .limit(300);
    return [for (final r in rows) ComplaintRecord.fromJson(r)];
  }

  @override
  Future<Map<String, String>> photoUrls(List<String> paths) async {
    if (paths.isEmpty || !Backend.isReady) return const {};
    // ทุก path มาจากเรื่องที่อ่านได้อยู่แล้ว จึงยังใช้ createSignedUrls ได้
    final res = await Backend.client.storage
        .from(SupabaseComplaintRepository.bucket)
        // ignore: deprecated_member_use
        .createSignedUrls(paths, 3600);
    return {for (final s in res) s.path: s.signedUrl};
  }

  @override
  Future<void> assign(String id, String routeCode, String? note) async {
    await Backend.client.rpc('assign_complaint', params: {
      'p_id': id,
      'p_route': routeCode,
      'p_note': note,
    });
  }

  @override
  Future<void> resolve(String id, String? note) async {
    await Backend.client.rpc('resolve_complaint', params: {'p_id': id, 'p_note': note});
  }
}

DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

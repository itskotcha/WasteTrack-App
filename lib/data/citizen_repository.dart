import 'backend.dart';
import 'models.dart';

/// ข้อมูลที่หน้าประชาชนใช้ (แยกเป็น interface เพื่อเทสต์ได้โดยไม่ต่อเน็ต)
abstract class CitizenRepository {
  Future<List<Village>> villages();
  Future<VillageStatus> villageStatus(String moo);
}

class SupabaseCitizenRepository implements CitizenRepository {
  @override
  Future<List<Village>> villages() async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final rows = await Backend.client.from('villages').select().order('sort');
    return [for (final r in rows) Village.fromJson(r)];
  }

  @override
  Future<VillageStatus> villageStatus(String moo) async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final res = await Backend.client.rpc('citizen_village_status', params: {'p_moo': moo});
    return VillageStatus.fromJson(Map<String, dynamic>.from(res as Map));
  }
}

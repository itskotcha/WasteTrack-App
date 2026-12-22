import 'backend.dart';
import 'models.dart';

/// ข้อมูลที่หน้าประชาชนใช้ (แยกเป็น interface เพื่อเทสต์ได้โดยไม่ต่อเน็ต)
abstract class CitizenRepository {
  Future<List<CollectionDay>> days();
  Future<RouteStatus> routeStatus(String code);
}

class SupabaseCitizenRepository implements CitizenRepository {
  @override
  Future<List<CollectionDay>> days() async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final res = await Backend.client.rpc('citizen_routes');
    return [for (final r in (res as List)) CollectionDay.fromJson(Map<String, dynamic>.from(r as Map))];
  }

  @override
  Future<RouteStatus> routeStatus(String code) async {
    if (!Backend.isReady) throw BackendNotConfigured();
    final res = await Backend.client.rpc('citizen_route_status', params: {'p_route': code});
    return RouteStatus.fromJson(Map<String, dynamic>.from(res as Map));
  }
}

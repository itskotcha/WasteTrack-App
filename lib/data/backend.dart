import 'package:supabase_flutter/supabase_flutter.dart';

/// ค่าเชื่อมต่อ Supabase ส่งตอนรันด้วย --dart-define-from-file=env.json
/// (ไม่เขียนคีย์ลงในโค้ด เพื่อไม่ให้หลุดขึ้น Git)
class Backend {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool _ready = false;
  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
  static bool get isReady => _ready;

  static Future<void> init() async {
    if (!isConfigured || _ready) return;
    await Supabase.initialize(url: url, publishableKey: anonKey);
    _ready = true;
  }

  static SupabaseClient get client => Supabase.instance.client;
}

class BackendNotConfigured implements Exception {
  @override
  String toString() => 'ยังไม่ได้ตั้งค่าการเชื่อมต่อระบบ (env.json)';
}

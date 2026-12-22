import 'package:supabase_flutter/supabase_flutter.dart';

import 'backend.dart';

enum StaffRole { supervisor, counter }

/// บัญชีเจ้าหน้าที่ที่ล็อกอินอยู่ (จากตาราง staff_profiles)
class StaffAccount {
  const StaffAccount({
    required this.email,
    required this.displayName,
    required this.role,
    this.isAdmin = false,
  });

  final String email;
  final String displayName;
  final StaffRole role;

  /// ผู้ดูแลระบบ: เห็นเมนูเพิ่ม (ยืนยันหมู่ของจุด แก้เส้นทาง ชื่อหมู่บ้าน)
  final bool isAdmin;

  String get roleLabel => switch (role) {
        StaffRole.supervisor => 'หัวหน้าฝ่าย',
        StaffRole.counter => 'เจ้าหน้าที่หน้าเคาน์เตอร์',
      };
}

/// ล็อกอินไม่สำเร็จ พร้อมข้อความที่แสดงให้ผู้ใช้เห็นได้
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class AuthRepository {
  /// บัญชีที่ล็อกอินค้างไว้ในเครื่อง (null = ยังไม่ล็อกอิน)
  Future<StaffAccount?> current();
  Future<StaffAccount> signIn(String email, String password);
  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  @override
  Future<StaffAccount?> current() async {
    if (!Backend.isReady) return null;
    final user = Backend.client.auth.currentUser;
    if (user == null) return null;
    try {
      return await _profile(user);
    } on AuthFailure {
      await signOut();
      return null;
    }
  }

  @override
  Future<StaffAccount> signIn(String email, String password) async {
    if (!Backend.isReady) throw const AuthFailure('ยังไม่ได้ตั้งค่าการเชื่อมต่อระบบ');
    try {
      final res = await Backend.client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      return await _profile(res.user!);
    } on AuthApiException catch (e) {
      if (e.code == 'invalid_credentials' || e.statusCode == '400') {
        throw const AuthFailure('อีเมลหรือรหัสผ่านไม่ถูกต้อง');
      }
      throw AuthFailure('เข้าสู่ระบบไม่ได้ (${e.message})');
    } on AuthRetryableFetchException {
      throw const AuthFailure('เชื่อมต่อระบบไม่ได้ ตรวจสัญญาณอินเทอร์เน็ต');
    }
  }

  Future<StaffAccount> _profile(User user) async {
    final row = await Backend.client
        .from('staff_profiles')
        .select('display_name, role, is_admin, active')
        .eq('user_id', user.id)
        .maybeSingle();
    if (row == null || row['active'] != true) {
      await Backend.client.auth.signOut();
      throw const AuthFailure('บัญชีนี้ยังไม่ได้รับสิทธิ์เจ้าหน้าที่ ติดต่อผู้ดูแลระบบ');
    }
    return StaffAccount(
      email: user.email ?? '',
      displayName: row['display_name'] as String,
      role: row['role'] == 'counter' ? StaffRole.counter : StaffRole.supervisor,
      isAdmin: row['is_admin'] == true,
    );
  }

  @override
  Future<void> signOut() async {
    if (!Backend.isReady) return;
    try {
      await Backend.client.auth.signOut();
    } catch (_) {
      // ออฟไลน์ก็ยังล้างการล็อกอินในเครื่อง
    }
  }
}

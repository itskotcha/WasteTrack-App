import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/auth_repository.dart';
import '../../theme/app_colors.dart';
import '../counter/counter_screen.dart';
import '../supervisor/supervisor_shell.dart';
import 'staff_login_screen.dart';

/// เปิดแอปในบทบาทเจ้าหน้าที่: ล็อกอินค้างอยู่ไปหน้าหลักเลย ไม่อย่างนั้นไปหน้า S1
class StaffGate extends StatefulWidget {
  const StaffGate({super.key});

  @override
  State<StaffGate> createState() => _StaffGateState();
}

class _StaffGateState extends State<StaffGate> {
  late final Future<StaffAccount?> _account = AppServices.instance.auth.current();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<StaffAccount?>(
      future: _account,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Scaffold(
            body: Center(child: CircularProgressIndicator(color: context.colors.accentPrimary)),
          );
        }
        final a = snap.data;
        return a == null ? const StaffLoginScreen() : staffHomeFor(a);
      },
    );
  }
}

/// หน้าหลักตามหน้าที่ของบัญชี
Widget staffHomeFor(StaffAccount a) =>
    a.role == StaffRole.supervisor || a.isAdmin ? SupervisorShell(account: a) : CounterScreen(account: a);

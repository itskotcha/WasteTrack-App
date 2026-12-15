import 'package:flutter/material.dart';

import 'home_page.dart';
import 'repo.dart';
import 'supervisor_page.dart';

/// หน้าแรก: เลือกเส้นทางที่จะออกเก็บ (Day1..Day5 จาก My Maps หรือ TEST)
class RoutesPage extends StatefulWidget {
  const RoutesPage({super.key});

  @override
  State<RoutesPage> createState() => _RoutesPageState();
}

class _RoutesPageState extends State<RoutesPage> {
  late Future<List<RouteInfo>> _future;

  @override
  void initState() {
    super.initState();
    _future = Repo.instance.fetchRoutes();
  }

  void _reload() => setState(() => _future = Repo.instance.fetchRoutes());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WasteTrack · เลือกเส้นทาง'),
        actions: [
          const SyncBadge(),
          IconButton(
              tooltip: 'หัวหน้างาน',
              onPressed: () => openSupervisor(context),
              icon: const Icon(Icons.admin_panel_settings_outlined)),
          IconButton(onPressed: _reload, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: FutureBuilder<List<RouteInfo>>(
        future: _future,
        builder: (ctx, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'โหลดเส้นทางไม่ได้\n${snap.error}\n\nตรวจอินเทอร์เน็ต และค่า SUPABASE_URL / SUPABASE_ANON_KEY',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final routes = snap.data!;
          return ListView.separated(
            itemCount: routes.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (ctx, i) {
              final r = routes[i];
              final resumed = Repo.instance.savedRound(r.id) != null;
              return ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                leading: Icon(r.code == 'TEST' ? Icons.science : Icons.local_shipping,
                    size: 32),
                title: Text(r.name, style: const TextStyle(fontSize: 20)),
                subtitle: Text([
                  r.code,
                  if (r.villages != null) 'หมู่ ${r.villages}',
                  if (resumed) 'มีรอบที่ค้างอยู่',
                ].join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => HomePage(route: r)),
                ).then((_) => setState(() {})),
              );
            },
          );
        },
      ),
    );
  }
}

/// สถานะการซิงก์: จำนวนรายการที่ยังไม่ได้ส่งขึ้น Supabase
class SyncBadge extends StatelessWidget {
  const SyncBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repo.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: repo.online,
      builder: (_, online, __) => ValueListenableBuilder<int>(
        valueListenable: repo.pendingCount,
        builder: (_, pending, __) => IconButton(
          tooltip: online
              ? (pending == 0 ? 'ซิงก์ครบแล้ว' : 'กำลังส่ง $pending รายการ')
              : 'ไม่มีสัญญาณ ค้างส่ง $pending รายการ',
          onPressed: repo.flush,
          icon: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(
              online
                  ? (pending == 0 ? Icons.cloud_done : Icons.cloud_upload)
                  : Icons.cloud_off,
              color: online
                  ? (pending == 0 ? Colors.greenAccent : Colors.amber)
                  : Colors.redAccent,
            ),
            if (pending > 0) ...[
              const SizedBox(width: 4),
              Text('$pending'),
            ],
          ]),
        ),
      ),
    );
  }
}

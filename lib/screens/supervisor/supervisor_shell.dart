import 'package:flutter/material.dart';

import '../../data/auth_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu_sheet.dart';
import '../../widgets/app_top_bar.dart';
import 'complaints_tab.dart';
import 'overview_tab.dart';

/// หน้าหลักหัวหน้าฝ่าย: แถบเมนูล่าง 5 แท็บ (ภาพรวม · เรื่องแจ้ง · เส้นทาง · รายงาน · เพิ่มเติม)
class SupervisorShell extends StatefulWidget {
  const SupervisorShell({super.key, required this.account});

  final StaffAccount account;

  @override
  State<SupervisorShell> createState() => _SupervisorShellState();
}

class _SupervisorShellState extends State<SupervisorShell> {
  int _tab = 0;
  int _newComplaints = 0;
  int _pendingRequests = 0;
  final _overviewKey = GlobalKey<OverviewTabState>();

  static const _tabs = [
    ('home', 'ภาพรวม', 'ภาพรวมวันนี้'),
    ('pin', 'เรื่องแจ้ง', 'เรื่องแจ้ง'),
    ('map', 'เส้นทาง', 'เส้นทาง'),
    ('chart', 'รายงาน', 'รายงาน'),
    ('more', 'เพิ่มเติม', 'เพิ่มเติม'),
  ];

  @override
  Widget build(BuildContext context) {
    final overview = _overviewKey.currentState;
    return Scaffold(
      appBar: AppTopBar(
        title: _tabs[_tab].$3,
        actions: [
          if (_tab == 0)
            TopBarButton(
              icon: overview?.hasError == true ? 'cloud_off' : 'cloud_check',
              tooltip: 'สถานะการเชื่อมต่อ',
              color: overview?.hasError == true ? context.colors.statusFailed : null,
              onPressed: () => _overviewKey.currentState?.showSync(),
            ),
          TopBarButton(
            icon: 'more',
            tooltip: 'เมนู',
            onPressed: () => showAppMenuSheet(context),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          OverviewTab(
            key: _overviewKey,
            onLoaded: (o) {
              if (mounted) {
                setState(() {
                  _newComplaints = o.newComplaints;
                  _pendingRequests = o.pendingRequests;
                });
              }
            },
            onStateChanged: () {
              if (mounted) setState(() {});
            },
          ),
          ComplaintsTab(
            pendingRequests: _pendingRequests,
            onChanged: () => _overviewKey.currentState?.refresh(),
          ),
          const _ComingTab(icon: 'map', title: 'เส้นทางและจุดถังขยะ', screen: 'S6'),
          const _ComingTab(icon: 'chart', title: 'รายงาน', screen: 'S8'),
          _MoreTab(account: widget.account),
        ],
      ),
      bottomNavigationBar: _SupervisorNavBar(
        index: _tab,
        items: _tabs,
        badges: {1: _newComplaints},
        onTap: (i) => setState(() => _tab = i),
      ),
    );
  }
}

class _SupervisorNavBar extends StatelessWidget {
  const _SupervisorNavBar({
    required this.index,
    required this.items,
    required this.badges,
    required this.onTap,
  });

  final int index;
  final List<(String, String, String)> items;
  final Map<int, int> badges;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.bgSurface,
        border: Border(top: BorderSide(color: c.borderDefault)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: Semantics(
                    selected: i == index,
                    button: true,
                    child: InkWell(
                      key: ValueKey('nav-$i'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onTap(i),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 30,
                            decoration: BoxDecoration(
                              color: i == index ? c.tintAccent : null,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.center,
                              children: [
                                AppIcon(
                                  items[i].$1,
                                  size: 22,
                                  color: i == index ? c.accentPrimary : c.textSecondary,
                                ),
                                if ((badges[i] ?? 0) > 0)
                                  Positioned(
                                    right: 6,
                                    top: -4,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5),
                                      decoration: BoxDecoration(
                                        color: c.statusRequest,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '${badges[i]}',
                                        style: AppText.caption.copyWith(color: c.textOnAccent),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            items[i].$2,
                            style: AppText.caption.copyWith(
                              color: i == index ? c.accentPrimary : c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// แท็บที่ยังไม่ได้ทำ (จะแทนที่ทีละขั้น)
class _ComingTab extends StatelessWidget {
  const _ComingTab({required this.icon, required this.title, required this.screen});

  final String icon;
  final String title;
  final String screen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(icon, size: 40, color: c.textSecondary),
            const SizedBox(height: 12),
            Text(title, style: AppText.headline.copyWith(color: c.textPrimary)),
            const SizedBox(height: 4),
            Text(
              'กำลังพัฒนา ($screen)',
              style: AppText.body.copyWith(color: c.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoreTab extends StatelessWidget {
  const _MoreTab({required this.account});

  final StaffAccount account;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.tintAccent, borderRadius: BorderRadius.circular(12)),
                child: AppIcon('users', size: 22, color: c.accentPrimary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(account.displayName, style: AppText.headline.copyWith(color: c.textPrimary)),
                    Text(
                      '${account.roleLabel} · ${account.email}',
                      style: AppText.caption.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              if (account.isAdmin)
                Container(
                  key: const Key('admin-badge'),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: c.tintTruck, borderRadius: BorderRadius.circular(999)),
                  child: Text('ผู้ดูแลระบบ', style: AppText.caption.copyWith(color: c.statusTruck)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'ตารางงาน รถและอุปกรณ์ การแจ้งเตือน (S9–S12)'
          '${account.isAdmin ? ' และเมนูผู้ดูแลระบบ' : ''} จะเพิ่มในขั้นถัดไป',
          style: AppText.body.copyWith(color: c.textSecondary),
        ),
      ],
    );
  }
}

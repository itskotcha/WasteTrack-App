import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/auth_repository.dart';
import '../../data/route_admin_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import 'route_editor_screen.dart';

/// S6 · เส้นทาง
class RoutesTab extends StatefulWidget {
  const RoutesTab({super.key, required this.account});

  final StaffAccount account;

  @override
  State<RoutesTab> createState() => _RoutesTabState();
}

class _RoutesTabState extends State<RoutesTab> {
  List<RouteInfo>? _routes;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await AppServices.instance.routeAdmin.routes();
      if (mounted) {
        setState(() {
          _routes = r;
          _error = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      final s = e.toString();
      setState(() => _error = s.contains('SocketException') || s.contains('host lookup')
          ? 'ไม่มีสัญญาณอินเทอร์เน็ต'
          : 'โหลดเส้นทางไม่ได้');
    }
  }

  Future<void> _open(RouteInfo r) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RouteEditorScreen(route: r, account: widget.account),
    ));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final routes = _routes;
    return RefreshIndicator(
      color: c.accentPrimary,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        children: [
          Text(
            routes == null ? 'เส้นทาง · ต.แม่คะ' : '${routes.length} เส้นทาง · ต.แม่คะ',
            style: AppText.label.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          if (routes == null)
            Padding(
              padding: const EdgeInsets.only(top: 60),
              child: Center(
                child: _error == null
                    ? CircularProgressIndicator(color: c.accentPrimary)
                    : Text(_error!, style: AppText.body.copyWith(color: c.statusFailed)),
              ),
            )
          else
            for (final r in routes) ...[
              _RouteCard(route: r, showMoo: widget.account.isAdmin, onTap: () => _open(r)),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({required this.route, required this.showMoo, required this.onTap});

  final RouteInfo route;
  final bool showMoo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final r = route;
    final allConfirmed = r.total > 0 && r.mooConfirmed >= r.total;
    final (pill, fg, bg) = r.isTest
        ? ('ทดลอง', c.textSecondary, c.bgSubtle)
        : showMoo && !allConfirmed
            ? ('ยืนยันหมู่ ${r.mooConfirmed}/${r.total}', c.statusSkipped, c.tintSkipped)
            : ('ใช้งานอยู่', c.statusCollected, c.tintCollected);
    return Material(
      color: c.bgSurface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('route-card-${r.code}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(r.title, style: AppText.bodyStrong.copyWith(color: c.textPrimary))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 8, height: 8, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
                        const SizedBox(width: 6),
                        Text(pill, style: AppText.caption.copyWith(color: fg)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                [
                  if ((r.villages ?? '').isNotEmpty) 'หมู่ ${r.villages}',
                  '${r.active} จุด',
                  if (r.inactive > 0) 'ปิดใช้งาน ${r.inactive}',
                ].join(' · '),
                style: AppText.caption.copyWith(color: c.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

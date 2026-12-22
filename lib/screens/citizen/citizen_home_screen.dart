import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/app_prefs.dart';
import '../../data/citizen_repository.dart';
import '../../data/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu_sheet.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';
import '../../widgets/placeholder_screen.dart';
import 'citizen_sheets.dart';

/// P1 · ประชาชน: รถและจุดเก็บตามวันเก็บขยะ
class CitizenHomeScreen extends StatefulWidget {
  const CitizenHomeScreen({super.key, required this.repository, this.showMap = true});

  final CitizenRepository repository;

  /// ปิดแผนที่ได้ตอนเทสต์ (ไม่ต้องโหลดภาพแผนที่จากเน็ต)
  final bool showMap;

  @override
  State<CitizenHomeScreen> createState() => _CitizenHomeScreenState();
}

class _CitizenHomeScreenState extends State<CitizenHomeScreen> with WidgetsBindingObserver {
  static const refreshEvery = Duration(seconds: 30);
  static const fallbackCenter = LatLng(19.8466, 99.2117); // อบต.แม่คะ

  List<CollectionDay> _days = const [];
  String? _route;
  RouteStatus? _status;
  String? _error;
  DateTime? _lastOk;
  bool _loading = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _route = AppPrefs.instance.citizenRoute;
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _start() async {
    try {
      final d = await widget.repository.days();
      if (!mounted) return;
      setState(() => _days = d);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _message(e);
        _loading = false;
      });
    }
    if (!mounted) return;
    if (_route == null) {
      setState(() => _loading = false);
      if (_days.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _pickDay());
    } else {
      await _refresh();
    }
    _timer = Timer.periodic(refreshEvery, (_) => _refresh());
  }

  Future<void> _refresh() async {
    final route = _route;
    if (route == null) return;
    try {
      final s = await widget.repository.routeStatus(route);
      if (!mounted || route != _route) return;
      setState(() {
        _status = s;
        _error = null;
        _lastOk = DateTime.now();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _message(e);
        _loading = false;
      });
    }
  }

  String _message(Object e) {
    final s = e.toString();
    if (s.contains('SocketException') || s.contains('Failed host lookup')) {
      return 'ไม่มีสัญญาณอินเทอร์เน็ต';
    }
    return s.length > 120 ? '${s.substring(0, 120)}…' : s;
  }

  Future<void> _pickDay() async {
    if (_days.isEmpty) {
      _timer?.cancel();
      await _start();
      return;
    }
    final d = await showDayPicker(context, days: _days, selected: _route);
    if (d == null || !mounted) return;
    await AppPrefs.instance.setCitizenRoute(d.code);
    setState(() {
      _route = d.code;
      _status = null;
      _loading = true;
    });
    await _refresh();
  }

  CollectionDay get _day =>
      _status?.day ??
      _days.firstWhere(
        (d) => d.code == _route,
        orElse: () => CollectionDay(code: _route ?? '-', name: _route ?? '-'),
      );

  void _openReport() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const PlaceholderScreen(
        title: 'แจ้งปัญหาขยะ',
        description: 'หน้าแจ้งปัญหาขยะ (P2) จะทำในขั้นถัดไป',
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppTopBar(
        title: 'WasteTrack',
        actions: [
          TopBarButton(
            icon: _error == null ? 'cloud_check' : 'cloud_off',
            tooltip: 'สถานะการเชื่อมต่อ',
            color: _error == null ? c.textPrimary : c.statusFailed,
            onPressed: () => showSyncSheet(
              context,
              lastOk: _lastOk,
              error: _error,
              onRefresh: _refresh,
            ),
          ),
          TopBarButton(
            icon: 'more',
            tooltip: 'เมนู',
            onPressed: () => showAppMenuSheet(context),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DayChip(
              label: _route == null ? 'เลือกวันเก็บขยะของคุณ' : _day.label,
              onTap: _pickDay,
            ),
            const SizedBox(height: 12),
            _StatusCard(
              day: _route == null ? null : _day,
              status: _status,
              loading: _loading,
              error: _error,
              lastOk: _lastOk,
            ),
            const SizedBox(height: 12),
            Expanded(child: _buildMap(context)),
          ],
        ),
      ),
      bottomNavigationBar: BottomActionBar(
        children: [AppButton(label: 'แจ้งปัญหาขยะ', onPressed: _openReport)],
      ),
    );
  }

  Widget _buildMap(BuildContext context) {
    final c = context.colors;
    final s = _status;
    final bins = s?.bins ?? const <BinPoint>[];
    final truck = s?.truck;
    final points = [for (final b in bins) b.position, if (truck != null) truck.position];

    Widget map;
    if (!widget.showMap) {
      map = Container(color: c.bgSubtle);
    } else {
      map = FlutterMap(
        key: ValueKey('map-$_route-${points.isEmpty}'),
        options: MapOptions(
          initialCenter: fallbackCenter,
          initialZoom: 14,
          initialCameraFit: points.length >= 2
              ? CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(36))
              : null,
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
          ),
        ),
        children: [
          const AppMapTiles(),
          MarkerLayer(markers: [
            for (final b in bins)
              Marker(
                point: b.position,
                width: 30,
                height: 30,
                child: GestureDetector(
                  onTap: () => showBinInfoSheet(context, b, _day),
                  child: MapPinMarker(label: '${b.seq}', color: binStatusColor(c, b.status)),
                ),
              ),
            if (truck != null)
              Marker(
                point: truck.position,
                width: 80,
                height: 30,
                child: const TruckMarker(),
              ),
          ]),
          const AppMapAttribution(),
        ],
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          Positioned.fill(child: map),
          Positioned(
            left: 10,
            bottom: 10,
            child: MapLegend(items: [
              ('เก็บแล้ว', c.statusCollected),
              ('ยังไม่ถึง', c.statusPending),
              ('รถ', c.statusTruck),
            ]),
          ),
        ],
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.bgSurface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('day-chip'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              AppIcon('calendar', size: 18, color: c.textPrimary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(label, style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
              ),
              Text('เปลี่ยน ▾', style: AppText.label.copyWith(color: c.accentPrimary)),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.day,
    required this.status,
    required this.loading,
    required this.error,
    required this.lastOk,
  });

  final CollectionDay? day;
  final RouteStatus? status;
  final bool loading;
  final String? error;
  final DateTime? lastOk;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = status;
    final now = DateTime.now();

    String title;
    String detail;
    Color iconColor = c.statusTruck;
    bool live = false;

    if (day == null) {
      title = 'ยังไม่ได้เลือกวันเก็บขยะ';
      detail = 'แตะ "เปลี่ยน" ด้านบนเพื่อเลือกวันที่รถผ่านบ้านคุณ';
      iconColor = c.textSecondary;
    } else if (s == null) {
      title = loading ? 'กำลังโหลดข้อมูล…' : 'โหลดข้อมูลไม่ได้';
      detail = error ?? 'รอสักครู่';
      iconColor = error == null ? c.textSecondary : c.statusFailed;
    } else {
      final name = s.day.name;
      if (s.isCollecting) {
        title = 'รถกำลังเก็บเส้นทาง$name';
        live = s.truck?.isLive(now) ?? false;
      } else if (s.isDone) {
        title = 'เก็บเส้นทาง$name ครบแล้ว';
        iconColor = c.statusCollected;
      } else {
        title = 'วันนี้ยังไม่มีรอบเก็บเส้นทาง$name';
        iconColor = c.textSecondary;
      }
      final updated = s.updatedAt ?? lastOk;
      detail = [
        if (s.hasRoundToday)
          'เก็บแล้ว ${s.collected} จาก ${s.total} จุด'
        else
          'จุดเก็บในเส้นทาง ${s.total} จุด',
        if (updated != null) 'อัปเดต ${ThaiFormat.time(updated)}',
        if (error != null) 'ออฟไลน์',
      ].join(' · ');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon('truck', size: 22, color: iconColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: AppText.headline.copyWith(color: c.textPrimary)),
              ),
              if (live) const _LivePill(),
            ],
          ),
          const SizedBox(height: 6),
          Text(detail, style: AppText.caption.copyWith(color: c.textSecondary)),
        ],
      ),
    );
  }
}

class _LivePill extends StatelessWidget {
  const _LivePill();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.tintTruck, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: c.statusTruck, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text('สด', style: AppText.caption.copyWith(color: c.statusTruck)),
        ],
      ),
    );
  }
}

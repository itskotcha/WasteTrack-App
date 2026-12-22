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

/// P1 · ประชาชน: รถและจุดเก็บในหมู่บ้าน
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

  List<Village> _villages = const [];
  String? _moo;
  VillageStatus? _status;
  String? _error;
  DateTime? _lastOk;
  bool _loading = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _moo = AppPrefs.instance.citizenMoo;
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
      final v = await widget.repository.villages();
      if (!mounted) return;
      setState(() => _villages = v);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _message(e);
        _loading = false;
      });
    }
    if (_moo == null) {
      setState(() => _loading = false);
      if (_villages.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _pickVillage());
    } else {
      await _refresh();
    }
    _timer = Timer.periodic(refreshEvery, (_) => _refresh());
  }

  Future<void> _refresh() async {
    final moo = _moo;
    if (moo == null) return;
    try {
      final s = await widget.repository.villageStatus(moo);
      if (!mounted || moo != _moo) return;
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

  Future<void> _pickVillage() async {
    if (_villages.isEmpty) {
      await _start();
      return;
    }
    final v = await showVillagePicker(context, villages: _villages, selectedMoo: _moo);
    if (v == null || !mounted) return;
    await AppPrefs.instance.setCitizenMoo(v.moo);
    setState(() {
      _moo = v.moo;
      _status = null;
      _loading = true;
    });
    await _refresh();
  }

  Village get _village => _villages.firstWhere(
        (v) => v.moo == _moo,
        orElse: () => Village(moo: _moo ?? '-'),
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
            _VillageChip(
              label: _moo == null ? 'เลือกหมู่บ้านของคุณ' : _village.label,
              onTap: _pickVillage,
            ),
            const SizedBox(height: 12),
            _StatusCard(
              village: _moo == null ? null : _village,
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
        key: ValueKey('map-$_moo-${points.isEmpty}'),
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
                  onTap: () => showBinInfoSheet(context, b, _village),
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

class _VillageChip extends StatelessWidget {
  const _VillageChip({required this.label, required this.onTap});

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
        key: const Key('village-chip'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              AppIcon('home', size: 18, color: c.textPrimary),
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
    required this.village,
    required this.status,
    required this.loading,
    required this.error,
    required this.lastOk,
  });

  final Village? village;
  final VillageStatus? status;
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

    if (village == null) {
      title = 'ยังไม่ได้เลือกหมู่บ้าน';
      detail = 'แตะ "เปลี่ยน" ด้านบนเพื่อเลือกหมู่บ้านที่จะดูรถขยะ';
      iconColor = c.textSecondary;
    } else if (s == null) {
      title = loading ? 'กำลังโหลดข้อมูล…' : 'โหลดข้อมูลไม่ได้';
      detail = error ?? 'รอสักครู่';
      iconColor = error == null ? c.textSecondary : c.statusFailed;
    } else {
      final name = 'หมู่ ${s.village.moo}';
      if (s.isCollecting) {
        title = 'รถกำลังเก็บใน$name';
        live = s.truck?.isLive(now) ?? false;
      } else if (s.isDone) {
        title = 'เก็บใน$name ครบแล้ววันนี้';
        iconColor = c.statusCollected;
      } else {
        title = 'วันนี้ยังไม่มีรอบเก็บใน$name';
        iconColor = c.textSecondary;
      }
      final updated = s.updatedAt ?? lastOk;
      detail = [
        if (s.hasRoundToday)
          'เก็บแล้ว ${s.collected} จาก ${s.total} จุดในหมู่บ้าน'
        else
          'จุดเก็บในหมู่บ้าน ${s.total} จุด',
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

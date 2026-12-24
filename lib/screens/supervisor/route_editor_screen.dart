import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../app.dart';
import '../../data/auth_repository.dart';
import '../../data/route_admin_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';
import 'bin_edit_screen.dart';

/// S7 · แก้ไขเส้นทาง: ลำดับจุด (ลากเรียง) · แผนที่ · เพิ่มจุด
class RouteEditorScreen extends StatefulWidget {
  const RouteEditorScreen({super.key, required this.route, required this.account});

  final RouteInfo route;
  final StaffAccount account;

  @override
  State<RouteEditorScreen> createState() => _RouteEditorScreenState();
}

class _RouteEditorScreenState extends State<RouteEditorScreen> {
  List<BinRecord>? _saved; // ลำดับในระบบ
  List<BinRecord>? _bins; // ลำดับที่กำลังแก้
  String? _error;
  bool _mapTab = false;
  bool _busy = false;

  bool get _dirty {
    final a = _saved, b = _bins;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return true;
    }
    return false;
  }

  int get _changedCount {
    final a = _saved, b = _bins;
    if (a == null || b == null) return 0;
    var n = 0;
    for (var i = 0; i < b.length; i++) {
      if (a[i].id != b[i].id) n++;
    }
    return n;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await AppServices.instance.routeAdmin.bins(widget.route.code);
      if (!mounted) return;
      setState(() {
        _saved = b;
        _bins = List.of(b);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'โหลดจุดไม่ได้');
    }
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ทิ้งลำดับที่แก้?'),
        content: const Text('ลำดับใหม่ยังไม่ได้บันทึก'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('แก้ต่อ')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('ทิ้ง')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _openBin(BinRecord? bin) async {
    if (!await _confirmDiscard()) return;
    if (!mounted) return;
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => BinEditScreen(route: widget.route, bin: bin, routeBins: _saved ?? const []),
    ));
    if (changed == true) await _load();
  }

  void _suggest() {
    final b = _bins;
    if (b == null) return;
    setState(() => _bins = suggestNearestOrder(b));
    _snack(_dirty ? 'เรียงตามจุดที่ใกล้ที่สุดถัดไปแล้ว ตรวจก่อนกดบันทึก' : 'ลำดับเดิมดีอยู่แล้ว');
  }

  Future<void> _saveOrder() async {
    final b = _bins;
    if (b == null) return;
    setState(() => _busy = true);
    try {
      final n = await AppServices.instance.routeAdmin.reorder(widget.route.code, [for (final x in b) x.id]);
      if (!mounted) return;
      _snack('บันทึกลำดับแล้ว ($n จุดเปลี่ยนลำดับ)');
      await _load();
    } catch (e) {
      if (mounted) _snack('บันทึกลำดับไม่สำเร็จ ลองใหม่อีกครั้ง');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bins = _bins;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          setState(() => _bins = List.of(_saved!));
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppTopBar(title: 'แก้ไข · ${widget.route.isTest ? widget.route.name : widget.route.code}', showBack: true),
        body: bins == null
            ? Center(
                child: _error == null
                    ? CircularProgressIndicator(color: c.accentPrimary)
                    : Text(_error!, style: AppText.body.copyWith(color: c.statusFailed)),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                    child: _Tabs(
                      mapTab: _mapTab,
                      onChanged: (v) => setState(() => _mapTab = v),
                    ),
                  ),
                  if (_dirty)
                    Container(
                      margin: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(color: c.tintSkipped, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        children: [
                          AppIcon('alert', size: 18, color: c.statusSkipped),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ยังไม่บันทึก · ลำดับเปลี่ยน $_changedCount จุด · '
                              'รถที่กำลังเก็บจะได้ลำดับใหม่เมื่อโหลดเส้นทางใหม่',
                              style: AppText.caption.copyWith(color: c.statusSkipped),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            key: const Key('add-bin'),
                            label: '+ เพิ่มจุด',
                            kind: ButtonStyleKind.secondary,
                            size: ButtonSize.medium,
                            onPressed: () => _openBin(null),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: AppButton(
                            key: const Key('suggest-order'),
                            label: 'เสนอลำดับอัตโนมัติ',
                            kind: ButtonStyleKind.outline,
                            size: ButtonSize.medium,
                            onPressed: bins.length < 3 ? null : _suggest,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _mapTab
                        ? _RouteMap(bins: bins, onTapBin: _openBin)
                        : bins.isEmpty
                            ? Center(
                                child: Text('ยังไม่มีจุดในเส้นทางนี้',
                                    style: AppText.body.copyWith(color: c.textSecondary)),
                              )
                            : _BinList(
                                bins: bins,
                                isAdmin: widget.account.isAdmin,
                                onReorder: (from, to) => setState(() {
                                  final b = bins.removeAt(from);
                                  bins.insert(to, b);
                                }),
                                onTap: _openBin,
                              ),
                  ),
                ],
              ),
        bottomNavigationBar: !_dirty
            ? null
            : BottomActionBar(
                children: [
                  AppButton(
                    key: const Key('reset-order'),
                    label: 'คืนค่าเดิม',
                    kind: ButtonStyleKind.secondary,
                    onPressed: _busy ? null : () => setState(() => _bins = List.of(_saved!)),
                  ),
                  AppButton(
                    key: const Key('save-order'),
                    label: 'บันทึกลำดับ',
                    loading: _busy,
                    onPressed: _saveOrder,
                  ),
                ],
              ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.mapTab, required this.onChanged});

  final bool mapTab;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          for (final (v, label) in [(false, 'รายการ'), (true, 'แผนที่')])
            Expanded(
              child: Material(
                color: v == mapTab ? c.bgSurfaceRaised : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  key: ValueKey('editor-tab-$label'),
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => onChanged(v),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: AppText.label.copyWith(color: v == mapTab ? c.textPrimary : c.textSecondary),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BinList extends StatelessWidget {
  const _BinList({
    required this.bins,
    required this.isAdmin,
    required this.onReorder,
    required this.onTap,
  });

  final List<BinRecord> bins;
  final bool isAdmin;
  /// to = ตำแหน่งใหม่หลังเอารายการเดิมออกแล้ว
  final void Function(int from, int to) onReorder;
  final ValueChanged<BinRecord> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      buildDefaultDragHandles: false,
      itemCount: bins.length,
      onReorderItem: onReorder,
      itemBuilder: (_, i) {
        final b = bins[i];
        final moo = b.villageMoo ?? b.villageMooGuess;
        final sub = [
          if (!b.active) b.hasBin ? 'ปิดใช้งาน' : 'ไม่มีถัง · ปิดใช้งาน',
          if (b.lastMoveM != null) 'ย้ายหมุด ${b.lastMoveM} ม. (อนุมัติแล้ว)',
          if (moo != null) 'หมู่ $moo${b.mooConfirmed ? '' : ' (คาดไว้)'}',
          if (b.note != null) b.note!,
        ];
        return Material(
          key: ValueKey(b.id),
          color: c.bgSurface,
          child: InkWell(
            key: ValueKey('bin-${b.code}'),
            onTap: () => onTap(b),
            child: Container(
              padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
              decoration: BoxDecoration(
                border: i > 0 ? Border(top: BorderSide(color: c.borderDefault)) : null,
              ),
              child: Row(
                children: [
                  ReorderableDragStartListener(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: AppIcon('list', size: 18, color: c.textSecondary),
                    ),
                  ),
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: MapPinMarker(
                      label: '${i + 1}',
                      color: b.active ? c.statusPending : c.statusSkipped,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(b.code, style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                        if (sub.isNotEmpty)
                          Text(
                            sub.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.caption.copyWith(
                              color: b.lastMoveM != null
                                  ? c.accentPrimary
                                  : isAdmin && moo != null && !b.mooConfirmed
                                      ? c.statusSkipped
                                      : c.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  AppIcon('more', size: 18, color: c.textSecondary),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RouteMap extends StatelessWidget {
  const _RouteMap({required this.bins, required this.onTapBin});

  final List<BinRecord> bins;
  final ValueChanged<BinRecord> onTapBin;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (!AppServices.instance.showMap || bins.isEmpty) return Container(color: c.bgSubtle);
    final pts = [for (final b in bins) b.position];
    return FlutterMap(
      options: MapOptions(
        initialCenter: pts.first,
        initialZoom: 15,
        initialCameraFit: pts.length >= 2
            ? CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.all(32))
            : null,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        const AppMapTiles(),
        PolylineLayer(polylines: [
          Polyline(points: pts, color: c.statusTruck.withAlpha(153), strokeWidth: 3),
        ]),
        MarkerLayer(markers: [
          for (var i = 0; i < bins.length; i++)
            Marker(
              point: bins[i].position,
              width: 26,
              height: 26,
              child: GestureDetector(
                onTap: () => onTapBin(bins[i]),
                child: MapPinMarker(
                  label: '${i + 1}',
                  color: bins[i].active ? c.statusPending : c.statusSkipped,
                  size: 24,
                ),
              ),
            ),
        ]),
        const AppMapAttribution(),
      ],
    );
  }
}

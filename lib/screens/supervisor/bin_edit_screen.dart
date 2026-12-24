import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../app.dart';
import '../../data/route_admin_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';

/// S19 · แก้ไขจุดถังขยะ / S13 · เพิ่มจุดถังขยะ (bin = null)
///
/// หมุดอยู่กลางแผนที่เสมอ: เลื่อนแผนที่ให้หมุดตรงถัง
class BinEditScreen extends StatefulWidget {
  const BinEditScreen({super.key, required this.route, required this.routeBins, this.bin});

  final RouteInfo route;
  final List<BinRecord> routeBins;
  final BinRecord? bin;

  @override
  State<BinEditScreen> createState() => _BinEditScreenState();
}

class _BinEditScreenState extends State<BinEditScreen> {
  static const fallback = LatLng(19.8466, 99.2117); // อบต.แม่คะ

  final _map = MapController();
  final _code = TextEditingController();
  final _note = TextEditingController();
  final _reason = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _latFocus = FocusNode();
  final _lngFocus = FocusNode();
  String? _coordError;
  late LatLng _position;
  late String _routeCode = widget.route.code;
  String? _moo;
  bool _mooFromGuess = false;
  bool _active = true;
  int? _afterSeq; // เพิ่มจุด: ต่อจากลำดับ
  bool _satellite = false;
  bool _busy = false;
  List<RouteInfo> _routes = const [];
  List<String> _villages = [for (var i = 1; i <= 15; i++) '$i'];

  bool get _isNew => widget.bin == null;

  @override
  void initState() {
    super.initState();
    final b = widget.bin;
    if (b != null) {
      _position = b.position;
      _code.text = b.code;
      _note.text = b.note ?? '';
      _moo = b.villageMoo ?? b.villageMooGuess;
      _mooFromGuess = b.villageMoo == null && b.villageMooGuess != null;
      _active = b.active;
    } else {
      final bins = widget.routeBins;
      _position = bins.isEmpty ? fallback : bins.last.position;
      _code.text = suggestNextCode(bins);
      _afterSeq = bins.isEmpty ? null : bins.last.seq;
      _moo = bins.isEmpty ? null : (bins.last.villageMoo ?? bins.last.villageMooGuess);
      _mooFromGuess = _moo != null;
    }
    _writeCoords(_position);
    _loadLists();
  }

  /// เขียนพิกัดลงช่อง (ยกเว้นช่องที่ผู้ใช้กำลังพิมพ์อยู่)
  void _writeCoords(LatLng p) {
    if (!_latFocus.hasFocus) _lat.text = p.latitude.toStringAsFixed(6);
    if (!_lngFocus.hasFocus) _lng.text = p.longitude.toStringAsFixed(6);
  }

  /// พิมพ์/วางพิกัด: รับ "18.885660, 99.164810" ในช่องเดียวได้ (คัดลอกจาก Google Maps)
  void _onCoordTyped(String _) {
    final pair = RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*[, ]\s*(-?\d+(?:\.\d+)?)\s*$');
    for (final c in [_lat, _lng]) {
      final m = pair.firstMatch(c.text);
      if (m != null) {
        _lat.text = m.group(1)!;
        _lng.text = m.group(2)!;
        break;
      }
    }
    final lat = double.tryParse(_lat.text.trim());
    final lng = double.tryParse(_lng.text.trim());
    if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180) {
      setState(() => _coordError = 'พิกัดไม่ถูกต้อง เช่น 19.846600, 99.211700');
      return;
    }
    final p = LatLng(lat, lng);
    setState(() {
      _coordError = null;
      _position = p;
    });
    if (AppServices.instance.showMap) {
      _map.move(p, _map.camera.zoom);
    }
  }

  Future<void> _loadLists() async {
    final repo = AppServices.instance.routeAdmin;
    try {
      final r = await repo.routes();
      if (mounted) setState(() => _routes = r);
    } catch (_) {}
    try {
      final v = await repo.villages();
      if (mounted && v.isNotEmpty) setState(() => _villages = v);
    } catch (_) {}
  }

  @override
  void dispose() {
    _code.dispose();
    _note.dispose();
    _reason.dispose();
    _lat.dispose();
    _lng.dispose();
    _latFocus.dispose();
    _lngFocus.dispose();
    super.dispose();
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _useGps() async {
    final p = await AppServices.instance.device.currentPosition();
    if (!mounted) return;
    if (p == null) return _snack('หาตำแหน่งไม่ได้ เปิด GPS แล้วลองใหม่');
    setState(() {
      _position = p;
      _coordError = null;
    });
    _writeCoords(p);
    if (AppServices.instance.showMap) _map.move(p, 19);
  }

  Future<void> _pickMoo() async {
    final c = context.colors;
    final v = await showAppSheet<String>(
      context,
      title: 'หมู่บ้าน',
      children: (ctx) => [
        for (var i = 0; i < _villages.length; i++)
          SheetRow(
            key: ValueKey('moo-${_villages[i]}'),
            divider: i > 0,
            title: 'หมู่ ${_villages[i]}',
            titleColor: _villages[i] == _moo ? c.accentPrimary : null,
            subtitle: _villages[i] == _moo ? (_mooFromGuess ? 'คาดไว้' : 'เลือกอยู่') : null,
            onTap: () => Navigator.of(ctx).pop(_villages[i]),
          ),
        SheetRow(title: 'ไม่ระบุ', onTap: () => Navigator.of(ctx).pop('')),
      ],
    );
    if (v == null || !mounted) return;
    setState(() {
      _moo = v.isEmpty ? null : v;
      _mooFromGuess = false;
    });
  }

  Future<void> _pickRoute() async {
    final c = context.colors;
    final routes = _routes.isEmpty ? [widget.route] : _routes;
    final v = await showAppSheet<String>(
      context,
      title: 'เส้นทาง',
      children: (ctx) => [
        for (var i = 0; i < routes.length; i++)
          SheetRow(
            divider: i > 0,
            title: routes[i].title,
            titleColor: routes[i].code == _routeCode ? c.accentPrimary : null,
            subtitle: (routes[i].villages ?? '').isEmpty ? null : 'หมู่ ${routes[i].villages}',
            onTap: () => Navigator.of(ctx).pop(routes[i].code),
          ),
      ],
    );
    if (v != null && mounted) setState(() => _routeCode = v);
  }

  Future<void> _pickAfter() async {
    final bins = widget.routeBins;
    final v = await showAppSheet<int>(
      context,
      title: 'ต่อจากจุด',
      children: (ctx) => [
        SheetRow(divider: false, title: 'ต้นเส้นทาง (เป็นจุดแรก)', onTap: () => Navigator.of(ctx).pop(0)),
        for (final b in bins.reversed)
          SheetRow(
            title: 'ต่อจาก ${b.code}',
            subtitle: 'ลำดับที่ ${b.seq}${b.note == null ? '' : ' · ${b.note}'}',
            onTap: () => Navigator.of(ctx).pop(b.seq),
          ),
      ],
    );
    if (v != null && mounted) setState(() => _afterSeq = v);
  }

  String get _afterLabel {
    final s = _afterSeq;
    if (s == null) return 'ท้ายเส้นทาง';
    if (s == 0) return 'ต้นเส้นทาง (จุดแรก)';
    final b = widget.routeBins.where((x) => x.seq == s).firstOrNull;
    return b == null ? 'ต่อจากลำดับที่ $s' : 'ต่อจาก ${b.code}';
  }

  Future<void> _save() async {
    final code = _code.text.trim();
    if (code.isEmpty) return _snack('กรอกรหัสจุด');
    if (_coordError != null) return _snack(_coordError!);
    setState(() => _busy = true);
    try {
      await AppServices.instance.routeAdmin.save(BinDraft(
        id: widget.bin?.id,
        routeCode: _routeCode,
        code: code,
        position: _position,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        villageMoo: _moo,
        active: _active,
        afterSeq: _isNew ? _afterSeq : null,
        reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
      ));
      if (!mounted) return;
      _snack(_isNew ? 'เพิ่มจุด $code แล้ว' : 'บันทึกจุด $code แล้ว');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      final s = e.toString();
      _snack(s.contains('ซ้ำ') ? 'รหัสจุด $code ซ้ำในเส้นทางนี้' : 'บันทึกไม่สำเร็จ ลองใหม่อีกครั้ง');
    }
  }

  Future<void> _delete() async {
    final b = widget.bin!;
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      barrierColor: const Color(0x80000000),
      builder: (_) => _DeleteSheet(bin: b, route: widget.route),
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await AppServices.instance.routeAdmin.delete(b.id, reason);
      if (!mounted) return;
      _snack('ลบจุด ${b.code} แล้ว');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('ลบไม่สำเร็จ ลองใหม่อีกครั้ง');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final others = [for (final b in widget.routeBins) if (b.id != widget.bin?.id) b];
    final routeTitle = (_routes.where((r) => r.code == _routeCode).firstOrNull ?? widget.route).title;
    return Scaffold(
      appBar: AppTopBar(title: _isNew ? 'เพิ่มจุดถังขยะ' : 'แก้ไขจุด ${widget.bin!.code}', showBack: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 220,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: !AppServices.instance.showMap
                          ? Container(color: c.bgSubtle)
                          : FlutterMap(
                              mapController: _map,
                              options: MapOptions(
                                initialCenter: _position,
                                initialZoom: 18,
                                interactionOptions: const InteractionOptions(
                                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                                ),
                                onPositionChanged: (cam, _) {
                                  _position = cam.center;
                                  _writeCoords(cam.center);
                                },
                                onMapEvent: (e) {
                                  if (e is MapEventMoveEnd) setState(() {});
                                },
                              ),
                              children: [
                                AppMapTiles(satellite: _satellite),
                                MarkerLayer(markers: [
                                  for (final b in others)
                                    Marker(
                                      point: b.position,
                                      width: 24,
                                      height: 24,
                                      child: MapPinMarker(label: '${b.seq}', color: c.statusPending, size: 22),
                                    ),
                                ]),
                              ],
                            ),
                    ),
                    // หมุดของจุดนี้อยู่กลางแผนที่เสมอ
                    IgnorePointer(
                      child: Center(
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: c.accentPrimary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 4)],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: c.overlaySurface,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('เลื่อนแผนที่ให้หมุดตรงถัง',
                              style: AppText.caption.copyWith(color: c.textPrimary)),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 10,
                      top: 10,
                      child: Material(
                        color: c.overlaySurface,
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setState(() => _satellite = !_satellite),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AppIcon(_satellite ? 'map' : 'satellite', size: 14, color: c.textPrimary),
                                const SizedBox(width: 6),
                                Text(_satellite ? 'แผนที่' : 'ดาวเทียม',
                                    style: AppText.caption.copyWith(color: c.textPrimary)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                key: const Key('use-gps'),
                onTap: _useGps,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon('locate', size: 18, color: c.accentPrimary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text('ใช้ตำแหน่งปัจจุบัน (GPS)',
                            style: AppText.label.copyWith(color: c.accentPrimary)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Field(
                    label: 'ละติจูด',
                    child: _Input(
                      key: const Key('lat-field'),
                      controller: _lat,
                      focusNode: _latFocus,
                      numeric: true,
                      onChanged: _onCoordTyped,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Field(
                    label: 'ลองจิจูด',
                    child: _Input(
                      key: const Key('lng-field'),
                      controller: _lng,
                      focusNode: _lngFocus,
                      numeric: true,
                      onChanged: _onCoordTyped,
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _coordError ?? 'แก้ตัวเลขแล้วหมุดย้ายตาม หรือวาง "ละติจูด, ลองจิจูด" จาก Google Maps ในช่องเดียวได้',
                style: AppText.caption.copyWith(color: _coordError == null ? c.textSecondary : c.statusFailed),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 120,
                  child: _Field(label: 'รหัสจุด', child: _Input(key: const Key('code-field'), controller: _code)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Field(
                    label: 'หมู่บ้าน',
                    child: _Picker(
                      key: const Key('moo-picker'),
                      text: _moo == null ? 'ไม่ระบุ' : 'หมู่ $_moo',
                      hint: _mooFromGuess ? 'คาดไว้ ตรวจแล้วกดบันทึก' : null,
                      onTap: _pickMoo,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _Field(
              label: 'ชื่อจุด / จุดสังเกต',
              child: _Input(
                key: const Key('note-field'),
                controller: _note,
                hint: 'เช่น หน้าบ้านเลขที่ 12 ถังอยู่หลังเสาไฟ',
              ),
            ),
            const SizedBox(height: 12),
            if (_isNew)
              _Field(
                label: 'อยู่ในเส้นทาง',
                child: _Picker(
                  key: const Key('after-picker'),
                  text: '${widget.route.isTest ? widget.route.name : widget.route.code} · $_afterLabel',
                  onTap: _pickAfter,
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: _Field(
                      label: 'เส้นทาง',
                      child: _Picker(key: const Key('route-picker'), text: routeTitle, onTap: _pickRoute),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 90,
                    child: _Field(
                      label: 'ลำดับ',
                      child: _Picker(
                        text: _routeCode == widget.route.code ? '${widget.bin!.seq}' : 'ท้ายสุด',
                        onTap: null,
                      ),
                    ),
                  ),
                ],
              ),
            if (!_isNew) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ใช้งานจุดนี้', style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                        Text('ปิดไว้ = งดเก็บชั่วคราว ไม่ลบ',
                            style: AppText.caption.copyWith(color: c.textSecondary)),
                      ],
                    ),
                  ),
                  Switch(
                    key: const Key('active-switch'),
                    value: _active,
                    activeTrackColor: c.accentPrimary,
                    onChanged: (v) => setState(() => _active = v),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            _Field(
              label: _isNew ? 'เหตุผลที่เพิ่ม (บันทึกในประวัติ)' : 'เหตุผลที่แก้ (บันทึกในประวัติ)',
              child: _Input(
                key: const Key('reason-field'),
                controller: _reason,
                hint: _isNew ? 'เช่น ติดตั้งถังใหม่ตามคำขอหมู่บ้าน' : 'เช่น ปรับชื่อจุดให้ตรงหน้างาน',
              ),
            ),
            if (!_isNew) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
                  key: const Key('open-history'),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => BinHistoryScreen(bin: widget.bin!),
                  )),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon('list', size: 16, color: c.accentPrimary),
                        const SizedBox(width: 6),
                        Text('ดูประวัติจุดนี้', style: AppText.label.copyWith(color: c.accentPrimary)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: BottomActionBar(
        children: [
          if (_isNew)
            AppButton(
              label: 'ยกเลิก',
              kind: ButtonStyleKind.outline,
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
            )
          else
            AppButton(
              key: const Key('delete-bin'),
              label: 'ลบจุด',
              kind: ButtonStyleKind.danger,
              onPressed: _busy ? null : _delete,
            ),
          AppButton(
            key: const Key('save-bin'),
            label: _isNew ? 'บันทึกจุด' : 'บันทึก',
            loading: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: AppText.label.copyWith(color: context.colors.textSecondary)),
          const SizedBox(height: 6),
          child,
        ],
      );
}

class _Input extends StatelessWidget {
  const _Input({
    super.key,
    required this.controller,
    this.hint,
    this.focusNode,
    this.numeric = false,
    this.onChanged,
  });
  final TextEditingController controller;
  final String? hint;
  final FocusNode? focusNode;
  final bool numeric;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    OutlineInputBorder border(Color col, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: col, width: w));
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true, signed: true) : null,
      inputFormatters: numeric ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\- ]'))] : null,
      style: AppText.body.copyWith(color: c.textPrimary),
      cursorColor: c.accentPrimary,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppText.body.copyWith(color: c.textSecondary),
        filled: true,
        fillColor: c.bgSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        enabledBorder: border(c.borderDefault),
        focusedBorder: border(c.accentPrimary, 2),
      ),
    );
  }
}

class _Picker extends StatelessWidget {
  const _Picker({super.key, required this.text, this.hint, this.onTap});
  final String text;
  final String? hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: onTap == null ? c.bgSubtle : c.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: hint != null ? c.statusSkipped : c.borderDefault),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body.copyWith(color: c.textPrimary)),
                    if (hint != null) Text(hint!, style: AppText.caption.copyWith(color: c.statusSkipped)),
                  ],
                ),
              ),
              if (onTap != null) AppIcon('list', size: 18, color: c.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// S14 · ยืนยันลบจุด: ต้องเลือกเหตุผล คืนค่าข้อความเหตุผล (null = ยกเลิก)
class _DeleteSheet extends StatefulWidget {
  const _DeleteSheet({required this.bin, required this.route});
  final BinRecord bin;
  final RouteInfo route;

  @override
  State<_DeleteSheet> createState() => _DeleteSheetState();
}

class _DeleteSheetState extends State<_DeleteSheet> {
  static const reasons = ['ไม่มีถังแล้ว', 'ย้ายไปจุดอื่น', 'ปักซ้ำ', 'อื่น ๆ'];
  final _detail = TextEditingController();
  String? _reason;

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final b = widget.bin;
    final moo = b.villageMoo ?? b.villageMooGuess;
    return Container(
      decoration: BoxDecoration(
        color: c.bgSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(24, 12, 24, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: c.borderDefault, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.tintFailed, borderRadius: BorderRadius.circular(12)),
                  child: AppIcon('alert', size: 22, color: c.statusFailed),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ลบจุด ${b.code} ออกถาวร?', style: AppText.headline.copyWith(color: c.textPrimary)),
                      Text(
                        [widget.route.code, if (moo != null) 'หมู่ $moo', 'ลำดับที่ ${b.seq}'].join(' · '),
                        style: AppText.caption.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'จุดจะหายจากเส้นทางและแผนที่ทุกคน ประวัติการลบยังเก็บไว้ '
              'ถ้าแค่งดเก็บชั่วคราว ให้ใช้ "ปิดใช้งาน" แทน',
              style: AppText.body.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: 14),
            Text('เหตุผล (ต้องเลือก)', style: AppText.label.copyWith(color: c.textSecondary)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in reasons)
                  Material(
                    color: _reason == r ? c.tintAccent : c.bgSurface,
                    shape: StadiumBorder(side: BorderSide(color: _reason == r ? c.accentPrimary : c.borderDefault)),
                    child: InkWell(
                      key: ValueKey('delete-reason-$r'),
                      customBorder: const StadiumBorder(),
                      onTap: () => setState(() => _reason = r),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        child: Text(r,
                            style: AppText.label.copyWith(color: _reason == r ? c.accentPrimary : c.textPrimary)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text('รายละเอียดเพิ่มเติม', style: AppText.label.copyWith(color: c.textSecondary)),
            const SizedBox(height: 6),
            _Input(key: const Key('delete-detail'), controller: _detail, hint: 'ไม่บังคับ'),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'ยกเลิก',
                    kind: ButtonStyleKind.outline,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    key: const Key('confirm-delete'),
                    label: 'ลบถาวร',
                    kind: ButtonStyleKind.danger,
                    onPressed: _reason == null
                        ? null
                        : () => Navigator.of(context).pop(
                              _detail.text.trim().isEmpty ? _reason! : '$_reason: ${_detail.text.trim()}',
                            ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// S15 · ประวัติจุดถังขยะ
class BinHistoryScreen extends StatefulWidget {
  const BinHistoryScreen({super.key, required this.bin});
  final BinRecord bin;

  @override
  State<BinHistoryScreen> createState() => _BinHistoryScreenState();
}

class _BinHistoryScreenState extends State<BinHistoryScreen> {
  List<BinEdit>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    AppServices.instance.routeAdmin.history(widget.bin.id).then(
      (v) {
        if (mounted) setState(() => _items = v);
      },
      onError: (_) {
        if (mounted) setState(() => _error = 'โหลดประวัติไม่ได้');
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = _items;
    return Scaffold(
      appBar: AppTopBar(title: 'ประวัติจุด ${widget.bin.code}', showBack: true),
      body: items == null
          ? Center(
              child: _error == null
                  ? CircularProgressIndicator(color: c.accentPrimary)
                  : Text(_error!, style: AppText.body.copyWith(color: c.statusFailed)),
            )
          : items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      'ยังไม่มีการแก้ไขจุดนี้ในระบบใหม่ (ข้อมูลตั้งต้นมาจากการลงพื้นที่เก็บพิกัด)',
                      textAlign: TextAlign.center,
                      style: AppText.body.copyWith(color: c.textSecondary),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final e = items[i];
                    final changes = <String>[
                      for (final k in ['code', 'village_moo', 'note', 'active'])
                        if (e.action == 'edit' || e.action == 'move')
                          if (e.oldData.containsKey(k) && '${e.oldData[k]}' != '${e.newData[k]}')
                            '${_label(k)}: ${_v(e.oldData[k])} → ${_v(e.newData[k])}',
                    ];
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(14)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(e.actionLabel,
                                    style: AppText.bodyStrong.copyWith(
                                      color: e.action == 'delete' ? c.statusFailed : c.textPrimary,
                                    )),
                              ),
                              Text(ThaiFormat.dateTime(e.createdAt),
                                  style: AppText.caption.copyWith(color: c.textSecondary)),
                            ],
                          ),
                          if (e.by != null)
                            Text('โดย ${e.by}', style: AppText.caption.copyWith(color: c.textSecondary)),
                          for (final ch in changes)
                            Text(ch, style: AppText.caption.copyWith(color: c.textPrimary)),
                          if (e.reason != null)
                            Text('เหตุผล: ${e.reason}', style: AppText.caption.copyWith(color: c.textPrimary)),
                        ],
                      ),
                    );
                  },
                ),
    );
  }

  static String _label(String k) => switch (k) {
        'code' => 'รหัส',
        'village_moo' => 'หมู่',
        'note' => 'ชื่อจุด',
        _ => 'ใช้งาน',
      };

  static String _v(Object? v) => v == null || v == '' ? '-' : v == true ? 'ใช่' : v == false ? 'ปิด' : '$v';
}

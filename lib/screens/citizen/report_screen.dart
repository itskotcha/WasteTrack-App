import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../app.dart';
import '../../data/complaint_repository.dart';
import '../../data/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/map_parts.dart';
import 'report_success_screen.dart';

/// P2 · ประชาชน: แจ้งปัญหาขยะ
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, this.route});

  /// เส้นทางของวันที่ประชาชนดูอยู่ (ใช้บอกว่าอยู่ใกล้จุดเก็บไหน)
  final RouteStatus? route;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  static const maxPhotos = 3;
  static const fallbackCenter = LatLng(19.8466, 99.2117); // อบต.แม่คะ

  final _detail = TextEditingController();
  final _phone = TextEditingController();
  ComplaintType? _type;
  final List<ComplaintPhoto> _photos = [];
  LatLng? _position;
  bool _pinnedByHand = false;
  bool _locating = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _detail.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final p = await AppServices.instance.device.currentPosition();
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (p != null) {
        _position = p;
        _pinnedByHand = false;
      }
    });
  }

  /// "วันที่ 2 · ใกล้จุด MK-02-003" หรือพิกัดถ้าไม่มีจุดเก็บใกล้ ๆ
  String _place(LatLng p) {
    final r = widget.route;
    if (r != null && r.bins.isNotEmpty) {
      const d = Distance();
      BinPoint? best;
      var bestM = double.infinity;
      for (final b in r.bins) {
        final m = d.as(LengthUnit.Meter, p, b.position);
        if (m < bestM) {
          bestM = m;
          best = b;
        }
      }
      if (best != null && bestM <= 1000) {
        return '${r.day.name} · ใกล้จุด ${best.code} (${bestM.round()} ม.)';
      }
    }
    return 'พิกัด ${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';
  }

  Future<void> _addPhoto() async {
    if (_photos.length >= maxPhotos) return;
    final camera = await showAppSheet<bool>(
      context,
      title: 'เพิ่มรูปถ่าย',
      children: (ctx) => [
        SheetRow(
          key: const Key('photo-camera'),
          divider: false,
          title: 'ถ่ายรูป',
          onTap: () => Navigator.of(ctx).pop(true),
        ),
        SheetRow(
          key: const Key('photo-gallery'),
          title: 'เลือกจากคลังภาพ',
          onTap: () => Navigator.of(ctx).pop(false),
        ),
      ],
    );
    if (camera == null || !mounted) return;
    try {
      final p = await AppServices.instance.device.pickPhoto(camera: camera);
      if (p != null && mounted) setState(() => _photos.add(p));
    } catch (e) {
      _snack('เปิด${camera ? 'กล้อง' : 'คลังภาพ'}ไม่ได้');
    }
  }

  Future<void> _pickLocation() async {
    final p = await Navigator.of(context).push<LatLng>(MaterialPageRoute(
      builder: (_) => LocationPickerScreen(
        initial: _position ?? _routeCenter() ?? fallbackCenter,
        bins: widget.route?.bins ?? const [],
      ),
    ));
    if (p != null && mounted) {
      setState(() {
        _position = p;
        _pinnedByHand = true;
      });
    }
  }

  LatLng? _routeCenter() {
    final bins = widget.route?.bins ?? const <BinPoint>[];
    if (bins.isEmpty) return null;
    final lat = bins.map((b) => b.position.latitude).reduce((a, b) => a + b) / bins.length;
    final lng = bins.map((b) => b.position.longitude).reduce((a, b) => a + b) / bins.length;
    return LatLng(lat, lng);
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _submit() async {
    final type = _type;
    final pos = _position;
    if (type == null) return _snack('เลือกประเภทปัญหาก่อน');
    if (pos == null) return _snack('ปักตำแหน่งที่เกิดปัญหาก่อน');
    if (_detail.text.trim().isEmpty && _photos.isEmpty) {
      return _snack('เล่ารายละเอียดหรือแนบรูปอย่างน้อย 1 อย่าง');
    }
    setState(() => _sending = true);
    try {
      final receipt = await AppServices.instance.complaints.submit(ComplaintDraft(
        type: type,
        detail: _detail.text.trim(),
        position: pos,
        place: _place(pos),
        routeCode: widget.route?.day.code,
        phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        photos: List.of(_photos),
      ));
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => ReportSuccessScreen(receipt: receipt, route: widget.route),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      final s = e.toString();
      _snack(s.contains('SocketException') || s.contains('host lookup')
          ? 'ส่งไม่ได้ ไม่มีสัญญาณอินเทอร์เน็ต ลองใหม่อีกครั้ง'
          : 'ส่งเรื่องไม่สำเร็จ ลองใหม่อีกครั้ง');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: const AppTopBar(title: 'แจ้งปัญหาขยะ', showBack: true),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          children: [
            const _Label('ประเภทปัญหา'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in ComplaintType.values)
                  _TypeChip(
                    key: ValueKey('type-${t.value}'),
                    label: t.label,
                    selected: _type == t,
                    onTap: () => setState(() => _type = t),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            const _Label('รายละเอียด'),
            _Field(
              key: const Key('detail-field'),
              controller: _detail,
              hint: 'เล่าสั้น ๆ ว่าเกิดอะไรขึ้น เช่น ขยะล้นถังมา 3 วันแล้ว',
              minLines: 3,
              maxLines: 5,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(child: _Label('รูปถ่าย')),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('ไม่เกิน $maxPhotos รูป',
                      style: AppText.caption.copyWith(color: c.textSecondary)),
                ),
              ],
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < _photos.length; i++)
                  _PhotoTile(
                    photo: _photos[i],
                    onRemove: () => setState(() => _photos.removeAt(i)),
                  ),
                if (_photos.length < maxPhotos) _UploadTile(onTap: _addPhoto),
              ],
            ),
            const SizedBox(height: 20),
            const _Label('ตำแหน่ง'),
            _MiniMap(
              position: _position,
              locating: _locating,
              pinnedByHand: _pinnedByHand,
              onTap: _pickLocation,
            ),
            if (_position != null) ...[
              const SizedBox(height: 6),
              Text(_place(_position!), style: AppText.caption.copyWith(color: c.textSecondary)),
            ],
            const SizedBox(height: 20),
            const _Label('เบอร์ติดต่อกลับ (ไม่บังคับ)'),
            _Field(
              key: const Key('phone-field'),
              controller: _phone,
              hint: '08x-xxx-xxxx',
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9\- ]')),
                LengthLimitingTextInputFormatter(12),
              ],
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomActionBar(
        children: [AppButton(label: 'ส่งเรื่อง', loading: _sending, onPressed: _submit)],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: AppText.label.copyWith(color: context.colors.textPrimary)),
      );
}

class _TypeChip extends StatelessWidget {
  const _TypeChip({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: selected ? c.tintAccent : c.bgSurface,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? c.accentPrimary : c.borderDefault),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            label,
            style: AppText.label.copyWith(color: selected ? c.accentPrimary : c.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.controller,
    required this.hint,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType,
    this.inputFormatters,
  });

  final TextEditingController controller;
  final String hint;
  final int minLines;
  final int maxLines;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    OutlineInputBorder border(Color col, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: col, width: w),
        );
    return TextField(
      controller: controller,
      minLines: minLines,
      maxLines: maxLines,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      style: AppText.body.copyWith(color: c.textPrimary),
      cursorColor: c.accentPrimary,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppText.body.copyWith(color: c.textSecondary),
        filled: true,
        fillColor: c.bgSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        enabledBorder: border(c.borderDefault),
        focusedBorder: border(c.accentPrimary, 2),
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.photo, required this.onRemove});

  final ComplaintPhoto photo;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(photo.bytes, fit: BoxFit.cover),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: Material(
              color: const Color(0x99000000),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onRemove,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: AppIcon('x', size: 16, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UploadTile extends StatelessWidget {
  const _UploadTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.borderDefault),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('add-photo'),
        onTap: onTap,
        child: SizedBox(
          width: 84,
          height: 84,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon('upload', size: 24, color: c.textSecondary),
              const SizedBox(height: 4),
              Text('เพิ่มรูป', style: AppText.caption.copyWith(color: c.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniMap extends StatelessWidget {
  const _MiniMap({
    required this.position,
    required this.locating,
    required this.pinnedByHand,
    required this.onTap,
  });

  final LatLng? position;
  final bool locating;
  final bool pinnedByHand;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = position;
    final pill = locating
        ? 'กำลังหาตำแหน่ง…'
        : p == null
            ? 'หาตำแหน่งไม่ได้ · แตะเพื่อปักเอง'
            : pinnedByHand
                ? 'ปักเองแล้ว · แตะเพื่อปักใหม่'
                : 'ตำแหน่งปัจจุบัน · แตะเพื่อปักใหม่';
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 120,
        child: Stack(
          children: [
            Positioned.fill(
              child: p == null || !AppServices.instance.showMap
                  ? Container(color: c.bgSubtle)
                  : IgnorePointer(
                      child: FlutterMap(
                        key: ValueKey(p),
                        options: MapOptions(initialCenter: p, initialZoom: 16),
                        children: [
                          const AppMapTiles(),
                          MarkerLayer(markers: [
                            Marker(
                              point: p,
                              width: 32,
                              height: 32,
                              alignment: Alignment.topCenter,
                              child: AppIcon('pin', size: 32, color: c.statusRequest),
                            ),
                          ]),
                        ],
                      ),
                    ),
            ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(key: const Key('location-map'), onTap: onTap),
              ),
            ),
            Positioned(
              left: 10,
              bottom: 10,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: c.overlaySurface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(pill, style: AppText.caption.copyWith(color: c.textPrimary)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ปักตำแหน่งเอง: แตะบนแผนที่เพื่อย้ายหมุด แล้วกดใช้ตำแหน่งนี้
class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({super.key, required this.initial, this.bins = const []});

  final LatLng initial;
  final List<BinPoint> bins;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  late LatLng _pin = widget.initial;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: const AppTopBar(title: 'ปักตำแหน่ง', showBack: true),
      body: Stack(
        children: [
          Positioned.fill(
            child: AppServices.instance.showMap
                ? FlutterMap(
                    options: MapOptions(
                      initialCenter: widget.initial,
                      initialZoom: 16,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                      onTap: (_, p) => setState(() => _pin = p),
                    ),
                    children: [
                      const AppMapTiles(),
                      MarkerLayer(markers: [
                        for (final b in widget.bins)
                          Marker(
                            point: b.position,
                            width: 22,
                            height: 22,
                            child: MapPinMarker(
                              label: '${b.seq}',
                              color: c.statusPending,
                              size: 20,
                            ),
                          ),
                        Marker(
                          point: _pin,
                          width: 40,
                          height: 40,
                          alignment: Alignment.topCenter,
                          child: AppIcon('pin', size: 40, color: c.statusRequest),
                        ),
                      ]),
                      const AppMapAttribution(),
                    ],
                  )
                : Container(color: c.bgSubtle),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: c.overlaySurface, borderRadius: BorderRadius.circular(12)),
              child: Text(
                'แตะบนแผนที่ตรงจุดที่เกิดปัญหา',
                style: AppText.label.copyWith(color: c.textPrimary),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        children: [
          AppButton(
            label: 'ใช้ตำแหน่งนี้',
            onPressed: () => Navigator.of(context).pop(_pin),
          ),
        ],
      ),
    );
  }
}

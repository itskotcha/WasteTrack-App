import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../app.dart';
import '../../data/app_prefs.dart';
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

  // ข้อมูลผู้แจ้ง
  final _name = TextEditingController();
  final _citizenId = TextEditingController();
  final _phone = TextEditingController();
  final _line = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  // รายละเอียดปัญหา
  final _detail = TextEditingController();
  // รายละเอียดสถานที่จัดเก็บขยะ
  final _villageName = TextEditingController();
  final _villageNo = TextEditingController();
  final _siteAddress = TextEditingController();
  bool _wantsService = false;

  /// ช่องที่จำค่าไว้ในเครื่องสำหรับการแจ้งครั้งถัดไป (ไม่รวมเลขบัตรประชาชน)
  late final Map<String, TextEditingController> _remembered = {
    'name': _name,
    'phone': _phone,
    'line': _line,
    'email': _email,
    'address': _address,
    'village_name': _villageName,
    'village_no': _villageNo,
  };

  bool _showErrors = false;
  ComplaintType? _type;
  final List<ComplaintPhoto> _photos = [];
  LatLng? _position;
  bool _pinnedByHand = false;
  bool _locating = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    for (final e in _remembered.entries) {
      e.value.text = AppPrefs.instance.reporterField(e.key) ?? '';
    }
    _locate();
  }

  @override
  void dispose() {
    for (final c in [
      _name, _citizenId, _phone, _line, _email, _address,
      _detail, _villageName, _villageNo, _siteAddress,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _cidDigits => _citizenId.text.replaceAll(RegExp(r'\D'), '');
  String get _phoneDigits => _phone.text.replaceAll(RegExp(r'\D'), '');

  String? get _nameError => _name.text.trim().isEmpty ? 'กรอกชื่อ-นามสกุล' : null;
  String? get _cidError {
    final d = _cidDigits;
    if (d.isEmpty) return 'กรอกเลขบัตรประจำตัวประชาชน';
    if (d.length != 13) return 'ต้องมี 13 หลัก (ตอนนี้ ${d.length} หลัก)';
    if (!isValidThaiCitizenId(d)) return 'เลขบัตรไม่ถูกต้อง ตรวจสอบอีกครั้ง';
    return null;
  }

  String? get _phoneError {
    final d = _phoneDigits;
    if (d.isEmpty) return 'กรอกเบอร์โทรศัพท์';
    if (d.length < 9 || d.length > 10 || !d.startsWith('0')) return 'เบอร์โทรไม่ถูกต้อง';
    return null;
  }

  String? get _emailError {
    final e = _email.text.trim();
    if (e.isEmpty) return null;
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e) ? null : 'รูปแบบอีเมลไม่ถูกต้อง';
  }

  String? _opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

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

  void _revalidate(String _) {
    if (_showErrors) setState(() {});
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _submit() async {
    final type = _type;
    final pos = _position;
    final firstError = _nameError ?? _cidError ?? _phoneError ?? _emailError;
    if (firstError != null) {
      setState(() => _showErrors = true);
      return _snack('ตรวจข้อมูลผู้แจ้ง: $firstError');
    }
    if (type == null) return _snack('เลือกประเภทปัญหาก่อน');
    if (pos == null) return _snack('ปักตำแหน่งที่เกิดปัญหาก่อน');
    if (_detail.text.trim().isEmpty && _photos.isEmpty) {
      return _snack('เล่ารายละเอียดหรือแนบรูปอย่างน้อย 1 อย่าง');
    }
    setState(() => _sending = true);
    try {
      final receipt = await AppServices.instance.complaints.submit(ComplaintDraft(
        reporter: Reporter(
          name: _name.text.trim(),
          citizenId: _cidDigits,
          phone: _phone.text.trim(),
          lineId: _opt(_line),
          email: _opt(_email),
          address: _opt(_address),
        ),
        site: CollectionSite(
          wantsService: _wantsService,
          villageName: _opt(_villageName),
          villageNo: _opt(_villageNo),
          address: _opt(_siteAddress),
        ),
        type: type,
        detail: _detail.text.trim(),
        position: pos,
        place: _place(pos),
        routeCode: widget.route?.day.code,
        photos: List.of(_photos),
      ));
      for (final e in _remembered.entries) {
        await AppPrefs.instance.setReporterField(e.key, e.value.text.trim());
      }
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FormSection('ข้อมูลผู้แจ้ง'),
            const FormLabel('ชื่อ-นามสกุล', required: true),
            FormBox(
              key: const Key('name-field'),
              controller: _name,
              hint: 'ชื่อ นามสกุล',
              errorText: _showErrors ? _nameError : null,
              onChanged: _revalidate,
            ),
            const SizedBox(height: 16),
            const FormLabel('เลขบัตรประจำตัวประชาชน', required: true),
            FormBox(
              key: const Key('citizen-id-field'),
              controller: _citizenId,
              hint: 'เลข 13 หลัก',
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(13),
              ],
              errorText: _showErrors ? _cidError : null,
              onChanged: _revalidate,
            ),
            const SizedBox(height: 16),
            const FormLabel('เบอร์โทรศัพท์', required: true),
            FormBox(
              key: const Key('phone-field'),
              controller: _phone,
              hint: '08x-xxx-xxxx',
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9\- ]')),
                LengthLimitingTextInputFormatter(12),
              ],
              errorText: _showErrors ? _phoneError : null,
              onChanged: _revalidate,
            ),
            const SizedBox(height: 16),
            const FormLabel('ID Line'),
            FormBox(key: const Key('line-field'), controller: _line, hint: 'ไม่บังคับ'),
            const SizedBox(height: 16),
            const FormLabel('Email'),
            FormBox(
              key: const Key('email-field'),
              controller: _email,
              hint: 'ไม่บังคับ',
              keyboardType: TextInputType.emailAddress,
              errorText: _showErrors ? _emailError : null,
              onChanged: _revalidate,
            ),
            const SizedBox(height: 16),
            const FormLabel('ที่อยู่'),
            FormBox(
              key: const Key('address-field'),
              controller: _address,
              hint: 'บ้านเลขที่ ถนน ตำบล',
              minLines: 2,
              maxLines: 3,
            ),
            const SizedBox(height: 28),
            const FormSection('รายละเอียดปัญหา'),
            const FormLabel('ประเภทปัญหา', required: true),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in ComplaintType.values)
                  TypeChip(
                    key: ValueKey('type-${t.value}'),
                    label: t.label,
                    selected: _type == t,
                    onTap: () => setState(() => _type = t),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            const FormLabel('รายละเอียด'),
            FormBox(
              key: const Key('detail-field'),
              controller: _detail,
              hint: 'เล่าสั้น ๆ ว่าเกิดอะไรขึ้น เช่น ขยะล้นถังมา 3 วันแล้ว',
              minLines: 3,
              maxLines: 5,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(child: FormLabel('รูปถ่าย')),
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
            const SizedBox(height: 28),
            const FormSection('รายละเอียดสถานที่จัดเก็บขยะ'),
            _ServiceCheck(
              value: _wantsService,
              onChanged: (v) => setState(() => _wantsService = v),
            ),
            const SizedBox(height: 16),
            const FormLabel('หมู่บ้าน'),
            FormBox(key: const Key('village-name-field'), controller: _villageName, hint: 'ชื่อหมู่บ้าน'),
            const SizedBox(height: 16),
            const FormLabel('หมู่ที่'),
            FormBox(
              key: const Key('village-no-field'),
              controller: _villageNo,
              hint: 'เช่น 6',
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(2),
              ],
            ),
            const SizedBox(height: 16),
            const FormLabel('ที่อยู่ของสถานที่ใช้บริการจัดเก็บขยะ หรือ จุดสังเกต'),
            FormBox(
              key: const Key('site-address-field'),
              controller: _siteAddress,
              hint: 'เช่น หน้าร้านค้า ข้างศาลาหมู่บ้าน',
              minLines: 2,
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            const FormLabel('ตำแหน่ง', required: true),
            MiniLocationMap(
              position: _position,
              locating: _locating,
              pinnedByHand: _pinnedByHand,
              onTap: _pickLocation,
            ),
            if (_position != null) ...[
              const SizedBox(height: 6),
              Text(_place(_position!), style: AppText.caption.copyWith(color: c.textSecondary)),
            ],
          ],
          ),
        ),
      ),
      bottomNavigationBar: BottomActionBar(
        children: [AppButton(label: 'ส่งเรื่อง', loading: _sending, onPressed: _submit)],
      ),
    );
  }
}

class FormSection extends StatelessWidget {
  const FormSection(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.borderDefault))),
      child: Text(text, style: AppText.headline.copyWith(color: c.textPrimary)),
    );
  }
}

class FormLabel extends StatelessWidget {
  const FormLabel(this.text, {super.key, this.required = false});
  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: text),
          if (required) TextSpan(text: ' *', style: TextStyle(color: c.statusFailed)),
        ]),
        style: AppText.label.copyWith(color: c.textPrimary),
      ),
    );
  }
}

/// ขอใช้บริการจัดเก็บขยะมูลฝอย (ข้อความตามแบบฟอร์มของ อบต.)
class _ServiceCheck extends StatelessWidget {
  const _ServiceCheck({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: value ? c.tintAccent : c.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: value ? c.accentPrimary : c.borderDefault),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('service-check'),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 14, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: value,
                onChanged: (v) => onChanged(v ?? false),
                activeColor: c.accentPrimary,
                side: BorderSide(color: c.textSecondary, width: 1.5),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    'ข้าพเจ้ามีความประสงค์ขอใช้บริการจัดเก็บขยะมูลฝอย '
                    'โดยจะชำระค่าธรรมเนียมบริการจัดเก็บขยะมูลฝอย',
                    style: AppText.body.copyWith(color: c.textPrimary),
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

class TypeChip extends StatelessWidget {
  const TypeChip({super.key, required this.label, required this.selected, required this.onTap});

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

class FormBox extends StatelessWidget {
  const FormBox({
    super.key,
    required this.controller,
    required this.hint,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType,
    this.inputFormatters,
    this.errorText,
    this.onChanged,
  });

  final String? errorText;
  final ValueChanged<String>? onChanged;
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
      onChanged: onChanged,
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
        errorText: errorText,
        errorStyle: AppText.caption.copyWith(color: c.statusFailed),
        errorBorder: border(c.statusFailed),
        focusedErrorBorder: border(c.statusFailed, 2),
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

class MiniLocationMap extends StatelessWidget {
  const MiniLocationMap({
    super.key,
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

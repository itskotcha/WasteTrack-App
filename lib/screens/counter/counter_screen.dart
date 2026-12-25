import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../../app.dart';
import '../../data/auth_repository.dart';
import '../../data/complaint_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu_sheet.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/app_top_bar.dart';
import '../../utils/thai_format.dart';
import '../citizen/receipt_screen.dart';
import '../citizen/report_screen.dart';

/// C1 · เคาน์เตอร์: เจ้าหน้าที่บันทึกเรื่องแทนประชาชนที่มาแจ้งที่ อบต.
class CounterScreen extends StatefulWidget {
  const CounterScreen({super.key, required this.account});

  final StaffAccount account;

  @override
  State<CounterScreen> createState() => _CounterScreenState();
}

class _CounterScreenState extends State<CounterScreen> {
  static const fallbackCenter = LatLng(19.8466, 99.2117); // อบต.แม่คะ

  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _detail = TextEditingController();
  String? _village;
  ComplaintType? _type;
  LatLng? _position;
  bool _pinnedByHand = false;
  bool _locating = true;
  bool _saving = false;
  bool _showErrors = false;
  int? _todayCount;

  @override
  void initState() {
    super.initState();
    _locate();
    _loadCount();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _detail.dispose();
    super.dispose();
  }

  String get _phoneDigits => _phone.text.replaceAll(RegExp(r'\D'), '');
  String? get _nameError => _name.text.trim().isEmpty ? 'กรอกชื่อผู้แจ้ง' : null;
  String? get _phoneError {
    final d = _phoneDigits;
    if (d.isEmpty) return 'กรอกเบอร์โทร';
    if (d.length < 9 || d.length > 10 || !d.startsWith('0')) return 'เบอร์โทรไม่ถูกต้อง';
    return null;
  }

  Future<void> _loadCount() async {
    try {
      final list = await AppServices.instance.complaints.counterToday();
      if (mounted) setState(() => _todayCount = list.length);
    } catch (_) {
      // ไม่มีสัญญาณ: ซ่อนตัวเลขไว้ก่อน
    }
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

  Future<void> _pickLocation() async {
    final p = await Navigator.of(context).push<LatLng>(MaterialPageRoute(
      builder: (_) => LocationPickerScreen(initial: _position ?? fallbackCenter),
    ));
    if (p != null && mounted) {
      setState(() {
        _position = p;
        _pinnedByHand = true;
      });
    }
  }

  Future<void> _pickVillage() async {
    List<String> villages;
    try {
      villages = await AppServices.instance.routeAdmin.villages();
    } catch (_) {
      return _snack('โหลดรายชื่อหมู่บ้านไม่ได้ ลองใหม่อีกครั้ง');
    }
    if (!mounted) return;
    final v = await showAppSheet<String>(
      context,
      title: 'เลือกหมู่บ้าน',
      children: (ctx) => [
        for (var i = 0; i < villages.length; i++)
          SheetRow(
            key: ValueKey('village-${villages[i]}'),
            divider: i > 0,
            title: _villageLabel(villages[i]),
            onTap: () => Navigator.of(ctx).pop(villages[i]),
          ),
      ],
    );
    if (v != null && mounted) setState(() => _village = v);
  }

  static String _villageLabel(String moo) => moo.startsWith('หมู่') ? moo : 'หมู่ $moo';

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  void _clear() {
    setState(() {
      _name.clear();
      _phone.clear();
      _detail.clear();
      _village = null;
      _type = null;
      _showErrors = false;
    });
    _locate();
  }

  Future<void> _save() async {
    final firstError = _nameError ?? _phoneError;
    if (firstError != null) {
      setState(() => _showErrors = true);
      return _snack(firstError);
    }
    final type = _type;
    final pos = _position;
    if (type == null) return _snack('เลือกประเภทปัญหาก่อน');
    if (pos == null) return _snack('ปักตำแหน่งที่เกิดปัญหาก่อน');
    setState(() => _saving = true);
    try {
      final village = _village;
      final receipt = await AppServices.instance.complaints.submitAtCounter(ComplaintDraft(
        atCounter: true,
        reporter: Reporter(name: _name.text.trim(), citizenId: '', phone: _phone.text.trim()),
        site: CollectionSite(villageNo: village),
        type: type,
        detail: _detail.text.trim(),
        position: pos,
        place: [
          if (village != null) _villageLabel(village),
          'พิกัด ${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}',
        ].join(' · '),
      ));
      if (!mounted) return;
      setState(() {
        _saving = false;
        _todayCount = (_todayCount ?? 0) + 1;
      });
      _clear();
      await _showSaved(receipt);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      final s = e.toString();
      _snack(s.contains('SocketException') || s.contains('host lookup')
          ? 'บันทึกไม่ได้ ไม่มีสัญญาณอินเทอร์เน็ต ลองใหม่อีกครั้ง'
          : 'บันทึกไม่สำเร็จ ลองใหม่อีกครั้ง');
    }
  }

  Future<void> _showSaved(ComplaintReceipt r) async {
    final print = await showAppSheet<bool>(
      context,
      title: 'บันทึกเรื่อง ${r.caseLabel} แล้ว',
      children: (ctx) => [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(
            'แจ้งเลขที่เรื่องให้ผู้แจ้งไว้ติดตาม หรือพิมพ์ใบรับเรื่องให้',
            style: AppText.body.copyWith(color: ctx.colors.textSecondary),
          ),
        ),
        SheetRow(
          key: const Key('counter-print'),
          divider: false,
          title: 'พิมพ์ใบรับเรื่อง',
          onTap: () => Navigator.of(ctx).pop(true),
        ),
        SheetRow(
          key: const Key('counter-next'),
          title: 'บันทึกเรื่องถัดไป',
          onTap: () => Navigator.of(ctx).pop(false),
        ),
      ],
    );
    if (print == true && mounted) {
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ReceiptScreen(receipt: r, autoAction: ReceiptAction.print),
      ));
    }
  }

  Future<void> _openToday() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CounterTodayScreen()));
    _loadCount();
  }

  void _revalidate(String _) {
    if (_showErrors) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final count = _todayCount;
    return Scaffold(
      appBar: AppTopBar(
        title: 'บันทึกแทนประชาชน',
        actions: [
          TopBarButton(icon: 'more', tooltip: 'เมนู', onPressed: () => showAppMenuSheet(context)),
        ],
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'เจ้าหน้าที่: ${widget.account.displayName}',
                      style: AppText.caption.copyWith(color: c.textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    key: const Key('counter-today'),
                    onPressed: _openToday,
                    child: Text(
                      count == null ? 'บันทึกวันนี้ ›' : 'บันทึกวันนี้ $count เรื่อง ›',
                      style: AppText.label.copyWith(color: c.accentPrimary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const FormLabel('ชื่อผู้แจ้ง', required: true),
                        FormBox(
                          key: const Key('counter-name'),
                          controller: _name,
                          hint: 'ชื่อ นามสกุล',
                          errorText: _showErrors ? _nameError : null,
                          onChanged: _revalidate,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const FormLabel('เบอร์โทร', required: true),
                        FormBox(
                          key: const Key('counter-phone'),
                          controller: _phone,
                          hint: '08x-xxx-xxxx',
                          keyboardType: TextInputType.phone,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'[0-9-]')),
                            LengthLimitingTextInputFormatter(12),
                          ],
                          errorText: _showErrors ? _phoneError : null,
                          onChanged: _revalidate,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const FormLabel('หมู่บ้าน'),
              Material(
                color: c.bgSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: c.borderDefault),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('counter-village'),
                  onTap: _pickVillage,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _village == null ? 'เลือกหมู่บ้าน' : _villageLabel(_village!),
                            style: AppText.body.copyWith(
                              color: _village == null ? c.textSecondary : c.textPrimary,
                            ),
                          ),
                        ),
                        AppIcon('list', size: 20, color: c.textSecondary),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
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
              const SizedBox(height: 16),
              const FormLabel('รายละเอียด'),
              FormBox(
                key: const Key('counter-detail'),
                controller: _detail,
                hint: 'เช่น ถังหน้าบ้านแตก ใช้ไม่ได้ ซอย 3',
                minLines: 2,
                maxLines: 4,
              ),
              const SizedBox(height: 16),
              const FormLabel('ตำแหน่ง (ปักตามที่ผู้แจ้งบอก)', required: true),
              MiniLocationMap(
                position: _position,
                locating: _locating,
                pinnedByHand: _pinnedByHand,
                onTap: _pickLocation,
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomActionBar(
        children: [
          AppButton(
            key: const Key('counter-clear'),
            label: 'ล้าง',
            kind: ButtonStyleKind.secondary,
            onPressed: _saving ? null : _clear,
          ),
          AppButton(
            key: const Key('counter-save'),
            label: 'บันทึกเรื่อง',
            loading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

/// เรื่องที่บันทึกที่เคาน์เตอร์วันนี้ · แตะเพื่อเปิด/พิมพ์ใบรับเรื่องอีกครั้ง
class CounterTodayScreen extends StatefulWidget {
  const CounterTodayScreen({super.key});

  @override
  State<CounterTodayScreen> createState() => _CounterTodayScreenState();
}

class _CounterTodayScreenState extends State<CounterTodayScreen> {
  late Future<List<CounterRecord>> _future = AppServices.instance.complaints.counterToday();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: const AppTopBar(title: 'บันทึกวันนี้', showBack: true),
      body: FutureBuilder<List<CounterRecord>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return Center(child: CircularProgressIndicator(color: c.accentPrimary));
          }
          if (snap.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('โหลดไม่ได้', style: AppText.body.copyWith(color: c.textSecondary)),
                  const SizedBox(height: 12),
                  AppButton(
                    label: 'ลองใหม่',
                    size: ButtonSize.medium,
                    kind: ButtonStyleKind.secondary,
                    onPressed: () => setState(() => _future = AppServices.instance.complaints.counterToday()),
                  ),
                ],
              ),
            );
          }
          final list = snap.data ?? const [];
          if (list.isEmpty) {
            return Center(
              child: Text('วันนี้ยังไม่มีเรื่องที่บันทึก', style: AppText.body.copyWith(color: c.textSecondary)),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final rec = list[i];
              final r = rec.receipt;
              final d = r.draft;
              final village = d.site.villageNo;
              return Material(
                color: c.bgSurface,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('counter-rec-${r.caseNo}'),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ReceiptScreen(receipt: r),
                  )),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${r.caseLabel} · ${d.type.label}',
                                style: AppText.label.copyWith(color: c.textPrimary),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  d.reporter.name,
                                  if (village != null) _CounterScreenState._villageLabel(village),
                                  '${ThaiFormat.time(r.createdAt)} น.',
                                ].join(' · '),
                                style: AppText.caption.copyWith(color: c.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        Text(rec.statusLabel, style: AppText.caption.copyWith(color: c.textSecondary)),
                        const SizedBox(width: 6),
                        Text('›', style: AppText.headline.copyWith(color: c.textSecondary)),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

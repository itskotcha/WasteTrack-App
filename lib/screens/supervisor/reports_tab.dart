import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../app.dart';
import '../../data/report_repository.dart';
import '../../data/route_admin_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_sheet.dart';
import 'village_summary_screen.dart';

/// S8 · รายงาน
class ReportsTab extends StatefulWidget {
  const ReportsTab({super.key});

  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
  late DateTime _from;
  late DateTime _to;
  String _periodLabel = '30 วันล่าสุด';
  String? _route;
  List<RouteInfo> _routes = const [];
  SupervisorReport? _data;
  String? _error;
  bool _loading = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _to = DateTime(now.year, now.month, now.day);
    _from = _to.subtract(const Duration(days: 29));
    _load();
    AppServices.instance.routeAdmin.routes().then((r) {
      if (mounted) setState(() => _routes = r);
    }, onError: (_) {});
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await AppServices.instance.reports.report(_from, _to, route: _route);
      if (mounted) {
        setState(() {
          _data = d;
          _error = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      final s = e.toString();
      setState(() => _error = s.contains('SocketException') || s.contains('host lookup')
          ? 'ไม่มีสัญญาณอินเทอร์เน็ต'
          : 'โหลดรายงานไม่ได้');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _rangeLabel {
    final f = ThaiFormat.date(_from);
    final t = ThaiFormat.date(_to);
    return f == t ? f : '$f – $t';
  }

  Future<void> _pickPeriod() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final v = await showAppSheet<String>(
      context,
      title: 'ช่วงเวลา',
      children: (ctx) => [
        for (final (i, label) in ['วันนี้', '7 วันล่าสุด', '30 วันล่าสุด', 'เดือนนี้', 'เลือกช่วงวันที่…'].indexed)
          SheetRow(
            key: ValueKey('period-$label'),
            divider: i > 0,
            title: label,
            onTap: () => Navigator.of(ctx).pop(label),
          ),
      ],
    );
    if (v == null || !mounted) return;
    DateTime from;
    DateTime to = today;
    switch (v) {
      case 'วันนี้':
        from = today;
      case '7 วันล่าสุด':
        from = today.subtract(const Duration(days: 6));
      case '30 วันล่าสุด':
        from = today.subtract(const Duration(days: 29));
      case 'เดือนนี้':
        from = DateTime(today.year, today.month, 1);
      default:
        final r = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2026, 1, 1),
          lastDate: today,
          initialDateRange: DateTimeRange(start: _from, end: _to),
        );
        if (r == null || !mounted) return;
        from = r.start;
        to = r.end;
    }
    setState(() {
      _from = from;
      _to = to;
      _periodLabel = v.endsWith('…') ? 'กำหนดเอง' : v;
    });
    _load();
  }

  Future<void> _pickRoute() async {
    final v = await showAppSheet<String>(
      context,
      title: 'เส้นทาง',
      children: (ctx) => [
        SheetRow(divider: false, title: 'ทุกเส้นทาง', onTap: () => Navigator.of(ctx).pop('')),
        for (final r in _routes)
          SheetRow(title: r.title, onTap: () => Navigator.of(ctx).pop(r.code)),
      ],
    );
    if (v == null || !mounted) return;
    setState(() => _route = v.isEmpty ? null : v);
    _load();
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  String get _fileBase {
    String d(DateTime x) => '${x.year}${x.month.toString().padLeft(2, '0')}${x.day.toString().padLeft(2, '0')}';
    return 'รายงาน-WasteTrack-${d(_from)}-${d(_to)}${_route == null ? '' : '-$_route'}';
  }

  Future<void> _exportCsv() async {
    final d = _data;
    if (d == null) return;
    if (d.roundRows.isEmpty) return _snack('ช่วงนี้ยังไม่มีรอบเก็บให้ส่งออก');
    final bytes = Uint8List.fromList(utf8.encode(d.toCsv()));
    try {
      await Share.shareXFiles(
        [XFile.fromData(bytes, mimeType: 'text/csv', name: '$_fileBase.csv')],
        fileNameOverrides: ['$_fileBase.csv'],
        subject: 'รายงาน WasteTrack $_rangeLabel',
      );
    } catch (_) {
      _snack('ส่งออก CSV ไม่ได้');
    }
  }

  Future<void> _exportPdf() async {
    final d = _data;
    if (d == null) return;
    setState(() => _exporting = true);
    try {
      final png = await _captureOffscreen(
        context,
        ReportPaper(report: d, rangeLabel: _rangeLabel, routeLabel: _routeLabel),
      );
      final doc = pw.Document(title: 'รายงาน WasteTrack $_rangeLabel', author: 'อบต.แม่คะ');
      final img = pw.MemoryImage(png);
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => pw.Align(alignment: pw.Alignment.topCenter, child: pw.Image(img, fit: pw.BoxFit.contain)),
      ));
      await Printing.sharePdf(bytes: await doc.save(), filename: '$_fileBase.pdf');
    } catch (_) {
      _snack('สร้างไฟล์ PDF ไม่ได้');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String get _routeLabel =>
      _route == null ? 'ทุกเส้นทาง' : (_routes.where((r) => r.code == _route).firstOrNull?.title ?? _route!);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = _data;
    return RefreshIndicator(
      color: c.accentPrimary,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _FilterButton(
                key: const Key('period-filter'),
                label: '$_periodLabel · $_rangeLabel',
                onTap: _pickPeriod,
              ),
              _FilterButton(key: const Key('route-filter'), label: _routeLabel, onTap: _pickRoute),
            ],
          ),
          const SizedBox(height: 12),
          if (d == null)
            Padding(
              padding: const EdgeInsets.only(top: 60),
              child: Center(
                child: _error == null
                    ? CircularProgressIndicator(color: c.accentPrimary)
                    : Text(_error!, style: AppText.body.copyWith(color: c.statusFailed)),
              ),
            )
          else ...[
            if (_loading) LinearProgressIndicator(minHeight: 2, color: c.accentPrimary),
            ReportBody(report: d),
            const SizedBox(height: 12),
            Material(
              color: c.bgSurface,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                key: const Key('open-villages'),
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => VillageSummaryScreen(report: d, rangeLabel: _rangeLabel),
                )),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      AppIcon('home', size: 22, color: c.accentPrimary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('สรุปรายหมู่บ้าน (${d.villages.length} หมู่)',
                            style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                      ),
                      Transform.rotate(
                        angle: 3.14159265,
                        child: AppIcon('arrow_left', size: 18, color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    key: const Key('export-csv'),
                    label: 'ส่งออก CSV',
                    kind: ButtonStyleKind.outline,
                    size: ButtonSize.medium,
                    onPressed: _exportCsv,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    key: const Key('export-pdf'),
                    label: 'ส่งออก PDF',
                    kind: ButtonStyleKind.outline,
                    size: ButtonSize.medium,
                    loading: _exporting,
                    onPressed: _exportPdf,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.bgSurface,
      shape: StadiumBorder(side: BorderSide(color: c.borderDefault)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text('$label ▾', style: AppText.caption.copyWith(color: c.textPrimary)),
        ),
      ),
    );
  }
}

String _pct(double? r) => r == null ? '—' : '${(r * 100).toStringAsFixed(1)}%';
String _hm(double? minutes) {
  if (minutes == null) return '—';
  final m = minutes.round();
  return '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')} ชม.';
}

/// เนื้อหารายงาน (ใช้ทั้งบนจอและในไฟล์ PDF)
class ReportBody extends StatelessWidget {
  const ReportBody({super.key, required this.report, this.colors});

  final SupervisorReport report;

  /// สีที่ใช้ (PDF ส่งสีโหมดสว่างมา)
  final AppColors? colors;

  @override
  Widget build(BuildContext context) {
    final c = colors ?? context.colors;
    final d = report;
    final maxReason = d.reasons.isEmpty ? 1 : d.reasons.map((r) => r.n).reduce((a, b) => a > b ? a : b);
    Widget card(String title, List<Widget> children) => Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: AppText.headline.copyWith(color: c.textPrimary)),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        );
    Widget kpi(String k, String label, String value, Color color, String caption) => Expanded(
          child: Container(
            key: Key(k),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(14)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppText.caption.copyWith(color: c.textSecondary)),
                Text(value, style: AppText.title.copyWith(color: color, fontSize: 24, height: 1.4)),
                Text(caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption.copyWith(color: c.textSecondary)),
              ],
            ),
          ),
        );
    Widget bar(double frac, Color color) => ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: frac.clamp(0.0, 1.0),
            minHeight: 7,
            color: color,
            backgroundColor: c.bgSubtle,
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          kpi('kpi-rate', 'เก็บสำเร็จ', _pct(d.rate), c.statusCollected, '${d.collected} / ${d.expected}'),
          const SizedBox(width: 10),
          kpi('kpi-rounds', 'รอบทั้งหมด', '${d.rounds}', c.textPrimary,
              d.roundsEnded == 0 ? 'ยังไม่มีรอบที่จบ' : 'เฉลี่ย ${_hm(d.avgMinutes)}'),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          kpi('kpi-missed', 'ข้าม / เก็บไม่ได้', '${d.skipped + d.failed}', c.statusFailed,
              'ข้าม ${d.skipped} · เก็บไม่ได้ ${d.failed}'),
          const SizedBox(width: 10),
          kpi('kpi-pin', 'หมุดคลาดเฉลี่ย',
              d.avgPinErrorM == null ? '—' : '${d.avgPinErrorM!.toStringAsFixed(1)} ม.', c.statusRequest,
              '${d.requestsApproved} คำขออนุมัติ'),
        ]),
        const SizedBox(height: 12),
        card('สาเหตุเก็บไม่ได้', [
          if (d.reasons.isEmpty)
            Text('ไม่มีจุดที่ข้ามหรือเก็บไม่ได้ในช่วงนี้', style: AppText.caption.copyWith(color: c.textSecondary)),
          for (final r in d.reasons)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(child: Text(r.reason, style: AppText.caption.copyWith(color: c.textPrimary))),
                    Text('${r.n}', style: AppText.caption.copyWith(color: c.textSecondary)),
                  ]),
                  const SizedBox(height: 4),
                  bar(r.n / maxReason, c.statusFailed),
                ],
              ),
            ),
        ]),
        const SizedBox(height: 12),
        card('ต่อเส้นทาง', [
          if (d.perRoute.isEmpty)
            Text('ยังไม่มีรอบเก็บในช่วงนี้', style: AppText.caption.copyWith(color: c.textSecondary)),
          for (final r in d.perRoute)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 56,
                    child: Text(r.code == 'TEST' ? 'ทดลอง' : r.code,
                        style: AppText.bodyStrong.copyWith(color: c.textPrimary)),
                  ),
                  Expanded(child: bar(r.rate ?? 0, c.statusCollected)),
                  const SizedBox(width: 10),
                  Text('${_pct(r.rate)} · ${r.rounds} รอบ',
                      style: AppText.caption.copyWith(color: c.textSecondary)),
                ],
              ),
            ),
        ]),
      ],
    );
  }
}

/// หน้ารายงานสำหรับ PDF (สีโหมดสว่างเสมอ)
class ReportPaper extends StatelessWidget {
  const ReportPaper({super.key, required this.report, required this.rangeLabel, required this.routeLabel});

  final SupervisorReport report;
  final String rangeLabel;
  final String routeLabel;

  @override
  Widget build(BuildContext context) {
    const c = AppColors.light;
    return Container(
      color: c.bgCanvas,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('รายงานการเก็บขยะ · อบต.แม่คะ', style: AppText.title.copyWith(color: c.textPrimary)),
          Text('$rangeLabel · $routeLabel', style: AppText.label.copyWith(color: c.textSecondary)),
          const SizedBox(height: 12),
          ReportBody(report: report, colors: c),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('รายหมู่บ้าน', style: AppText.headline.copyWith(color: c.textPrimary)),
                for (final v in report.villages)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: Text(v.label, style: AppText.caption.copyWith(color: c.textPrimary))),
                      Text('${_pct(v.rate)} · แจ้ง ${v.complaints}',
                          style: AppText.caption.copyWith(color: c.textSecondary)),
                    ]),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text('ออกโดยระบบ WasteTrack · ${ThaiFormat.dateTime(DateTime.now())}',
              style: AppText.caption.copyWith(color: c.textSecondary)),
        ],
      ),
    );
  }
}

/// วาดวิดเจ็ตนอกจอแล้วแปลงเป็นภาพ PNG (ใช้ทำ PDF ที่ภาษาไทยแสดงถูกต้อง)
Future<Uint8List> _captureOffscreen(BuildContext context, Widget child, {double width = 560}) async {
  final key = GlobalKey();
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -width - 200,
      top: 0,
      width: width,
      child: Material(
        type: MaterialType.transparency,
        child: RepaintBoundary(key: key, child: child),
      ),
    ),
  );
  Overlay.of(context).insert(entry);
  try {
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2.5);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    entry.remove();
  }
}

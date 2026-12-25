import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../data/complaint_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_top_bar.dart';

enum ReceiptAction { download, print }

/// P4 · ใบรับเรื่อง (ดูตัวอย่าง พิมพ์ หรือดาวน์โหลดเป็น PDF)
///
/// ใบรับเรื่องวาดด้วย Flutter แล้วแปลงเป็นภาพลงหน้า A4
/// เพื่อให้ตัวอักษรไทย (สระ วรรณยุกต์) แสดงถูกต้องเหมือนบนจอ
class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen({super.key, required this.receipt, this.autoAction});

  final ComplaintReceipt receipt;

  /// กดมาจากหน้า P3 ให้ทำต่อทันทีหลังเปิดหน้า
  final ReceiptAction? autoAction;

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  final _paperKey = GlobalKey();
  ReceiptAction? _busy;

  @override
  void initState() {
    super.initState();
    final a = widget.autoAction;
    if (a != null) {
      // รอให้ใบรับเรื่องวาดเสร็จก่อนจึงแปลงเป็น PDF
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) _run(a);
        });
      });
    }
  }

  Future<Uint8List> _buildPdf() async {
    final boundary = _paperKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final doc = pw.Document(title: 'ใบรับเรื่อง ${widget.receipt.caseLabel}', author: 'อบต.แม่คะ');
    final img = pw.MemoryImage(png!.buffer.asUint8List());
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => pw.Align(
        alignment: pw.Alignment.topCenter,
        child: pw.Image(img, fit: pw.BoxFit.contain),
      ),
    ));
    return doc.save();
  }

  Future<void> _run(ReceiptAction a) async {
    if (_busy != null) return;
    setState(() => _busy = a);
    try {
      final bytes = await _buildPdf();
      if (a == ReceiptAction.print) {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: widget.receipt.fileName);
      } else {
        await Printing.sharePdf(bytes: bytes, filename: widget.receipt.fileName);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(a == ReceiptAction.print ? 'เปิดหน้าพิมพ์ไม่ได้' : 'สร้างไฟล์ PDF ไม่ได้')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final r = widget.receipt;
    return Scaffold(
      appBar: AppTopBar(title: 'ใบรับเรื่อง ${r.caseLabel}', showBack: true),
      backgroundColor: c.bgSubtle,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Text(
            'ตัวอย่างไฟล์ ${r.fileName} · A4 · 1 หน้า',
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          RepaintBoundary(key: _paperKey, child: ReceiptPaper(receipt: r)),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        children: [
          AppButton(
            key: const Key('receipt-print'),
            label: 'พิมพ์',
            kind: ButtonStyleKind.outline,
            loading: _busy == ReceiptAction.print,
            onPressed: () => _run(ReceiptAction.print),
          ),
          AppButton(
            key: const Key('receipt-download'),
            label: 'ดาวน์โหลด PDF',
            loading: _busy == ReceiptAction.download,
            onPressed: () => _run(ReceiptAction.download),
          ),
        ],
      ),
    );
  }
}

/// กระดาษใบรับเรื่อง (สีคงที่ ไม่เปลี่ยนตามโหมดมืด เพราะใช้พิมพ์)
class ReceiptPaper extends StatelessWidget {
  const ReceiptPaper({super.key, required this.receipt});

  final ComplaintReceipt receipt;

  static const ink = Color(0xFF141A17);
  static const muted = Color(0xFF6B756E);
  static const line = Color(0xFFDBE0DB);

  static Widget _heading(String t) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(t, style: AppText.label.copyWith(color: ink, fontWeight: FontWeight.w600)),
      );

  static List<Widget> _rows(List<(String, String)> rows) => [
        for (final (label, value) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 112,
                  child: Text(label, style: AppText.label.copyWith(color: muted, fontSize: 13)),
                ),
                Expanded(child: Text(value)),
              ],
            ),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    final r = receipt;
    final d = r.draft;
    final rows = <(String, String)>[
      ('เลขที่เรื่อง', r.caseLabel),
      ('วันที่รับเรื่อง', '${ThaiFormat.dateTime(r.createdAt)} น.'),
      ('ช่องทาง', d.atCounter ? 'เคาน์เตอร์ อบต. (เจ้าหน้าที่บันทึกแทน)' : 'แอปพลิเคชัน (ประชาชน)'),
    ];
    final p = d.reporter;
    final reporterRows = <(String, String)>[
      ('ชื่อ-นามสกุล', p.name),
      if (p.citizenId.isNotEmpty) ('เลขบัตรประชาชน', p.maskedCitizenId),
      ('เบอร์โทรศัพท์', p.phone),
      if (p.lineId != null) ('ID Line', p.lineId!),
      if (p.email != null) ('Email', p.email!),
      ('ที่อยู่', p.address ?? '-'),
    ];
    final problemRows = <(String, String)>[
      ('ประเภทปัญหา', d.type.label),
      ('รายละเอียด', d.detail.isEmpty ? '-' : d.detail),
    ];
    final site = d.site;
    final village = [
      if (site.villageName != null) site.villageName!,
      if (site.villageNo != null) 'หมู่ที่ ${site.villageNo}',
    ].join(' ');
    final siteRows = <(String, String)>[
      ('ขอใช้บริการ', site.wantsService ? 'ขอใช้บริการจัดเก็บขยะ (ชำระค่าธรรมเนียม)' : '-'),
      ('หมู่บ้าน', village.isEmpty ? '-' : village),
      ('สถานที่/จุดสังเกต', site.address ?? '-'),
      ('ตำแหน่ง', d.place),
      ('พิกัด', '${d.position.latitude.toStringAsFixed(5)}, ${d.position.longitude.toStringAsFixed(5)}'),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: DefaultTextStyle(
        style: AppText.body.copyWith(color: ink, fontSize: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: ink, width: 1.5),
                  ),
                  child: Text('อบต.', style: AppText.caption.copyWith(color: ink, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('องค์การบริหารส่วนตำบลแม่คะ',
                          style: AppText.bodyStrong.copyWith(color: ink, fontWeight: FontWeight.w600)),
                      Text('อ.ฝาง จ.เชียงใหม่', style: AppText.caption.copyWith(color: muted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(height: 1, color: line),
            const SizedBox(height: 14),
            Text(
              'ใบรับแจ้งปัญหาขยะ',
              textAlign: TextAlign.center,
              style: AppText.headline.copyWith(color: ink),
            ),
            const SizedBox(height: 12),
            ..._rows(rows),
            _heading('ข้อมูลผู้แจ้ง'),
            ..._rows(reporterRows),
            _heading('รายละเอียดปัญหา'),
            ..._rows(problemRows),
            _heading('สถานที่จัดเก็บขยะ'),
            ..._rows(siteRows),
            const SizedBox(height: 10),
            Text('รูปที่แนบ', style: AppText.label.copyWith(color: muted, fontSize: 13)),
            const SizedBox(height: 6),
            if (d.photos.isEmpty)
              Container(
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(color: line),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('ไม่มีรูปแนบ', style: AppText.caption.copyWith(color: muted)),
              )
            else
              Row(
                children: [
                  for (final p in d.photos)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.memory(p.bytes, width: 88, height: 88, fit: BoxFit.cover),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 16),
            Container(height: 1, color: line),
            const SizedBox(height: 10),
            Text(
              'เอกสารนี้ออกโดยระบบ WasteTrack ใช้อ้างอิงเลขที่เรื่องเมื่อติดต่อ อบต.',
              textAlign: TextAlign.center,
              style: AppText.caption.copyWith(color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

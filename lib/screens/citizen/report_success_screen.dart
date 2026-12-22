import 'package:flutter/material.dart';

import '../../data/complaint_repository.dart';
import '../../data/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/thai_format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';
import 'receipt_screen.dart';
import 'report_screen.dart';

/// P3 · ส่งเรื่องเรียบร้อย
class ReportSuccessScreen extends StatelessWidget {
  const ReportSuccessScreen({super.key, required this.receipt, this.route});

  final ComplaintReceipt receipt;
  final RouteStatus? route;

  void _openReceipt(BuildContext context, ReceiptAction action) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ReceiptScreen(receipt: receipt, autoAction: action),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = receipt.draft;
    return Scaffold(
      appBar: const AppTopBar(title: 'แจ้งปัญหาขยะ', showBack: true),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        children: [
          Center(
            child: Container(
              width: 88,
              height: 88,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.tintCollected, shape: BoxShape.circle),
              child: AppIcon('check', size: 48, color: c.statusCollected),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'ส่งเรื่องเรียบร้อย',
            textAlign: TextAlign.center,
            style: AppText.title.copyWith(color: c.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            'เลขที่เรื่อง ${receipt.caseLabel}',
            textAlign: TextAlign.center,
            style: AppText.headline.copyWith(color: c.accentPrimary),
          ),
          const SizedBox(height: 8),
          Text(
            'เจ้าหน้าที่ อบต.แม่คะ จะตรวจสอบและส่งรถไปดำเนินการ\nใช้เลขที่เรื่องนี้อ้างอิงเมื่อติดต่อสอบถาม',
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(color: c.bgSurface, borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                _SummaryRow(label: 'ผู้แจ้ง', value: d.reporter.name),
                _SummaryRow(label: 'ประเภท', value: d.type.label),
                _SummaryRow(label: 'ตำแหน่ง', value: d.place),
                _SummaryRow(
                  label: 'เวลา',
                  value: ThaiFormat.dateTime(receipt.createdAt),
                  divider: false,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  key: const Key('success-download'),
                  label: 'ดาวน์โหลด PDF',
                  kind: ButtonStyleKind.secondary,
                  size: ButtonSize.medium,
                  onPressed: () => _openReceipt(context, ReceiptAction.download),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  key: const Key('success-print'),
                  label: 'พิมพ์',
                  kind: ButtonStyleKind.outline,
                  size: ButtonSize.medium,
                  onPressed: () => _openReceipt(context, ReceiptAction.print),
                ),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        children: [
          AppButton(
            label: 'แจ้งเรื่องใหม่',
            kind: ButtonStyleKind.secondary,
            onPressed: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => ReportScreen(route: route)),
            ),
          ),
          AppButton(
            label: 'กลับหน้าแรก',
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value, this.divider = true});

  final String label;
  final String value;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: divider ? Border(bottom: BorderSide(color: c.borderDefault)) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(label, style: AppText.label.copyWith(color: c.textSecondary)),
          ),
          Expanded(child: Text(value, style: AppText.body.copyWith(color: c.textPrimary))),
        ],
      ),
    );
  }
}

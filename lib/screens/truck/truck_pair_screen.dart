import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/app_prefs.dart';
import '../../data/truck_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_top_bar.dart';
import '../entry/role_select_screen.dart';
import 'truck_ready_screen.dart';

/// M1 · ผูกเครื่องกับรถ — สแกน QR จากหัวหน้างาน หรือกรอกทะเบียนรถ + รหัส
class TruckPairScreen extends StatefulWidget {
  const TruckPairScreen({super.key, this.notice});

  /// ข้อความแจ้งด้านบน เช่น หัวหน้างานยกเลิกเครื่องนี้แล้ว
  final String? notice;

  @override
  State<TruckPairScreen> createState() => _TruckPairScreenState();
}

class _TruckPairScreenState extends State<TruckPairScreen> {
  final _plate = TextEditingController();
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _plate.dispose();
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _finish(Future<TruckVehicle> Function() pair) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final v = await pair();
      await AppPrefs.instance.setTruckVehicle(v.id, v.plate);
      await AppPrefs.instance.setRole(AppRole.truck);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => TruckReadyScreen(plate: v.plate, justPaired: true)),
        (_) => false,
      );
    } on TruckPairException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'ผูกเครื่องไม่สำเร็จ ลองใหม่อีกครั้ง');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    final raw = await AppServices.instance.scanQr(context);
    if (raw == null || !mounted) return;
    final token = pairTokenFromQr(raw);
    if (token == null) {
      setState(() => _error = 'QR นี้ไม่ใช่ของ WasteTrack ใช้ QR จากหน้า "รถและอุปกรณ์" ของหัวหน้างาน');
      return;
    }
    await _finish(() => AppServices.instance.truck.pairWithToken(token));
  }

  Future<void> _manual() async {
    final plate = _plate.text.trim();
    final code = _code.text.trim();
    if (plate.isEmpty || code.isEmpty) {
      setState(() => _error = 'กรอกทะเบียนรถและรหัสผ่านของรถ');
      return;
    }
    await _finish(() => AppServices.instance.truck.pairWithCode(plate, code));
  }

  Future<void> _back() async {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
      return;
    }
    await AppPrefs.instance.setRole(null);
    nav.pushReplacement(MaterialPageRoute(builder: (_) => const RoleSelectScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return PopScope(
      canPop: Navigator.of(context).canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppTopBar(title: 'มือถือประจำรถ', showBack: true, onBack: _back),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.notice != null) ...[
                  Container(
                    key: const Key('pair-notice'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: c.tintSkipped, borderRadius: BorderRadius.circular(12)),
                    child: Text(widget.notice!, style: AppText.body.copyWith(color: c.textPrimary)),
                  ),
                  const SizedBox(height: 20),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 80,
                    height: 80,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.accentPrimary, borderRadius: BorderRadius.circular(20)),
                    child: AppIcon('truck', size: 40, color: c.textOnAccent),
                  ),
                ),
                const SizedBox(height: 20),
                Text('ผูกเครื่องนี้กับรถ', style: AppText.title.copyWith(color: c.textPrimary)),
                const SizedBox(height: 4),
                Text(
                  'ทำครั้งเดียวตอนติดตั้ง หลังจากนี้เปิดแอปแล้วเข้างานได้ทันที',
                  style: AppText.body.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: 24),
                AppButton(
                  key: const Key('scan-qr'),
                  label: 'สแกน QR จากหัวหน้างาน',
                  icon: AppIcon('qr', size: 22, color: c.textOnAccent),
                  loading: _busy,
                  onPressed: _scan,
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(child: Container(height: 1, color: c.borderDefault)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text('หรือกรอกรหัส', style: AppText.caption.copyWith(color: c.textSecondary)),
                    ),
                    Expanded(child: Container(height: 1, color: c.borderDefault)),
                  ],
                ),
                const SizedBox(height: 20),
                _Field(
                  key: const Key('plate-field'),
                  label: 'ทะเบียนรถ',
                  hint: 'เช่น 82-1234 ลำปาง',
                  controller: _plate,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _codeFocus.requestFocus(),
                ),
                const SizedBox(height: 16),
                _Field(
                  key: const Key('code-field'),
                  label: 'รหัสผ่านของรถ',
                  hint: 'รหัส 8 ตัวใต้ QR',
                  controller: _code,
                  focusNode: _codeFocus,
                  obscure: _obscure,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _manual(),
                  suffix: IconButton(
                    tooltip: _obscure ? 'แสดงรหัส' : 'ซ่อนรหัส',
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      color: c.textSecondary,
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, key: const Key('pair-error'), style: AppText.label.copyWith(color: c.statusFailed)),
                ],
                const SizedBox(height: 20),
                AppButton(
                  key: const Key('pair-button'),
                  label: 'เข้าสู่ระบบ',
                  kind: ButtonStyleKind.outline,
                  onPressed: _busy ? null : _manual,
                ),
                const SizedBox(height: 32),
                Text(
                  'รหัสใช้ได้ 10 นาทีหลังหัวหน้างานกดสร้าง ถ้าเปลี่ยนเครื่องหรือเครื่องหาย '
                  'ให้หัวหน้างานยกเลิกเครื่องเดิมในหน้า "รถและอุปกรณ์"',
                  style: AppText.caption.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.focusNode,
    this.obscure = false,
    this.textInputAction,
    this.onSubmitted,
    this.suffix,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final FocusNode? focusNode;
  final bool obscure;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    OutlineInputBorder border(Color col, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: col, width: w),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.label.copyWith(color: c.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          focusNode: focusNode,
          obscureText: obscure,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: textInputAction,
          onSubmitted: onSubmitted,
          style: AppText.body.copyWith(color: c.textPrimary),
          cursorColor: c.accentPrimary,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppText.body.copyWith(color: c.textSecondary),
            filled: true,
            fillColor: c.bgSurface,
            constraints: const BoxConstraints(minHeight: 56),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            suffixIcon: suffix,
            enabledBorder: border(c.borderDefault),
            focusedBorder: border(c.accentPrimary, 2),
          ),
        ),
      ],
    );
  }
}

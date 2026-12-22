import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/app_prefs.dart';
import '../../data/auth_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/app_top_bar.dart';
import '../entry/role_select_screen.dart';
import 'staff_gate.dart';

/// S1 · เข้าสู่ระบบหัวหน้างาน (หัวหน้าฝ่าย / เจ้าหน้าที่หน้าเคาน์เตอร์)
class StaffLoginScreen extends StatefulWidget {
  const StaffLoginScreen({super.key});

  @override
  State<StaffLoginScreen> createState() => _StaffLoginScreenState();
}

class _StaffLoginScreenState extends State<StaffLoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email.text = AppPrefs.instance.staffEmail ?? '';
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final email = _email.text.trim();
    if (email.isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'กรอกอีเมลและรหัสผ่าน');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final account = await AppServices.instance.auth.signIn(email, _password.text);
      await AppPrefs.instance.setStaffEmail(email);
      await AppPrefs.instance.setRole(AppRole.staff);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => staffHomeFor(account)),
        (_) => false,
      );
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'เข้าสู่ระบบไม่ได้ ลองใหม่อีกครั้ง');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// กลับหน้าแรก (ถ้าเปิดแอปมาที่หน้านี้เลย ให้ล้างบทบาทที่จำไว้ด้วย)
  Future<void> _back() async {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
      return;
    }
    await AppPrefs.instance.setRole(null);
    nav.pushReplacement(MaterialPageRoute(builder: (_) => const RoleSelectScreen()));
  }

  void _forgot() {
    showAppSheet<void>(
      context,
      title: 'ลืมรหัสผ่าน',
      children: (ctx) => const [
        SheetRow(
          icon: 'users',
          divider: false,
          title: 'ติดต่อผู้ดูแลระบบ',
          subtitle: 'แจ้งอีเมลที่ใช้เข้าสู่ระบบ ผู้ดูแลระบบจะตั้งรหัสผ่านใหม่ให้',
        ),
        SheetRow(
          icon: 'home',
          title: 'อบต.แม่คะ',
          subtitle: 'ติดต่อในวันและเวลาราชการ',
        ),
      ],
    );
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
        appBar: AppTopBar(title: 'เข้าสู่ระบบ', showBack: true, onBack: _back),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: 64,
                          height: 64,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.accentPrimary,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: AppIcon('truck', size: 32, color: c.textOnAccent),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text('สำหรับหัวหน้างาน', style: AppText.title.copyWith(color: c.textPrimary)),
                      const SizedBox(height: 4),
                      Text(
                        'ดูรถทุกคันสด อนุมัติคำขอแก้ตำแหน่ง แก้ลำดับจุด และดูรายงาน',
                        style: AppText.body.copyWith(color: c.textSecondary),
                      ),
                      const SizedBox(height: 20),
                      _LoginField(
                        key: const Key('email-field'),
                        label: 'อีเมล',
                        controller: _email,
                        hint: 'name@maekha.go.th',
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email, AutofillHints.username],
                        onSubmitted: (_) => _passwordFocus.requestFocus(),
                      ),
                      const SizedBox(height: 20),
                      _LoginField(
                        key: const Key('password-field'),
                        label: 'รหัสผ่าน',
                        controller: _password,
                        focusNode: _passwordFocus,
                        obscure: _obscure,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _signIn(),
                        suffix: IconButton(
                          tooltip: _obscure ? 'แสดงรหัสผ่าน' : 'ซ่อนรหัสผ่าน',
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(
                            _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                            color: c.textSecondary,
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          key: const Key('login-error'),
                          style: AppText.label.copyWith(color: c.statusFailed),
                        ),
                      ],
                      const SizedBox(height: 20),
                      AppButton(
                        key: const Key('login-button'),
                        label: 'เข้าสู่ระบบ',
                        loading: _busy,
                        onPressed: _signIn,
                      ),
                      const SizedBox(height: 20),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: InkWell(
                          onTap: _forgot,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              'ลืมรหัสผ่าน? ติดต่อผู้ดูแลระบบ',
                              style: AppText.label.copyWith(color: c.accentPrimary),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: c.bgSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            AppIcon('qr', size: 22, color: c.textSecondary),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'มือถือประจำรถไม่ต้องล็อกอิน ใช้ QR ผูกเครื่องกับรถ',
                                style: AppText.caption.copyWith(color: c.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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

class _LoginField extends StatelessWidget {
  const _LoginField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.focusNode,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.onSubmitted,
    this.suffix,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final FocusNode? focusNode;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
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
          enableSuggestions: !obscure,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          onSubmitted: onSubmitted,
          style: AppText.body.copyWith(color: c.textPrimary),
          cursorColor: c.accentPrimary,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppText.body.copyWith(color: c.textSecondary),
            filled: true,
            fillColor: c.bgSurface,
            constraints: const BoxConstraints(minHeight: 52),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            suffixIcon: suffix,
            enabledBorder: border(c.borderDefault),
            focusedBorder: border(c.accentPrimary, 2),
          ),
        ),
      ],
    );
  }
}

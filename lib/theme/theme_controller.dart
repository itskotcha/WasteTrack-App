import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// เก็บโหมดสว่าง/มืด และจำไว้ในเครื่อง
/// ค่าเริ่มต้นเป็นโหมดมืด เพราะรถเก็บขยะออกทำงานช่วงตี 3 ถึง 7 โมงเช้า
class ThemeController extends ChangeNotifier {
  ThemeController(this._mode, [this._prefs]);

  static const _key = 'theme_mode';

  ThemeMode _mode;
  final SharedPreferences? _prefs;

  ThemeMode get mode => _mode;
  bool get isDark => _mode == ThemeMode.dark;

  static Future<ThemeController> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    final mode = saved == 'light' ? ThemeMode.light : ThemeMode.dark;
    return ThemeController(mode, prefs);
  }

  void toggle() {
    _mode = isDark ? ThemeMode.light : ThemeMode.dark;
    _prefs?.setString(_key, isDark ? 'dark' : 'light');
    notifyListeners();
  }
}

/// ส่ง ThemeController ลงไปให้ทุกหน้าใช้ได้ (เช่นปุ่มสลับธีมบนแถบบน)
class ThemeScope extends InheritedNotifier<ThemeController> {
  const ThemeScope({
    super.key,
    required ThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static ThemeController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ThemeScope>()!.notifier!;
}

import 'package:flutter/material.dart';

import 'app.dart';
import 'data/app_prefs.dart';
import 'data/backend.dart';
import 'theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final themeController = await ThemeController.load();
  await AppPrefs.load();
  try {
    await Backend.init();
  } catch (e) {
    // เปิดแอปต่อได้ หน้าที่ใช้ข้อมูลจะแสดงว่าเชื่อมต่อไม่ได้
    debugPrint('Supabase init failed: $e');
  }
  AppServices.instance = AppServices();
  runApp(WasteTrackApp(themeController: themeController));
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/entry/role_select_screen.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

class WasteTrackApp extends StatelessWidget {
  const WasteTrackApp({super.key, required this.themeController});

  final ThemeController themeController;

  @override
  Widget build(BuildContext context) {
    return ThemeScope(
      controller: themeController,
      child: ListenableBuilder(
        listenable: themeController,
        builder: (context, _) {
          final dark = themeController.isDark;
          return MaterialApp(
            title: 'WasteTrack',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: themeController.mode,
            builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                  .copyWith(statusBarColor: Colors.transparent),
              child: child!,
            ),
            home: const RoleSelectScreen(),
          );
        },
      ),
    );
  }
}

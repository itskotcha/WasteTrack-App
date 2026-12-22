import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'app_icon.dart';
import 'app_top_bar.dart';

/// หน้าชั่วคราวสำหรับส่วนที่ยังไม่ได้พัฒนา (จะถูกแทนที่ทีละขั้น)
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    super.key,
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppTopBar(title: title, showBack: true),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: c.bgSubtle,
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: AppIcon('truck', size: 32, color: c.textSecondary),
              ),
              const SizedBox(height: 16),
              Text(
                'กำลังพัฒนา',
                style: AppText.title.copyWith(color: c.textPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                description,
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(color: c.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

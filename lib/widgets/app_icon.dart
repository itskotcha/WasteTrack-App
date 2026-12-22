import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// ไอคอนเส้นจากชุด icon/* ใน Figma (ไฟล์ `assets/icons/{name}.svg`)
/// สีของไอคอนกำหนดตอนใช้งาน จึงใช้ไฟล์เดียวได้ทั้งโหมดสว่างและมืด
class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {super.key, this.size = 24, this.color});

  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? Colors.white;
    return SvgPicture.asset(
      'assets/icons/$name.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(c, BlendMode.srcIn),
    );
  }
}

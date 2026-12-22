import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// เก็บข้อมูลไว้ในเครื่อง (ต้นแบบยังไม่ต่อ Supabase)
class Store {
  static const _kPoints = 'points';
  static const _kSettings = 'settings';
  static const _kLog = 'log';
  static const maxLogLines = 5000;

  Future<List<BinPoint>> loadPoints() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kPoints);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    final pts = [
      for (final e in list) BinPoint.fromJson(e as Map<String, dynamic>)
    ];
    pts.sort((a, b) => a.seq.compareTo(b.seq));
    return pts;
  }

  Future<void> savePoints(List<BinPoint> points) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
        _kPoints, jsonEncode([for (final p in points) p.toJson()]));
  }

  Future<Settings> loadSettings() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kSettings);
    if (raw == null) return Settings();
    return Settings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveSettings(Settings s) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kSettings, jsonEncode(s.toJson()));
  }

  Future<List<String>> loadLog() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getStringList(_kLog) ?? [];
  }

  Future<void> saveLog(List<String> lines) async {
    final sp = await SharedPreferences.getInstance();
    final keep = lines.length > maxLogLines
        ? lines.sublist(lines.length - maxLogLines)
        : lines;
    await sp.setStringList(_kLog, keep);
  }
}

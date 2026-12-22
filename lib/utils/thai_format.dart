/// รูปแบบวันเวลาแบบไทย เช่น "04:12", "27 พ.ย. 2569", "27 พ.ย. 2569 07:12"
class ThaiFormat {
  static const _months = [
    'ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.',
    'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.',
  ];

  static String _pad2(int v) => v.toString().padLeft(2, '0');

  static String time(DateTime t) => '${_pad2(t.hour)}:${_pad2(t.minute)}';

  static String date(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year + 543}';

  static String dateTime(DateTime t) => '${date(t)} ${time(t)}';

  static bool isToday(DateTime t, [DateTime? now]) {
    final n = now ?? DateTime.now();
    return t.year == n.year && t.month == n.month && t.day == n.day;
  }
}

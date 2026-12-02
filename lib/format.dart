import 'models.dart';

const _monthNames = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];

String monthName(int month) => _monthNames[month - 1];

/// "Aralık 2026"
String monthLabel(MonthKey key) {
  final d = monthStart(key);
  return '${monthName(d.month)} ${d.year}';
}

/// "Ara 26" (grafikler için kısa)
String monthShort(MonthKey key) {
  final d = monthStart(key);
  return '${monthName(d.month).substring(0, 3)} ${d.year % 100}';
}

/// "5 Aralık 2026"
String dateLabel(DateTime d) => '${d.day} ${monthName(d.month)} ${d.year}';

/// 1234.5 -> "1.234,50 ₺", 300 -> "300 ₺"
String money(double v) {
  final negative = v < 0;
  final cents = (v.abs() * 100).round();
  final whole = cents ~/ 100;
  final frac = cents % 100;
  final digits = whole.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  final fracPart = frac == 0 ? '' : ',${frac.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}$buf$fracPart ₺';
}

/// Kullanıcı girdisini sayıya çevirir: "1.250,50", "1250.5", "300" kabul edilir.
double? parseMoney(String input) {
  var s = input.trim().replaceAll('₺', '').replaceAll(' ', '');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) {
    s = s.replaceAll('.', '');
  }
  final v = double.tryParse(s);
  if (v == null || v < 0) return null;
  return v;
}

/// Para alanlarında başlangıç metni: 300 -> "300", 12.5 -> "12,50"
String moneyInput(double v) => v == v.roundToDouble()
    ? v.toInt().toString()
    : v.toStringAsFixed(2).replaceAll('.', ',');

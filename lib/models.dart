/// Veri modelleri. Hepsi JSON'a çevrilip yerel depoda saklanır.
library;

/// Ay anahtarı: "2026-12" formatında. Karşılaştırma için string sıralaması yeterli.
typedef MonthKey = String;

MonthKey monthKeyOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

DateTime monthStart(MonthKey key) {
  final parts = key.split('-');
  return DateTime(int.parse(parts[0]), int.parse(parts[1]));
}

MonthKey addMonths(MonthKey key, int delta) {
  final d = monthStart(key);
  return monthKeyOf(DateTime(d.year, d.month + delta));
}

/// [from] ve [to] dahil olmak üzere aradaki tüm aylar.
List<MonthKey> monthRange(MonthKey from, MonthKey to) {
  final result = <MonthKey>[];
  var m = from;
  while (m.compareTo(to) <= 0) {
    result.add(m);
    m = addMonths(m, 1);
  }
  return result;
}

class Person {
  Person({
    required this.id,
    required this.name,
    this.phone = '',
    this.note = '',
    this.customFee,
    required this.startMonth,
    this.endMonth,
  });

  final String id;
  String name;
  String phone;
  String note;

  /// Kişiye özel aylık ücret. Boşsa genel ücret uygulanır.
  double? customFee;

  /// Kişinin ödemeye dahil olduğu ilk ay.
  MonthKey startMonth;

  /// Pasife alındıysa dahil olduğu son ay. null = aktif.
  MonthKey? endMonth;

  bool get active => endMonth == null;

  bool isMemberIn(MonthKey m) =>
      startMonth.compareTo(m) <= 0 &&
      (endMonth == null || m.compareTo(endMonth!) <= 0);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'phone': phone,
    'note': note,
    'customFee': customFee,
    'startMonth': startMonth,
    'endMonth': endMonth,
  };

  factory Person.fromJson(Map<String, dynamic> j) => Person(
    id: j['id'] as String,
    name: j['name'] as String,
    phone: (j['phone'] as String?) ?? '',
    note: (j['note'] as String?) ?? '',
    customFee: (j['customFee'] as num?)?.toDouble(),
    startMonth: j['startMonth'] as String,
    endMonth: j['endMonth'] as String?,
  );
}

/// Bir kişinin bir aydaki ödeme kaydı.
class Payment {
  Payment({
    required this.personId,
    required this.month,
    this.amount = 0,
    this.exempt = false,
    required this.date,
  });

  final String personId;
  final MonthKey month;
  double amount;

  /// O ay ödemeden muaf (izin, tatil vb.).
  bool exempt;
  DateTime date;

  Map<String, dynamic> toJson() => {
    'personId': personId,
    'month': month,
    'amount': amount,
    'exempt': exempt,
    'date': date.toIso8601String(),
  };

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
    personId: j['personId'] as String,
    month: j['month'] as String,
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
    exempt: (j['exempt'] as bool?) ?? false,
    date: DateTime.parse(j['date'] as String),
  );
}

/// Kasadan yapılan harcama (çay, şeker, bardak vb.).
class Expense {
  Expense({
    required this.id,
    required this.date,
    required this.description,
    required this.amount,
  });

  final String id;
  DateTime date;
  String description;
  double amount;

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'description': description,
    'amount': amount,
  };

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
    id: j['id'] as String,
    date: DateTime.parse(j['date'] as String),
    description: j['description'] as String,
    amount: (j['amount'] as num).toDouble(),
  );
}

/// Genel aylık ücretin hangi aydan itibaren geçerli olduğu.
/// Ücret değişince geçmiş ayların tutarı bozulmasın diye geçmiş tutulur.
class FeeChange {
  FeeChange({required this.fromMonth, required this.fee});

  final MonthKey fromMonth;
  final double fee;

  Map<String, dynamic> toJson() => {'fromMonth': fromMonth, 'fee': fee};

  factory FeeChange.fromJson(Map<String, dynamic> j) => FeeChange(
    fromMonth: j['fromMonth'] as String,
    fee: (j['fee'] as num).toDouble(),
  );
}

enum PayStatus { paid, partial, unpaid, exempt }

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
    this.groupId,
    required this.startMonth,
    this.endMonth,
  });

  final String id;
  String name;
  String phone;
  String note;

  /// Kişiye özel aylık ücret. Boşsa genel ücret uygulanır.
  double? customFee;

  /// Bağlı olduğu ödeme grubu (ör. "Yazılımcılar"). null = grupsuz.
  String? groupId;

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
    'groupId': groupId,
    'startMonth': startMonth,
    'endMonth': endMonth,
  };

  factory Person.fromJson(Map<String, dynamic> j) => Person(
    id: j['id'] as String,
    name: j['name'] as String,
    phone: (j['phone'] as String?) ?? '',
    note: (j['note'] as String?) ?? '',
    customFee: (j['customFee'] as num?)?.toDouble(),
    groupId: j['groupId'] as String?,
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
    this.fee,
    required this.date,
    Map<String, double>? collectedBy,
  }) : collectedBy = collectedBy ?? {};

  final String personId;
  final MonthKey month;
  double amount;

  /// O ay ödemeden muaf (izin, tatil vb.).
  bool exempt;

  /// Kayıt anında o ay için beklenen ücret. Kişinin grubu/ücreti sonradan
  /// değişse bile geçmiş ödemelerin durumu (ödendi/kısmi) bozulmaz.
  double? fee;
  DateTime date;

  /// Parayı hangi yöneticinin aldığı: e-posta -> tutar. Kısmi ödemeleri farklı
  /// yöneticiler alabilir. Toplamı [amount]'tan azsa kalan "kayıtsız"dır
  /// (eski sürüm kayıtları, yerel mod).
  final Map<String, double> collectedBy;

  double get unassigned {
    final r = amount - collectedBy.values.fold(0.0, (s, v) => s + v);
    return r > 0.001 ? r : 0;
  }

  Map<String, dynamic> toJson() => {
    'personId': personId,
    'month': month,
    'amount': amount,
    'exempt': exempt,
    'fee': fee,
    'date': date.toIso8601String(),
    if (collectedBy.isNotEmpty)
      'collectedBy': [
        for (final e in collectedBy.entries) {'by': e.key, 'amount': e.value},
      ],
  };

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
    personId: j['personId'] as String,
    month: j['month'] as String,
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
    exempt: (j['exempt'] as bool?) ?? false,
    fee: (j['fee'] as num?)?.toDouble(),
    date: DateTime.parse(j['date'] as String),
    collectedBy: {
      for (final c in ((j['collectedBy'] as List?) ?? const []).cast<Map>())
        c['by'] as String: (c['amount'] as num).toDouble(),
    },
  );
}

/// Kasadan yapılan harcama (çay, şeker, bardak vb.).
class Expense {
  Expense({
    required this.id,
    required this.date,
    this.category,
    this.description = '',
    required this.amount,
    this.paidBy,
  });

  final String id;
  DateTime date;

  /// Harcama kalemi (Çay, Ihlamur, Şeker...). Eski kayıtlarda boş olabilir.
  String? category;

  /// İsteğe bağlı açıklama (ör. "5 kg").
  String description;
  double amount;

  /// Parayı kasadan kim harcadı (yönetici e-postası). Yerel modda boş.
  String? paidBy;

  /// Listede gösterilecek başlık.
  String get title => category ?? description;

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'category': category,
    'description': description,
    'amount': amount,
    if (paidBy != null) 'paidBy': paidBy,
  };

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
    id: j['id'] as String,
    date: DateTime.parse(j['date'] as String),
    category: j['category'] as String?,
    description: (j['description'] as String?) ?? '',
    amount: (j['amount'] as num).toDouble(),
    paidBy: j['paidBy'] as String?,
  );
}

/// Yöneticiler arası para teslimi (ör. Ali kasadaki 1.500 ₺'yi Veli'ye verdi).
class Handover {
  Handover({
    required this.id,
    required this.date,
    required this.from,
    required this.to,
    required this.amount,
    this.note = '',
    this.recordedBy,
  });

  final String id;
  final DateTime date;

  /// Parayı veren ve alan yöneticinin e-postası.
  final String from;
  final String to;
  final double amount;
  final String note;

  /// Kaydı giren yönetici.
  final String? recordedBy;

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'from': from,
    'to': to,
    'amount': amount,
    'note': note,
    if (recordedBy != null) 'recordedBy': recordedBy,
  };

  factory Handover.fromJson(Map<String, dynamic> j) => Handover(
    id: j['id'] as String,
    date: DateTime.parse(j['date'] as String),
    from: j['from'] as String,
    to: j['to'] as String,
    amount: (j['amount'] as num).toDouble(),
    note: (j['note'] as String?) ?? '',
    recordedBy: j['recordedBy'] as String?,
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

/// Ön tanımlı ödeme grubu: aynı ücreti ödeyen kişiler (ör. Analistler 340 ₺).
class PayGroup {
  PayGroup({required this.id, required this.name, required this.feeHistory});

  final String id;
  String name;

  /// Grubun ücret geçmişi; değişiklik seçilen aydan itibaren geçerli olur.
  final List<FeeChange> feeHistory;

  double feeFor(MonthKey m) {
    var fee = feeHistory.first.fee;
    for (final f in feeHistory) {
      if (f.fromMonth.compareTo(m) <= 0) fee = f.fee;
    }
    return fee;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'feeHistory': feeHistory.map((e) => e.toJson()).toList(),
  };

  factory PayGroup.fromJson(Map<String, dynamic> j) => PayGroup(
    id: j['id'] as String,
    name: j['name'] as String,
    feeHistory:
        ((j['feeHistory'] as List?) ?? const [])
            .cast<Map<String, dynamic>>()
            .map(FeeChange.fromJson)
            .toList()
          ..sort((a, b) => a.fromMonth.compareTo(b.fromMonth)),
  );
}

enum PayStatus { paid, partial, unpaid, exempt }

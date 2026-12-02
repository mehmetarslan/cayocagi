import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Verinin nereye kaydedileceğini soyutlar (telefon veya bulut).
abstract class StoreSync {
  /// İlk veriyi yükler ve (bulutta) uzaktan gelen değişiklikleri dinlemeye başlar.
  Future<void> attach(AppStore store);

  /// Store'daki değişiklikleri kalıcı hale getirir.
  Future<void> push(AppStore store);

  void dispose() {}
}

/// Tüm veriyi telefonda tek bir JSON olarak saklar (bulutsuz mod ve testler).
class LocalSync implements StoreSync {
  static const storageKey = 'cayocagi_data_v1';
  SharedPreferences? _prefs;

  @override
  Future<void> attach(AppStore store) async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString(storageKey);
    if (raw != null) {
      store.replaceAllFromJson(jsonDecode(raw) as Map<String, dynamic>);
    }
  }

  @override
  Future<void> push(AppStore store) async {
    await _prefs?.setString(storageKey, jsonEncode(store.toJson()));
  }

  @override
  void dispose() {}

  /// Telefonda eski (bulut öncesi) veri var mı? Varsa JSON'unu döner.
  static Future<Map<String, dynamic>?> readLegacy() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null) return null;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final hasData = [
      'people',
      'expenses',
    ].any((k) => ((j[k] as List?) ?? const []).isNotEmpty);
    return hasData ? j : null;
  }
}

/// Uygulamanın tüm verisi ve iş kuralları.
/// Veriler cihazda (SharedPreferences) tek bir JSON olarak saklanır.
class AppStore extends ChangeNotifier {
  AppStore({DateTime Function()? clock, StoreSync? sync})
    : _clock = clock ?? DateTime.now,
      sync = sync ?? LocalSync();

  final StoreSync sync;
  static const defaultFee = 300.0;
  static const defaultDueDay = 10;

  final DateTime Function() _clock;

  final List<Person> people = [];
  final List<Payment> payments = [];
  final List<Expense> expenses = [];
  final List<FeeChange> feeHistory = [];
  final List<PayGroup> groups = [];

  /// Harcama kalemleri (kullanıcı ekleyip silebilir).
  final List<String> expenseCategories = [...defaultCategories];

  static const defaultCategories = [
    'Çay',
    'Şeker',
    'Bardak',
    'Su',
    'Kahve',
    'Ihlamur',
    'Yeşil çay',
  ];

  /// Ayın kaçına kadar ödeme yapılmalı.
  int dueDay = defaultDueDay;

  /// Kasada uygulama kullanılmaya başlamadan önce olan para.
  double openingBalance = 0;

  DateTime get now => _clock();
  MonthKey get currentMonth => monthKeyOf(now);

  // ---------------------------------------------------------------------------
  // Kalıcılık
  // ---------------------------------------------------------------------------

  Future<void> load() async {
    await sync.attach(this);
    _afterLoad();
    notifyListeners();
  }

  @override
  void dispose() {
    sync.dispose();
    super.dispose();
  }

  /// Tüm veriyi JSON'dan değiştirir (yerel yükleme, yedekten dönüş).
  void replaceAllFromJson(Map<String, dynamic> j) => _fromJson(j);

  // --- Bulut senkronu için koleksiyon bazlı erişim ---------------------------

  static const collections = ['people', 'payments', 'expenses', 'groups'];

  /// Koleksiyondaki kayıtlar: belge kimliği -> JSON.
  Map<String, Map<String, dynamic>> collectionDocs(String name) =>
      switch (name) {
        'people' => {for (final p in people) p.id: p.toJson()},
        'payments' => {
          for (final p in payments) '${p.personId}_${p.month}': p.toJson(),
        },
        'expenses' => {for (final e in expenses) e.id: e.toJson()},
        'groups' => {for (final g in groups) g.id: g.toJson()},
        _ => throw ArgumentError(name),
      };

  /// Uzaktan gelen koleksiyon içeriğiyle yerel listeyi değiştirir.
  void setCollectionFromRemote(String name, List<Map<String, dynamic>> docs) {
    switch (name) {
      case 'people':
        people
          ..clear()
          ..addAll(docs.map(Person.fromJson));
      case 'payments':
        payments
          ..clear()
          ..addAll(docs.map(Payment.fromJson));
      case 'expenses':
        expenses
          ..clear()
          ..addAll(docs.map(Expense.fromJson));
      case 'groups':
        groups
          ..clear()
          ..addAll(
            docs.map(PayGroup.fromJson).where((g) => g.feeHistory.isNotEmpty),
          );
    }
    notifyListeners();
  }

  /// Ocağa ait ayarlar (ücret geçmişi, son ödeme günü, kalemler...).
  Map<String, dynamic> settingsJson() => {
    'dueDay': dueDay,
    'openingBalance': openingBalance,
    'feeHistory': feeHistory.map((e) => e.toJson()).toList(),
    'expenseCategories': expenseCategories,
  };

  void setSettingsFromRemote(Map<String, dynamic> j) {
    dueDay = (j['dueDay'] as num?)?.toInt() ?? defaultDueDay;
    openingBalance = (j['openingBalance'] as num?)?.toDouble() ?? 0;
    final fees = ((j['feeHistory'] as List?) ?? const [])
        .cast<Map<String, dynamic>>()
        .map(FeeChange.fromJson)
        .toList();
    feeHistory
      ..clear()
      ..addAll(
        fees.isEmpty
            ? [FeeChange(fromMonth: '2000-01', fee: defaultFee)]
            : fees,
      )
      ..sort((a, b) => a.fromMonth.compareTo(b.fromMonth));
    final cats = (j['expenseCategories'] as List?)?.cast<String>();
    expenseCategories
      ..clear()
      ..addAll(cats ?? defaultCategories);
    notifyListeners();
  }

  /// Bulutta eksik ödeme ücretlerini tamamlamak gibi yükleme sonrası düzeltmeler.
  void afterLoad() => _afterLoad();

  /// Eksik varsayılanları tamamlar, eski sürüm verisini günceller.
  void _afterLoad() {
    if (feeHistory.isEmpty) {
      feeHistory.add(FeeChange(fromMonth: '2000-01', fee: defaultFee));
    }
    // v1.0 kayıtlarında ödeme anındaki ücret yoktu: şimdiki kurala göre doldur.
    for (final pay in payments) {
      if (pay.fee != null || pay.exempt) continue;
      final person = personById(pay.personId);
      if (person != null) pay.fee = feeFor(person, pay.month);
    }
  }

  Future<void> _save() async {
    notifyListeners();
    await sync.push(this);
  }

  Map<String, dynamic> toJson() => {
    'version': 2,
    'dueDay': dueDay,
    'openingBalance': openingBalance,
    'feeHistory': feeHistory.map((e) => e.toJson()).toList(),
    'groups': groups.map((e) => e.toJson()).toList(),
    'expenseCategories': expenseCategories,
    'people': people.map((e) => e.toJson()).toList(),
    'payments': payments.map((e) => e.toJson()).toList(),
    'expenses': expenses.map((e) => e.toJson()).toList(),
  };

  void _fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(String k) =>
        ((j[k] as List?) ?? const []).cast<Map<String, dynamic>>();
    dueDay = (j['dueDay'] as num?)?.toInt() ?? defaultDueDay;
    openingBalance = (j['openingBalance'] as num?)?.toDouble() ?? 0;
    feeHistory
      ..clear()
      ..addAll(list('feeHistory').map(FeeChange.fromJson));
    feeHistory.sort((a, b) => a.fromMonth.compareTo(b.fromMonth));
    groups
      ..clear()
      ..addAll(list('groups').map(PayGroup.fromJson))
      ..removeWhere((g) => g.feeHistory.isEmpty);
    final cats = (j['expenseCategories'] as List?)?.cast<String>();
    expenseCategories
      ..clear()
      ..addAll(cats ?? defaultCategories);
    people
      ..clear()
      ..addAll(list('people').map(Person.fromJson));
    payments
      ..clear()
      ..addAll(list('payments').map(Payment.fromJson));
    expenses
      ..clear()
      ..addAll(list('expenses').map(Expense.fromJson));
  }

  /// Yedek metnini (JSON) döner.
  String exportBackup() => const JsonEncoder.withIndent(' ').convert(toJson());

  /// Yedekten geri yükler. Geçersizse [FormatException] fırlatır, mevcut veri bozulmaz.
  Future<void> importBackup(String text) async {
    final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(text) as Map<String, dynamic>;
      // Önce ayrı bir nesnede deneyerek doğrula.
      AppStore(sync: _NoSync())._fromJson(decoded);
    } catch (e) {
      throw const FormatException('Yedek metni okunamadı.');
    }
    _fromJson(decoded);
    _afterLoad();
    await _save();
  }

  Future<void> resetAll() async {
    people.clear();
    payments.clear();
    expenses.clear();
    groups.clear();
    expenseCategories
      ..clear()
      ..addAll(defaultCategories);
    feeHistory
      ..clear()
      ..add(FeeChange(fromMonth: '2000-01', fee: defaultFee));
    dueDay = defaultDueDay;
    openingBalance = 0;
    await _save();
  }

  String _newId() =>
      '${now.microsecondsSinceEpoch}${Random().nextInt(1 << 20)}';

  // ---------------------------------------------------------------------------
  // Ücret ve ayarlar
  // ---------------------------------------------------------------------------

  /// Genel aylık ücret (o ay için geçerli olan).
  double generalFeeFor(MonthKey m) {
    var fee = defaultFee;
    for (final f in feeHistory) {
      if (f.fromMonth.compareTo(m) <= 0) fee = f.fee;
    }
    return fee;
  }

  double get currentGeneralFee => generalFeeFor(currentMonth);

  /// Kişinin o ay için ücreti. Öncelik: kişiye özel > grup > genel ücret.
  double feeFor(Person p, MonthKey m) =>
      p.customFee ?? groupById(p.groupId)?.feeFor(m) ?? generalFeeFor(m);

  /// O ay beklenen tutar: ödeme kaydedildiyse o andaki ücret, yoksa güncel kural.
  double dueFor(Person p, MonthKey m) =>
      paymentFor(p.id, m)?.fee ?? feeFor(p, m);

  /// Ücretin nereden geldiğini anlatan kısa metin.
  String feeSourceOf(Person p) {
    if (p.customFee != null) return 'kişiye özel';
    final g = groupById(p.groupId);
    return g != null ? g.name : 'genel ücret';
  }

  // ---------------------------------------------------------------------------
  // Ödeme grupları
  // ---------------------------------------------------------------------------

  List<PayGroup> get sortedGroups =>
      [...groups]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  PayGroup? groupById(String? id) {
    if (id == null) return null;
    for (final g in groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  List<Person> membersOfGroup(PayGroup g) =>
      people.where((p) => p.groupId == g.id).toList()..sort(_byName);

  Future<PayGroup> addGroup(String name, double fee) async {
    final g = PayGroup(
      id: _newId(),
      name: name.trim(),
      // Yeni grubun ücreti geçmiş aylar için de geçerli sayılır;
      // önceden kaydedilmiş ödemeler kendi ücretini koruduğu için bozulmaz.
      feeHistory: [FeeChange(fromMonth: '2000-01', fee: fee)],
    );
    groups.add(g);
    await _save();
    return g;
  }

  Future<void> renameGroup(PayGroup g, String name) async {
    g.name = name.trim();
    await _save();
  }

  /// Grubun ücretini [fromMonth] ayından itibaren değiştirir.
  Future<void> setGroupFee(
    PayGroup g,
    double fee, {
    MonthKey? fromMonth,
  }) async {
    final from = fromMonth ?? currentMonth;
    g.feeHistory
      ..removeWhere((f) => f.fromMonth.compareTo(from) >= 0)
      ..add(FeeChange(fromMonth: from, fee: fee))
      ..sort((a, b) => a.fromMonth.compareTo(b.fromMonth));
    await _save();
  }

  /// Grubun üyelerini belirler: [personIds] gruba alınır, diğer üyeler çıkarılır.
  Future<void> setGroupMembers(PayGroup g, Set<String> personIds) async {
    for (final p in people) {
      if (personIds.contains(p.id)) {
        p.groupId = g.id;
      } else if (p.groupId == g.id) {
        p.groupId = null;
      }
    }
    await _save();
  }

  /// Grubu siler; üyeleri grupsuz kalır (genel ücrete döner).
  Future<void> deleteGroup(PayGroup g) async {
    for (final p in people) {
      if (p.groupId == g.id) p.groupId = null;
    }
    groups.removeWhere((x) => x.id == g.id);
    await _save();
  }

  /// Genel ücreti [fromMonth] ayından itibaren değiştirir; önceki aylar etkilenmez.
  Future<void> setGeneralFee(double fee, {MonthKey? fromMonth}) async {
    final from = fromMonth ?? currentMonth;
    feeHistory
      ..removeWhere((f) => f.fromMonth.compareTo(from) >= 0)
      ..add(FeeChange(fromMonth: from, fee: fee));
    feeHistory.sort((a, b) => a.fromMonth.compareTo(b.fromMonth));
    await _save();
  }

  Future<void> setDueDay(int day) async {
    dueDay = day.clamp(1, 28);
    await _save();
  }

  Future<void> setOpeningBalance(double value) async {
    openingBalance = value;
    await _save();
  }

  // ---------------------------------------------------------------------------
  // Kişiler
  // ---------------------------------------------------------------------------

  List<Person> get activePeople =>
      people.where((p) => p.active).toList()..sort(_byName);

  List<Person> get sortedPeople => [...people]
    ..sort((a, b) {
      if (a.active != b.active) return a.active ? -1 : 1;
      return _byName(a, b);
    });

  static int _byName(Person a, Person b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());

  Person? personById(String id) {
    for (final p in people) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<Person> addPerson({
    required String name,
    String phone = '',
    String note = '',
    double? customFee,
    String? groupId,
    MonthKey? startMonth,
  }) async {
    final p = Person(
      id: _newId(),
      name: name.trim(),
      phone: phone.trim(),
      note: note.trim(),
      customFee: customFee,
      groupId: groupId,
      startMonth: startMonth ?? currentMonth,
    );
    people.add(p);
    await _save();
    return p;
  }

  Future<void> updatePerson(
    Person p, {
    required String name,
    required String phone,
    required String note,
    required double? customFee,
    required String? groupId,
    required MonthKey startMonth,
  }) async {
    p
      ..name = name.trim()
      ..phone = phone.trim()
      ..note = note.trim()
      ..customFee = customFee
      ..groupId = groupId
      ..startMonth = startMonth;
    await _save();
  }

  /// Kişiyi pasife alır: geçmişi korunur, bu aydan sonra borç yazılmaz.
  Future<void> deactivatePerson(Person p) async {
    p.endMonth = currentMonth;
    await _save();
  }

  /// Kişiyi tekrar aktif yapar. Pasif kaldığı aylar otomatik "muaf" sayılır.
  Future<void> reactivatePerson(Person p) async {
    final end = p.endMonth;
    if (end == null) return;
    final gapStart = addMonths(end, 1);
    final gapEnd = addMonths(currentMonth, -1);
    for (final m in monthRange(gapStart, gapEnd)) {
      final pay = paymentFor(p.id, m);
      if (pay == null) {
        payments.add(
          Payment(personId: p.id, month: m, exempt: true, date: now),
        );
      } else if (pay.amount == 0) {
        pay.exempt = true;
      }
    }
    p.endMonth = null;
    await _save();
  }

  /// Kişiyi ve tüm ödeme kayıtlarını kalıcı olarak siler.
  Future<void> deletePerson(Person p) async {
    people.removeWhere((x) => x.id == p.id);
    payments.removeWhere((x) => x.personId == p.id);
    await _save();
  }

  // ---------------------------------------------------------------------------
  // Ödemeler
  // ---------------------------------------------------------------------------

  Payment? paymentFor(String personId, MonthKey m) {
    for (final p in payments) {
      if (p.personId == personId && p.month == m) return p;
    }
    return null;
  }

  double paidAmount(Person p, MonthKey m) => paymentFor(p.id, m)?.amount ?? 0;

  PayStatus statusOf(Person p, MonthKey m) {
    final pay = paymentFor(p.id, m);
    if (pay != null && pay.exempt) return PayStatus.exempt;
    final paid = pay?.amount ?? 0;
    if (paid <= 0) return PayStatus.unpaid;
    if (paid + 0.001 < dueFor(p, m)) return PayStatus.partial;
    return PayStatus.paid;
  }

  /// O ay için kalan borç (muafsa 0).
  double remainingFor(Person p, MonthKey m) {
    if (!p.isMemberIn(m)) return 0;
    final pay = paymentFor(p.id, m);
    if (pay != null && pay.exempt) return 0;
    final r = dueFor(p, m) - (pay?.amount ?? 0);
    return r > 0 ? r : 0;
  }

  Future<void> setPayment(Person p, MonthKey m, double amount) async {
    final pay = paymentFor(p.id, m);
    if (pay == null) {
      payments.add(
        Payment(
          personId: p.id,
          month: m,
          amount: amount,
          fee: feeFor(p, m),
          date: now,
        ),
      );
    } else {
      pay
        ..amount = amount
        ..fee = pay.exempt ? feeFor(p, m) : (pay.fee ?? feeFor(p, m))
        ..exempt = false
        ..date = now;
    }
    await _save();
  }

  Future<void> markPaidFull(Person p, MonthKey m) =>
      setPayment(p, m, dueFor(p, m));

  Future<void> setExempt(Person p, MonthKey m) async {
    final pay = paymentFor(p.id, m);
    if (pay == null) {
      payments.add(Payment(personId: p.id, month: m, exempt: true, date: now));
    } else {
      pay
        ..amount = 0
        ..exempt = true
        ..date = now;
    }
    await _save();
  }

  Future<void> clearPayment(Person p, MonthKey m) async {
    payments.removeWhere((x) => x.personId == p.id && x.month == m);
    await _save();
  }

  // ---------------------------------------------------------------------------
  // Aylık çizelge ve uyarılar
  // ---------------------------------------------------------------------------

  /// O ay ödeme yapması gereken kişiler.
  List<Person> membersOf(MonthKey m) =>
      people.where((p) => p.isMemberIn(m)).toList()..sort(_byName);

  /// Ayın son ödeme tarihi.
  DateTime dueDateOf(MonthKey m) {
    final s = monthStart(m);
    return DateTime(s.year, s.month, dueDay);
  }

  /// Son ödeme günü geçti mi?
  bool isOverdue(MonthKey m) {
    final today = DateTime(now.year, now.month, now.day);
    return today.isAfter(dueDateOf(m));
  }

  MonthSummary summaryOf(MonthKey m) {
    final members = membersOf(m);
    var expected = 0.0, collected = 0.0;
    var paidCount = 0, exemptCount = 0;
    final unpaid = <Person>[];
    for (final p in members) {
      final st = statusOf(p, m);
      collected += paidAmount(p, m);
      if (st == PayStatus.exempt) {
        exemptCount++;
        continue;
      }
      expected += dueFor(p, m);
      if (st == PayStatus.paid) {
        paidCount++;
      } else {
        unpaid.add(p);
      }
    }
    return MonthSummary(
      month: m,
      memberCount: members.length,
      expected: expected,
      collected: collected,
      paidCount: paidCount,
      exemptCount: exemptCount,
      unpaid: unpaid,
    );
  }

  /// Son ödeme günü geçmiş ve ödenmemiş aylar (kişi bazlı borç dökümü).
  List<MonthKey> overdueMonthsOf(Person p) {
    final last = p.endMonth != null && p.endMonth!.compareTo(currentMonth) < 0
        ? p.endMonth!
        : currentMonth;
    return monthRange(
      p.startMonth,
      last,
    ).where((m) => isOverdue(m) && remainingFor(p, m) > 0).toList();
  }

  double overdueDebtOf(Person p) =>
      overdueMonthsOf(p).fold(0.0, (s, m) => s + remainingFor(p, m));

  /// Gecikmiş borcu olan kişiler (en çok borçlu önce).
  List<(Person, double)> get debtors {
    final list = <(Person, double)>[];
    for (final p in people) {
      final d = overdueDebtOf(p);
      if (d > 0) list.add((p, d));
    }
    list.sort((a, b) => b.$2.compareTo(a.$2));
    return list;
  }

  double get totalOverdueDebt => debtors.fold(0.0, (s, d) => s + d.$2);

  // ---------------------------------------------------------------------------
  // Kasa
  // ---------------------------------------------------------------------------

  double get totalCollected => payments.fold(0.0, (s, p) => s + p.amount);
  double get totalExpenses => expenses.fold(0.0, (s, e) => s + e.amount);
  double get cashBalance => openingBalance + totalCollected - totalExpenses;

  List<Expense> get sortedExpenses =>
      [...expenses]..sort((a, b) => b.date.compareTo(a.date));

  double expensesIn(MonthKey m) => expenses
      .where((e) => monthKeyOf(e.date) == m)
      .fold(0.0, (s, e) => s + e.amount);

  Future<void> addExpense({
    required String category,
    String note = '',
    required double amount,
    required DateTime date,
  }) async {
    expenses.add(
      Expense(
        id: _newId(),
        date: date,
        category: category.trim(),
        description: note.trim(),
        amount: amount,
      ),
    );
    await _save();
  }

  Future<void> updateExpense(
    Expense e, {
    required String category,
    String note = '',
    required double amount,
    required DateTime date,
  }) async {
    e
      ..category = category.trim()
      ..description = note.trim()
      ..amount = amount
      ..date = date;
    await _save();
  }

  Future<void> deleteExpense(Expense e) async {
    expenses.removeWhere((x) => x.id == e.id);
    await _save();
  }

  /// Verilen aylardaki harcamaların kalem bazında toplamı (büyükten küçüğe).
  List<(String, double)> expensesByCategory(Iterable<MonthKey> months) {
    final set = months.toSet();
    final totals = <String, double>{};
    for (final e in expenses) {
      if (!set.contains(monthKeyOf(e.date))) continue;
      final key = e.category ?? 'Diğer';
      totals[key] = (totals[key] ?? 0) + e.amount;
    }
    return totals.entries.map((e) => (e.key, e.value)).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
  }

  // ---------------------------------------------------------------------------
  // Harcama kalemleri
  // ---------------------------------------------------------------------------

  bool hasCategory(String name) => expenseCategories.any(
    (c) => c.toLowerCase() == name.trim().toLowerCase(),
  );

  Future<void> addCategory(String name) async {
    if (name.trim().isEmpty || hasCategory(name)) return;
    expenseCategories.add(name.trim());
    await _save();
  }

  /// Kalemi yeniden adlandırır; o kalemdeki eski harcamalar da güncellenir.
  Future<void> renameCategory(String oldName, String newName) async {
    final i = expenseCategories.indexOf(oldName);
    if (i < 0 || newName.trim().isEmpty) return;
    expenseCategories[i] = newName.trim();
    for (final e in expenses) {
      if (e.category == oldName) e.category = newName.trim();
    }
    await _save();
  }

  /// Kalemi listeden kaldırır; geçmiş harcamalar olduğu gibi kalır.
  Future<void> removeCategory(String name) async {
    expenseCategories.remove(name);
    await _save();
  }

  void reorderCategory(int oldIndex, int newIndex) {
    final c = expenseCategories.removeAt(oldIndex);
    expenseCategories.insert(newIndex, c);
    _save();
  }
}

class MonthSummary {
  MonthSummary({
    required this.month,
    required this.memberCount,
    required this.expected,
    required this.collected,
    required this.paidCount,
    required this.exemptCount,
    required this.unpaid,
  });

  final MonthKey month;
  final int memberCount;
  final double expected;
  final double collected;
  final int paidCount;
  final int exemptCount;
  final List<Person> unpaid;

  double get remaining => (expected - collected).clamp(0, double.infinity);
  double get progress => expected <= 0 ? 1 : (collected / expected).clamp(0, 1);
}

class _NoSync implements StoreSync {
  @override
  Future<void> attach(AppStore store) async {}
  @override
  Future<void> push(AppStore store) async {}
  @override
  void dispose() {}
}

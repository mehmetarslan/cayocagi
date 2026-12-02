import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Uygulamanın tüm verisi ve iş kuralları.
/// Veriler cihazda (SharedPreferences) tek bir JSON olarak saklanır.
class AppStore extends ChangeNotifier {
  AppStore({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const _storageKey = 'cayocagi_data_v1';
  static const defaultFee = 300.0;
  static const defaultDueDay = 10;

  final DateTime Function() _clock;
  SharedPreferences? _prefs;

  final List<Person> people = [];
  final List<Payment> payments = [];
  final List<Expense> expenses = [];
  final List<FeeChange> feeHistory = [];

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
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString(_storageKey);
    if (raw != null) {
      _fromJson(jsonDecode(raw) as Map<String, dynamic>);
    }
    if (feeHistory.isEmpty) {
      feeHistory.add(FeeChange(fromMonth: '2000-01', fee: defaultFee));
    }
    notifyListeners();
  }

  Future<void> _save() async {
    notifyListeners();
    await _prefs?.setString(_storageKey, jsonEncode(toJson()));
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'dueDay': dueDay,
    'openingBalance': openingBalance,
    'feeHistory': feeHistory.map((e) => e.toJson()).toList(),
    'people': people.map((e) => e.toJson()).toList(),
    'payments': payments.map((e) => e.toJson()).toList(),
    'expenses': expenses.map((e) => e.toJson()).toList(),
  };

  void _fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(String k) =>
        ((j[k] as List?) ?? const []).cast<Map<String, dynamic>>();
    dueDay = (j['dueDay'] as int?) ?? defaultDueDay;
    openingBalance = (j['openingBalance'] as num?)?.toDouble() ?? 0;
    feeHistory
      ..clear()
      ..addAll(list('feeHistory').map(FeeChange.fromJson));
    feeHistory.sort((a, b) => a.fromMonth.compareTo(b.fromMonth));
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
      AppStore()._fromJson(decoded);
    } catch (e) {
      throw const FormatException('Yedek metni okunamadı.');
    }
    _fromJson(decoded);
    if (feeHistory.isEmpty) {
      feeHistory.add(FeeChange(fromMonth: '2000-01', fee: defaultFee));
    }
    await _save();
  }

  Future<void> resetAll() async {
    people.clear();
    payments.clear();
    expenses.clear();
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

  double feeFor(Person p, MonthKey m) => p.customFee ?? generalFeeFor(m);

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
    MonthKey? startMonth,
  }) async {
    final p = Person(
      id: _newId(),
      name: name.trim(),
      phone: phone.trim(),
      note: note.trim(),
      customFee: customFee,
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
    required MonthKey startMonth,
  }) async {
    p
      ..name = name.trim()
      ..phone = phone.trim()
      ..note = note.trim()
      ..customFee = customFee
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
    if (paid + 0.001 < feeFor(p, m)) return PayStatus.partial;
    return PayStatus.paid;
  }

  /// O ay için kalan borç (muafsa 0).
  double remainingFor(Person p, MonthKey m) {
    if (!p.isMemberIn(m)) return 0;
    final pay = paymentFor(p.id, m);
    if (pay != null && pay.exempt) return 0;
    final r = feeFor(p, m) - (pay?.amount ?? 0);
    return r > 0 ? r : 0;
  }

  Future<void> setPayment(Person p, MonthKey m, double amount) async {
    final pay = paymentFor(p.id, m);
    if (pay == null) {
      payments.add(
        Payment(personId: p.id, month: m, amount: amount, date: now),
      );
    } else {
      pay
        ..amount = amount
        ..exempt = false
        ..date = now;
    }
    await _save();
  }

  Future<void> markPaidFull(Person p, MonthKey m) =>
      setPayment(p, m, feeFor(p, m));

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
      expected += feeFor(p, m);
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

  Future<void> addExpense(
    String description,
    double amount,
    DateTime date,
  ) async {
    expenses.add(
      Expense(
        id: _newId(),
        date: date,
        description: description.trim(),
        amount: amount,
      ),
    );
    await _save();
  }

  Future<void> updateExpense(
    Expense e,
    String description,
    double amount,
    DateTime date,
  ) async {
    e
      ..description = description.trim()
      ..amount = amount
      ..date = date;
    await _save();
  }

  Future<void> deleteExpense(Expense e) async {
    expenses.removeWhere((x) => x.id == e.id);
    await _save();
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

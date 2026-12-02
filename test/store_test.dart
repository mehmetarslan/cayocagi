import 'package:cayocagi/format.dart';
import 'package:cayocagi/models.dart';
import 'package:cayocagi/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime today;
  late AppStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    today = DateTime(2026, 12, 15);
    store = AppStore(clock: () => today);
    await store.load();
    await store.setGeneralFee(300, fromMonth: '2026-01');
    await store.setDueDay(10);
  });

  test('aylık özet: beklenen, toplanan, ödemeyenler', () async {
    final a = await store.addPerson(name: 'Ali', startMonth: '2026-12');
    final b = await store.addPerson(name: 'Veli', startMonth: '2026-12');
    await store.addPerson(name: 'Ayşe', startMonth: '2026-12', customFee: 200);

    await store.markPaidFull(a, '2026-12');
    await store.setPayment(b, '2026-12', 100);

    final s = store.summaryOf('2026-12');
    expect(s.expected, 800);
    expect(s.collected, 400);
    expect(s.remaining, 400);
    expect(s.paidCount, 1);
    expect(s.unpaid.map((p) => p.name), ['Ayşe', 'Veli']);
    expect(store.statusOf(b, '2026-12'), PayStatus.partial);
  });

  test('son ödeme günü geçince borç olarak sayılır', () async {
    final a = await store.addPerson(name: 'Ali', startMonth: '2026-10');
    await store.markPaidFull(a, '2026-10');

    // 15 Aralık: Kasım ve Aralık (son gün 10'u) gecikmiş.
    expect(store.overdueMonthsOf(a), ['2026-11', '2026-12']);
    expect(store.overdueDebtOf(a), 600);

    // 5 Aralık: Aralık henüz gecikmiş değil.
    today = DateTime(2026, 12, 5);
    expect(store.overdueMonthsOf(a), ['2026-11']);
    expect(store.debtors.single.$2, 300);
  });

  test('muaf ay borç sayılmaz, beklenen tutara girmez', () async {
    final a = await store.addPerson(name: 'Ali', startMonth: '2026-12');
    await store.setExempt(a, '2026-12');
    expect(store.overdueDebtOf(a), 0);
    expect(store.summaryOf('2026-12').expected, 0);
    expect(store.summaryOf('2026-12').exemptCount, 1);
  });

  test('ücret değişikliği geçmiş ayları etkilemez', () async {
    await store.setGeneralFee(400, fromMonth: '2026-12');
    expect(store.generalFeeFor('2026-11'), 300);
    expect(store.generalFeeFor('2026-12'), 400);
    expect(store.generalFeeFor('2027-03'), 400);
  });

  test('pasife alma ve tekrar aktif etme', () async {
    final a = await store.addPerson(name: 'Ali', startMonth: '2026-01');
    for (final m in monthRange('2026-01', '2026-12')) {
      await store.markPaidFull(a, m);
    }
    await store.deactivatePerson(a);
    expect(a.active, isFalse);
    expect(store.membersOf('2027-01'), isEmpty);

    today = DateTime(2027, 4, 20);
    await store.reactivatePerson(a);
    expect(a.active, isTrue);
    // Ocak-Mart muaf, Nisan ödenmeli.
    expect(store.statusOf(a, '2027-02'), PayStatus.exempt);
    expect(store.overdueMonthsOf(a), ['2027-04']);
  });

  test('silme ödemeleri de siler; kasa hesabı', () async {
    final a = await store.addPerson(name: 'Ali');
    final b = await store.addPerson(name: 'Veli');
    await store.markPaidFull(a, store.currentMonth);
    await store.markPaidFull(b, store.currentMonth);
    await store.addExpense('Çay', 150, today);
    await store.setOpeningBalance(50);
    expect(store.cashBalance, 50 + 600 - 150);

    await store.deletePerson(b);
    expect(store.people.length, 1);
    expect(store.payments.length, 1);
    expect(store.cashBalance, 50 + 300 - 150);
  });

  test('veriler kalıcı ve yedekten geri yüklenebilir', () async {
    final a = await store.addPerson(name: 'Ali', phone: '555');
    await store.markPaidFull(a, '2026-12');
    final backup = store.exportBackup();

    final reloaded = AppStore(clock: () => today);
    await reloaded.load();
    expect(reloaded.people.single.phone, '555');
    expect(reloaded.summaryOf('2026-12').collected, 300);

    await reloaded.resetAll();
    expect(reloaded.people, isEmpty);
    await reloaded.importBackup(backup);
    expect(reloaded.people.single.name, 'Ali');

    expect(() => reloaded.importBackup('bozuk'), throwsFormatException);
    expect(reloaded.people.single.name, 'Ali');
  });

  test('para biçimlendirme ve okuma', () {
    expect(money(300), '300 ₺');
    expect(money(1234.5), '1.234,50 ₺');
    expect(money(1000000), '1.000.000 ₺');
    expect(parseMoney('1.250,50'), 1250.5);
    expect(parseMoney('1250.5'), 1250.5);
    expect(parseMoney('1.250'), 1250);
    expect(parseMoney('300'), 300);
    expect(parseMoney('abc'), isNull);
    expect(monthLabel('2026-12'), 'Aralık 2026');
  });
}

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
    await store.addExpense(category: 'Çay', amount: 150, date: today);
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

  test('ödeme grubu: grup ücreti, kişiye özel öncelikli', () async {
    final yaz = await store.addGroup('Yazılımcılar', 300);
    final an = await store.addGroup('Analistler', 340);
    final a = await store.addPerson(name: 'Ali', startMonth: '2026-12');
    final b = await store.addPerson(name: 'Berk', startMonth: '2026-12');
    final c = await store.addPerson(
      name: 'Cem',
      startMonth: '2026-12',
      customFee: 100,
    );
    final d = await store.addPerson(name: 'Deniz', startMonth: '2026-12');
    await store.setGroupMembers(yaz, {a.id});
    await store.setGroupMembers(an, {b.id, c.id});
    await store.setGeneralFee(250, fromMonth: '2026-01');

    expect(store.feeFor(a, '2026-12'), 300);
    expect(store.feeFor(b, '2026-12'), 340);
    expect(store.feeFor(c, '2026-12'), 100); // kişiye özel öncelikli
    expect(store.feeFor(d, '2026-12'), 250); // grupsuz: genel ücret
    expect(store.summaryOf('2026-12').expected, 990);
    expect(store.membersOfGroup(an).map((p) => p.name), ['Berk', 'Cem']);

    // Grup ücreti değişimi önceki ayları etkilemez.
    await store.setGroupFee(an, 400, fromMonth: '2027-01');
    expect(store.feeFor(b, '2026-12'), 340);
    expect(store.feeFor(b, '2027-01'), 400);

    // Grup silinince üyeler genel ücrete döner.
    await store.deleteGroup(an);
    expect(b.groupId, isNull);
    expect(store.feeFor(b, '2026-12'), 250);
  });

  test('ödenmiş ay, sonradan grup değişse de ödendi kalır', () async {
    final a = await store.addPerson(name: 'Ali', startMonth: '2026-11');
    await store.markPaidFull(a, '2026-11'); // 300 ödendi
    final an = await store.addGroup('Analistler', 340);
    await store.setGroupMembers(an, {a.id});
    expect(store.statusOf(a, '2026-11'), PayStatus.paid);
    expect(store.remainingFor(a, '2026-11'), 0);
    // Ödenmemiş ay yeni grup ücretinden borçlanır.
    expect(store.remainingFor(a, '2026-12'), 340);
  });

  test('eski sürüm verisi: ödeme ücreti yüklemede doldurulur', () async {
    SharedPreferences.setMockInitialValues({
      'cayocagi_data_v1':
          '{"version":1,"dueDay":10,"feeHistory":[{"fromMonth":"2000-01","fee":300}],'
          '"people":[{"id":"1","name":"Ali","startMonth":"2026-11"}],'
          '"payments":[{"personId":"1","month":"2026-11","amount":300,"date":"2026-11-05T00:00:00.000"}],'
          '"expenses":[{"id":"e","date":"2026-11-03T00:00:00.000","description":"Çay 5 kg","amount":900}]}',
    });
    final s2 = AppStore(clock: () => today);
    await s2.load();
    expect(s2.payments.single.fee, 300);
    expect(s2.expenses.single.title, 'Çay 5 kg');
    expect(s2.expenseCategories, contains('Ihlamur'));
    final an = await s2.addGroup('Analistler', 340);
    await s2.setGroupMembers(an, {'1'});
    expect(s2.statusOf(s2.people.single, '2026-11'), PayStatus.paid);
  });

  test('harcama kalemleri: ekle, yeniden adlandır, kalem toplamı', () async {
    await store.addCategory('Ihlamur'); // zaten var, tekrar eklenmez
    await store.addCategory('Papatya çayı');
    expect(store.expenseCategories.where((c) => c == 'Ihlamur').length, 1);
    expect(store.expenseCategories.last, 'Papatya çayı');

    await store.addExpense(category: 'Ihlamur', amount: 120, date: today);
    await store.addExpense(category: 'Ihlamur', amount: 80, date: today);
    await store.addExpense(category: 'Çay', amount: 900, date: today);
    await store.renameCategory('Ihlamur', 'Ihlamur (kutu)');
    expect(store.expensesByCategory(['2026-12']), [
      ('Çay', 900.0),
      ('Ihlamur (kutu)', 200.0),
    ]);
    await store.removeCategory('Papatya çayı');
    expect(store.hasCategory('papatya çayı'), isFalse);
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

  test('tahsil eden yönetici ve para teslimi: kimde ne kadar', () async {
    store
      ..actor = 'a@x.com'
      ..setAdmins(owner: 'a@x.com', admins: ['a@x.com', 'b@x.com']);
    await store.setOpeningBalance(100);
    final ali = await store.addPerson(name: 'Ali', startMonth: '2026-12');
    final veli = await store.addPerson(name: 'Veli', startMonth: '2026-12');

    await store.markPaidFull(ali, '2026-12'); // a aldı
    await store.setPayment(veli, '2026-12', 100); // a aldı
    await store.setPayment(veli, '2026-12', 300, collector: 'b@x.com');
    expect(store.paymentFor(veli.id, '2026-12')!.collectedBy, {
      'a@x.com': 100,
      'b@x.com': 200,
    });

    // b harcadı, sonra parasının bir kısmını a'ya teslim etti.
    await store.addExpense(
      category: 'Çay',
      amount: 50,
      date: today,
      paidBy: 'b@x.com',
    );
    await store.addHandover(
      from: 'b@x.com',
      to: 'a@x.com',
      amount: 100,
      date: today,
    );
    expect(store.holdingOf('a@x.com'), 100 + 300 + 100 + 100);
    expect(store.holdingOf('b@x.com'), 200 - 50 - 100);
    expect(store.holdings().fold(0.0, (s, e) => s + e.$2), store.cashBalance);

    // Tutar azaltılınca önce düzelteni payından düşer.
    store.actor = 'b@x.com';
    await store.setPayment(veli, '2026-12', 250);
    expect(store.paymentFor(veli.id, '2026-12')!.collectedBy, {
      'a@x.com': 100,
      'b@x.com': 150,
    });

    // Yedekten dönüşte de bilgiler korunur.
    final copy = AppStore(clock: () => today);
    await copy.importBackup(store.exportBackup());
    expect(copy.handovers.single.amount, 100);
    expect(copy.expenses.single.paidBy, 'b@x.com');
    expect(copy.paymentFor(veli.id, '2026-12')!.collectedBy.length, 2);
  });

  test('yerel modda tahsil eden tutulmaz', () async {
    final ali = await store.addPerson(name: 'Ali', startMonth: '2026-12');
    await store.markPaidFull(ali, '2026-12');
    expect(store.tracksHolders, isFalse);
    expect(store.paymentFor(ali.id, '2026-12')!.collectedBy, isEmpty);
  });
}

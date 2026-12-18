import 'dart:async';

import 'package:cayocagi/cloud/cloud_app.dart';
import 'package:cayocagi/models.dart';
import 'package:cayocagi/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAuth implements AuthGateway {
  FakeAuth(this.signInAs);

  final AppUser signInAs;
  final _ctrl = StreamController<AppUser?>.broadcast();
  AppUser? current;

  @override
  Stream<AppUser?> get changes async* {
    yield current;
    yield* _ctrl.stream;
  }

  @override
  Future<void> signIn() async {
    current = signInAs;
    _ctrl.add(current);
  }

  @override
  Future<void> signOut() async {
    current = null;
    _ctrl.add(null);
  }
}

const ayse = AppUser(uid: 'u1', email: 'Ayse@Example.com', name: 'Ayşe');
const burak = AppUser(uid: 'u2', email: 'burak@example.com', name: 'Burak');
DateTime clock() => DateTime(2026, 12, 15);

Future<CloudSession> signedIn(FakeFirebaseFirestore db, AppUser u) async {
  final s = CloudSession(db: db, auth: FakeAuth(u), clock: clock);
  await s.signIn();
  await pumpEventQueue();
  return s;
}

/// Gerçek async işlerin (sahte Firestore) bitmesini bekleyerek ekranı günceller.
Future<void> settleUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('iki yönetici aynı ocağı eş zamanlı yönetir', () async {
    final db = FakeFirebaseFirestore();
    final a = await signedIn(db, ayse);

    final id = await a.ocaks.createOcak(
      name: '3. Kat',
      uid: ayse.uid,
      email: ayse.email,
    );
    await a.openOcak(id);
    expect(a.isOwner, isTrue);
    expect(a.ocak!.adminEmails, ['ayse@example.com']); // küçük harfe çevrilir

    await a.ocaks.addAdmin(a.ocak!, 'Burak@example.com');
    await pumpEventQueue();
    expect(a.ocak!.adminEmails, contains('burak@example.com'));

    final b = await signedIn(db, burak);
    final burakOcaks = await b.ocaks.myOcaks(burak.email).first;
    expect(burakOcaks.single.name, '3. Kat');
    await b.openOcak(id);
    expect(b.isOwner, isFalse);

    // Ayşe kişi ekleyip ödeme işaretler, Burak anında görür.
    final ali = await a.store!.addPerson(name: 'Ali');
    await a.store!.markPaidFull(ali, '2026-12');
    await pumpEventQueue();
    expect(b.store!.people.single.name, 'Ali');
    expect(
      b.store!.statusOf(b.store!.people.single, '2026-12'),
      PayStatus.paid,
    );

    // Aynı anda ikisi farklı kişi ekler: ikisi de korunur.
    final f1 = a.store!.addPerson(name: 'Can');
    final f2 = b.store!.addPerson(name: 'Deniz');
    await Future.wait([f1, f2]);
    await pumpEventQueue();
    expect(
      a.store!.people.map((p) => p.name),
      containsAll(['Ali', 'Can', 'Deniz']),
    );
    expect(b.store!.people.length, 3);

    // Ayarlar (ücret) da eşitlenir.
    await b.store!.setGeneralFee(350, fromMonth: '2026-12');
    await pumpEventQueue();
    expect(a.store!.currentGeneralFee, 350);

    // Kim tahsil etti ve para teslimi diğer yöneticide de görünür.
    expect(b.store!.paymentFor(ali.id, '2026-12')!.collectedBy, {
      'ayse@example.com': 300,
    });
    expect(b.store!.nameOf('ayse@example.com'), 'Ayşe');
    await b.store!.addHandover(
      from: 'ayse@example.com',
      to: 'burak@example.com',
      amount: 200,
      date: clock(),
    );
    await pumpEventQueue();
    expect(a.store!.handovers.single.recordedBy, 'burak@example.com');
    expect(a.store!.holdingOf('burak@example.com'), 200);
    expect(a.store!.holdingOf('ayse@example.com'), 100);

    // Silme de yayılır.
    await a.store!.deletePerson(
      a.store!.people.firstWhere((p) => p.name == 'Can'),
    );
    await pumpEventQueue();
    expect(b.store!.people.map((p) => p.name), isNot(contains('Can')));
  });

  test('yönetici çıkarılınca ocak kapanır ve uyarı gösterilir', () async {
    final db = FakeFirebaseFirestore();
    final a = await signedIn(db, ayse);
    final id = await a.ocaks.createOcak(
      name: 'X',
      uid: ayse.uid,
      email: ayse.email,
    );
    await a.openOcak(id);
    await a.ocaks.addAdmin(a.ocak!, burak.email);

    final b = await signedIn(db, burak);
    await b.openOcak(id);
    expect(b.store, isNotNull);

    await a.ocaks.removeAdmin(a.ocak!, burak.email);
    await pumpEventQueue();
    expect(b.store, isNull);
    expect(b.notice, contains('erişiminiz kalmadı'));
  });

  test('sahip çıkarılamaz, geçersiz e-posta reddedilir', () async {
    final db = FakeFirebaseFirestore();
    final a = await signedIn(db, ayse);
    final id = await a.ocaks.createOcak(
      name: 'X',
      uid: ayse.uid,
      email: ayse.email,
    );
    await a.openOcak(id);
    expect(() => a.ocaks.removeAdmin(a.ocak!, ayse.email), throwsArgumentError);
    expect(() => a.ocaks.addAdmin(a.ocak!, 'gecersiz'), throwsArgumentError);
  });

  test('telefondaki eski veriler yeni ocağa aktarılır', () async {
    final db = FakeFirebaseFirestore();
    final local = AppStore(clock: clock);
    await local.load();
    final g = await local.addGroup('Analistler', 340);
    final p = await local.addPerson(name: 'Eski Kişi', startMonth: '2026-11');
    await local.setGroupMembers(g, {p.id});
    await local.markPaidFull(p, '2026-11');
    await local.addExpense(category: 'Ihlamur', amount: 90, date: clock());

    final legacy = await LocalSync.readLegacy();
    expect(legacy, isNotNull);

    final a = await signedIn(db, ayse);
    final id = await a.ocaks.createOcak(
      name: 'Aktarılan',
      uid: ayse.uid,
      email: ayse.email,
      initialData: legacy,
    );
    await a.openOcak(id);
    final s = a.store!;
    expect(s.people.single.name, 'Eski Kişi');
    expect(s.groups.single.name, 'Analistler');
    expect(s.statusOf(s.people.single, '2026-11'), PayStatus.paid);
    expect(s.feeFor(s.people.single, '2026-12'), 340);
    expect(s.expenses.single.category, 'Ihlamur');
  });

  test('ocak silinince tüm verisi gider', () async {
    final db = FakeFirebaseFirestore();
    final a = await signedIn(db, ayse);
    final id = await a.ocaks.createOcak(
      name: 'X',
      uid: ayse.uid,
      email: ayse.email,
    );
    await a.openOcak(id);
    await a.store!.addPerson(name: 'Ali');
    await pumpEventQueue();
    await a.closeOcak();
    await a.ocaks.deleteOcak(id);
    expect((await db.collection('ocaks').get()).docs, isEmpty);
    expect((await db.collection('ocaks/$id/people').get()).docs, isEmpty);
  });

  testWidgets('giriş → ocak kur → çizelge', (tester) async {
    final db = FakeFirebaseFirestore();
    final session = CloudSession(db: db, auth: FakeAuth(ayse), clock: clock);
    await tester.pumpWidget(CloudApp(session: session));
    await tester.pumpAndSettle();
    expect(find.text('Google ile giriş yap'), findsOneWidget);

    await tester.tap(find.text('Google ile giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('Çay ocaklarım'), findsOneWidget);
    expect(find.textContaining('Henüz bir ocağınız yok'), findsOneWidget);

    await tester.tap(find.text('Yeni ocak kur'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Yazılım Ocağı');
    await tester.tap(find.text('Kur'));
    await settleUntil(tester, find.text('Aylık Çizelge'));
    expect(find.text('Aylık Çizelge'), findsOneWidget);
    expect(session.ocak?.name, 'Yazılım Ocağı');

    // Ayarlarda ocak bölümü ve yöneticiler.
    await tester.tap(find.byTooltip('Ayarlar'));
    await tester.pumpAndSettle();
    expect(find.text('Yazılım Ocağı'), findsOneWidget);
    await tester.tap(find.text('Yöneticiler'));
    await tester.pumpAndSettle();
    expect(find.text('ayse@example.com'), findsOneWidget);
    expect(find.text('Yönetici ekle'), findsOneWidget);
  });
}

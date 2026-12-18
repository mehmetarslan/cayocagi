import 'package:cayocagi/main.dart';
import 'package:cayocagi/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('kişi ekle, ödeme işaretle, çizelgede gör', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(clock: () => DateTime(2026, 12, 15));
    await store.load();

    await tester.pumpWidget(CayOcagiApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Aylık Çizelge'), findsOneWidget);

    // Kişiler sekmesine geç ve kişi ekle.
    await tester.tap(find.text('Kişiler').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kişi ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Ahmet Yılmaz');
    await tester.tap(find.text('Ekle'));
    await tester.pumpAndSettle();
    expect(find.text('Ahmet Yılmaz'), findsOneWidget);

    // Çizelgede ödenmedi uyarısı görünmeli (15 Aralık > son gün 10).
    await tester.tap(find.text('Çizelge'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Son ödeme günü'), findsOneWidget);
    expect(find.text('Ödenmedi'), findsOneWidget);

    // Ödendi işaretle.
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('Ödendi'), findsOneWidget);
    expect(find.text('Herkes ödedi, bu ay tamam!'), findsOneWidget);

    // Tik kaldırılırken onay sorulur; vazgeçilirse ödeme kalır.
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('Ödeme geri alınsın mı?'), findsOneWidget);
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(find.text('Ödendi'), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Geri al'));
    await tester.pumpAndSettle();
    expect(find.text('Ödenmedi'), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();

    // Kasa toplanan parayı gösterir.
    await tester.tap(find.text('Kasa'));
    await tester.pumpAndSettle();
    expect(find.text('300 ₺'), findsWidgets);
  });

  testWidgets('para kimde ve teslim (yönetici modu)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(clock: () => DateTime(2026, 12, 15));
    await store.load();
    store
      ..actor = 'ayse@x.com'
      ..setAdmins(owner: 'ayse@x.com', admins: ['ayse@x.com', 'burak@x.com']);
    store.adminNames.addAll({'ayse@x.com': 'Ayşe', 'burak@x.com': 'Burak'});
    final ali = await store.addPerson(name: 'Ali', startMonth: '2026-12');
    await store.markPaidFull(ali, '2026-12');

    await tester.pumpWidget(CayOcagiApp(store: store));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ayşe tahsil etti'), findsOneWidget);

    await tester.tap(find.text('Kasa'));
    await tester.pumpAndSettle();
    expect(find.text('Para kimde?'), findsOneWidget);
    expect(find.text('Ayşe (ben)'), findsOneWidget);

    await tester.tap(find.text('Teslim et'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Burak').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teslimi kaydet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(store.holdingOf('burak@x.com'), 300);
    expect(store.holdingOf('ayse@x.com'), 0);
    expect(find.text('Para teslimleri (1)'), findsOneWidget);
  });
}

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

    // Kasa toplanan parayı gösterir.
    await tester.tap(find.text('Kasa'));
    await tester.pumpAndSettle();
    expect(find.text('300 ₺'), findsWidgets);
  });
}

import 'package:cayocagi/main.dart';
import 'package:cayocagi/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Çizelge listesi alt menüye kadar uzanmalı; arada boş alan kalmamalı.
/// (v1.0'da liste ekranın ortasında kesiliyordu.)
void main() {
  Future<void> pumpApp(WidgetTester tester, {double keyboard = 0}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    tester.view.padding = const FakeViewPadding(top: 63, bottom: 63);
    tester.view.viewPadding = const FakeViewPadding(top: 63, bottom: 63);
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(clock: () => DateTime(2026, 12, 2));
    await store.load();
    for (var i = 0; i < 12; i++) {
      await store.addPerson(name: 'Kişi ${i.toString().padLeft(2, '0')}');
    }
    await tester.pumpWidget(CayOcagiApp(store: store));
    await tester.pumpAndSettle();
  }

  for (final keyboard in [0.0, 840.0]) {
    testWidgets('liste alt menüye kadar uzanır (klavye inset: $keyboard)', (
      tester,
    ) async {
      await pumpApp(tester, keyboard: keyboard);
      final list = tester.getRect(find.byType(ListView).first);
      final nav = tester.getRect(find.byType(NavigationBar));
      expect(list.bottom, moreOrLessEquals(nav.top, epsilon: 1));

      await tester.drag(find.byType(ListView).first, const Offset(0, -6000));
      await tester.pumpAndSettle();
      final last = tester.getRect(find.byType(ListTile).last);
      expect(nav.top - last.bottom, lessThanOrEqualTo(12));
    });
  }
}

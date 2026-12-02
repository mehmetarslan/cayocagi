import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../main.dart';
import '../models.dart';
import '../widgets.dart';

/// Son 12 ayın toplanan / beklenen tutarları ve borçlular listesi.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key, this.bottomBar});

  /// Ana ekrandaki alt menü (sekme ekranı olarak açıldığında).
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    // Son 12 ay; ilk kişi daha yeni eklendiyse ondan önceki boş aylar gösterilmez.
    final earliest = store.people.isEmpty
        ? store.currentMonth
        : store.people
              .map((p) => p.startMonth)
              .reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    final months = [
      for (var i = 11; i >= 0; i--) addMonths(store.currentMonth, -i),
    ].where((m) => m.compareTo(earliest) >= 0).toList();
    final summaries = [for (final m in months) store.summaryOf(m)];
    final maxValue = summaries.fold<double>(
      1,
      (mx, s) => [mx, s.expected, s.collected].reduce((a, b) => a > b ? a : b),
    );
    final yearCollected = summaries.fold(0.0, (s, e) => s + e.collected);
    final categories = store.expensesByCategory([
      for (var i = 11; i >= 0; i--) addMonths(store.currentMonth, -i),
    ]);
    final yearExpenses = months.fold(0.0, (s, m) => s + store.expensesIn(m));

    return Scaffold(
      resizeToAvoidBottomInset: false,
      bottomNavigationBar: bottomBar,
      appBar: AppBar(
        title: const Text('Rapor'),
        actions: const [SettingsButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 8),
        children: [
          Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: StatTile(
                      label: 'Son 12 ay toplanan',
                      value: money(yearCollected),
                      color: Colors.green.shade700,
                    ),
                  ),
                  Expanded(
                    child: StatTile(
                      label: 'Son 12 ay harcanan',
                      value: money(yearExpenses),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Aylık tahsilat',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                _legend(cs.primary, 'Toplanan'),
                const SizedBox(width: 16),
                _legend(cs.outlineVariant, 'Beklenen'),
              ],
            ),
          ),
          for (final s in summaries.reversed)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  SizedBox(width: 56, child: Text(monthShort(s.month))),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final w = c.maxWidth;
                        return Stack(
                          children: [
                            Container(
                              height: 22,
                              width: w * (s.expected / maxValue),
                              decoration: BoxDecoration(
                                color: cs.outlineVariant,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            Container(
                              height: 22,
                              width: w * (s.collected / maxValue),
                              decoration: BoxDecoration(
                                color: cs.primary,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    width: 96,
                    child: Text(
                      money(s.collected),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (categories.isNotEmpty) ...[
            const Divider(height: 32),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Harcamalar kalemlere göre (son 12 ay)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final (cat, total) in categories)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 96,
                      child: Text(cat, overflow: TextOverflow.ellipsis),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, c) => Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            height: 18,
                            width: c.maxWidth * (total / categories.first.$2),
                            decoration: BoxDecoration(
                              color: cs.tertiary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 96,
                      child: Text(money(total), textAlign: TextAlign.right),
                    ),
                  ],
                ),
              ),
          ],
          const Divider(height: 32),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(
              'Gecikmiş borçlar',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (store.debtors.isEmpty)
            const ListTile(
              leading: Icon(Icons.verified_outlined),
              title: Text('Gecikmiş borç yok 🎉'),
            )
          else
            for (final (p, debt) in store.debtors)
              ListTile(
                leading: PersonAvatar(p.name),
                title: Text(p.name),
                subtitle: Text(
                  store.overdueMonthsOf(p).map(monthShort).join(', '),
                ),
                trailing: Text(
                  money(debt),
                  style: TextStyle(
                    color: cs.error,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _legend(Color c, String text) => Row(
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 6),
      Text(text),
    ],
  );
}

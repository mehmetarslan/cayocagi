import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../main.dart';
import '../models.dart';
import '../widgets.dart';

/// Kasa: toplanan para - harcamalar = kasadaki para.
class CashScreen extends StatelessWidget {
  const CashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final expenses = store.sortedExpenses;
    final balance = store.cashBalance;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kasa'),
        actions: const [SettingsButton()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-cash',
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Harcama ekle'),
        onPressed: () => _showExpenseSheet(context),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Card(
            margin: const EdgeInsets.all(12),
            color: balance < 0 ? cs.errorContainer : cs.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kasadaki para',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  Text(
                    money(balance),
                    style: Theme.of(context).textTheme.displaySmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: 'Toplanan',
                          value: money(store.totalCollected),
                        ),
                      ),
                      Expanded(
                        child: StatTile(
                          label: 'Harcanan',
                          value: money(store.totalExpenses),
                        ),
                      ),
                      if (store.openingBalance != 0)
                        Expanded(
                          child: StatTile(
                            label: 'Devir',
                            value: money(store.openingBalance),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (expenses.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Henüz harcama yok.\nÇay, şeker, bardak gibi alımları buraya ekleyin.',
                textAlign: TextAlign.center,
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                'Harcamalar',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final e in expenses)
              Dismissible(
                key: ValueKey(e.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  color: cs.error,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  child: Icon(Icons.delete, color: cs.onError),
                ),
                confirmDismiss: (_) => confirm(
                  context,
                  title: 'Harcamayı sil',
                  message: '"${e.description}" silinsin mi?',
                  okText: 'Sil',
                  destructive: true,
                ),
                onDismissed: (_) => store.deleteExpense(e),
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.shopping_bag_outlined),
                  ),
                  title: Text(e.description),
                  subtitle: Text(dateLabel(e.date)),
                  trailing: Text(
                    '-${money(e.amount)}',
                    style: TextStyle(
                      color: cs.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () => _showExpenseSheet(context, expense: e),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _showExpenseSheet(BuildContext context, {Expense? expense}) {
    final store = StoreScope.read(context);
    final desc = TextEditingController(text: expense?.description);
    final amount = TextEditingController(
      text: expense == null ? '' : moneyInput(expense.amount),
    );
    var date = expense?.date ?? store.now;
    final formKey = GlobalKey<FormState>();
    const suggestions = ['Çay', 'Şeker', 'Bardak', 'Su', 'Kahve', 'Temizlik'];

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  expense == null ? 'Yeni harcama' : 'Harcamayı düzenle',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: desc,
                  autofocus: expense == null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Açıklama',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Açıklama girin' : null,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final s in suggestions)
                      ActionChip(
                        label: Text(s),
                        onPressed: () => setState(() => desc.text = s),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                MoneyField(controller: amount, label: 'Tutar'),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event),
                  title: Text(dateLabel(date)),
                  trailing: const Text('Değiştir'),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: date,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setState(() => date = d);
                  },
                ),
                FilledButton(
                  onPressed: () {
                    if (!formKey.currentState!.validate()) return;
                    final v = parseMoney(amount.text)!;
                    if (expense == null) {
                      store.addExpense(desc.text, v, date);
                    } else {
                      store.updateExpense(expense, desc.text, v, date);
                    }
                    Navigator.pop(ctx);
                  },
                  child: const Text('Kaydet'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../main.dart';
import '../models.dart';
import '../widgets.dart';
import 'categories_screen.dart';

/// Kasa: toplanan para - harcamalar = kasadaki para.
class CashScreen extends StatelessWidget {
  const CashScreen({super.key, this.bottomBar});

  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final expenses = store.sortedExpenses;
    final balance = store.cashBalance;
    final thisMonth = store.expensesByCategory([store.currentMonth]);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      bottomNavigationBar: bottomBar,
      appBar: AppBar(
        title: const Text('Kasa'),
        actions: [
          IconButton(
            tooltip: 'Harcama kalemleri',
            icon: const Icon(Icons.category_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CategoriesScreen()),
            ),
          ),
          const SettingsButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-cash',
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Harcama ekle'),
        onPressed: () => showExpenseSheet(context),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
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
          if (thisMonth.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                'Bu ay kalemlere göre',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (cat, total) in thisMonth)
                    Chip(label: Text('$cat: ${money(total)}')),
                ],
              ),
            ),
          ],
          if (expenses.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Henüz harcama yok.\nÇay, şeker, ıhlamur gibi alımları buraya ekleyin.',
                textAlign: TextAlign.center,
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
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
                  message: '"${e.title}" silinsin mi?',
                  okText: 'Sil',
                  destructive: true,
                ),
                onDismissed: (_) => store.deleteExpense(e),
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.shopping_bag_outlined),
                  ),
                  title: Text(e.title),
                  subtitle: Text(
                    [
                      if (e.category != null && e.description.isNotEmpty)
                        e.description,
                      dateLabel(e.date),
                    ].join(' • '),
                  ),
                  trailing: Text(
                    '-${money(e.amount)}',
                    style: TextStyle(
                      color: cs.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () => showExpenseSheet(context, expense: e),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Yeni kalem adı soran pencere. Eklenen adı döner.
Future<String?> askNewCategory(BuildContext context, {String? initial}) {
  final ctrl = TextEditingController(text: initial);
  final formKey = GlobalKey<FormState>();
  final store = StoreScope.read(context);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(initial == null ? 'Yeni harcama kalemi' : 'Kalemi düzenle'),
      content: Form(
        key: formKey,
        child: TextFormField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Kalem adı',
            hintText: 'ör. Ihlamur, Yeşil çay',
            border: OutlineInputBorder(),
          ),
          validator: (v) {
            final t = (v ?? '').trim();
            if (t.isEmpty) return 'Ad girin';
            if (t.toLowerCase() != initial?.toLowerCase() &&
                store.hasCategory(t)) {
              return 'Bu kalem zaten var';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () {
            if (formKey.currentState!.validate()) {
              Navigator.pop(ctx, ctrl.text.trim());
            }
          },
          child: const Text('Kaydet'),
        ),
      ],
    ),
  );
}

Future<void> showExpenseSheet(BuildContext context, {Expense? expense}) {
  final store = StoreScope.read(context);
  final note = TextEditingController(
    text: expense?.category == null ? '' : expense?.description,
  );
  final amount = TextEditingController(
    text: expense == null ? '' : moneyInput(expense.amount),
  );
  var date = expense?.date ?? store.now;
  // Eski kayıtta kalem yoksa açıklamayı kalem olarak öner.
  String? category = expense?.category ?? expense?.description;
  var categoryError = false;
  final formKey = GlobalKey<FormState>();

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final cats = [
          ...store.expenseCategories,
          if (category != null && !store.hasCategory(category!)) category!,
        ];
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    expense == null ? 'Yeni harcama' : 'Harcamayı düzenle',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Kalem',
                    style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                      color: categoryError
                          ? Theme.of(ctx).colorScheme.error
                          : null,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final c in cats)
                        ChoiceChip(
                          label: Text(c),
                          selected: c == category,
                          onSelected: (_) => setState(() {
                            category = c;
                            categoryError = false;
                          }),
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.add, size: 18),
                        label: const Text('Yeni kalem'),
                        onPressed: () async {
                          final name = await askNewCategory(ctx);
                          if (name == null) return;
                          await store.addCategory(name);
                          setState(() {
                            category = name;
                            categoryError = false;
                          });
                        },
                      ),
                    ],
                  ),
                  if (categoryError)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Bir kalem seçin',
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  MoneyField(controller: amount, label: 'Tutar'),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: note,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Açıklama (isteğe bağlı)',
                      hintText: 'ör. 5 kg, 100 adet',
                      border: OutlineInputBorder(),
                    ),
                  ),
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
                      final okForm = formKey.currentState!.validate();
                      if (category == null) {
                        setState(() => categoryError = true);
                      }
                      if (!okForm || category == null) return;
                      final v = parseMoney(amount.text)!;
                      if (expense == null) {
                        store.addExpense(
                          category: category!,
                          note: note.text,
                          amount: v,
                          date: date,
                        );
                      } else {
                        store.updateExpense(
                          expense,
                          category: category!,
                          note: note.text,
                          amount: v,
                          date: date,
                        );
                      }
                      Navigator.pop(ctx);
                    },
                    child: const Text('Kaydet'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

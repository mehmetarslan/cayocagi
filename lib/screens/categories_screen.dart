import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../widgets.dart';
import 'cash_screen.dart';

/// Harcama kalemlerini (Çay, Ihlamur, Yeşil çay...) yönetme ekranı.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cats = store.expenseCategories;

    return Scaffold(
      appBar: AppBar(title: const Text('Harcama kalemleri')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-categories',
        icon: const Icon(Icons.add),
        label: const Text('Kalem ekle'),
        onPressed: () async {
          final name = await askNewCategory(context);
          if (name != null) await store.addCategory(name);
        },
      ),
      body: cats.isEmpty
          ? const Center(
              child: Text('Hiç kalem yok. "Kalem ekle" ile başlayın.'),
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 88),
              header: const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  'Harcama eklerken bu kalemlerden biri seçilir. '
                  'Sıralamak için basılı tutup sürükleyin.',
                ),
              ),
              itemCount: cats.length,
              onReorderItem: store.reorderCategory,
              itemBuilder: (context, i) {
                final c = cats[i];
                final used = store.expenses
                    .where((e) => e.category == c)
                    .length;
                return ListTile(
                  key: ValueKey(c),
                  leading: const Icon(Icons.local_cafe_outlined),
                  title: Text(c),
                  subtitle: used > 0 ? Text('$used harcama') : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Düzenle',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () async {
                          final name = await askNewCategory(
                            context,
                            initial: c,
                          );
                          if (name != null) await store.renameCategory(c, name);
                        },
                      ),
                      IconButton(
                        tooltip: 'Sil',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final ok = await confirm(
                            context,
                            title: 'Kalemi sil',
                            message: used > 0
                                ? '"$c" listeden kaldırılsın mı? '
                                      'Bu kalemdeki $used harcama silinmez.'
                                : '"$c" silinsin mi?',
                            okText: 'Sil',
                            destructive: true,
                          );
                          if (ok) await store.removeCategory(c);
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

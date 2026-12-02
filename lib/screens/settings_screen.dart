import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../cloud/cloud_app.dart';
import '../cloud/ocak_service.dart';
import '../format.dart';
import '../main.dart';
import '../widgets.dart';
import 'categories_screen.dart';
import 'groups_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final session = SessionScope.maybeOf(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        children: [
          if (session != null) ..._cloudSection(context, session),
          const _Header('Ödeme'),
          ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: const Text('Aylık ücret'),
            subtitle: Text(
              '${money(store.currentGeneralFee)} (grubu veya özel ücreti olmayanlar için)',
            ),
            onTap: () => _editFee(context),
          ),
          ListTile(
            leading: const Icon(Icons.event_available_outlined),
            title: const Text('Son ödeme günü'),
            subtitle: Text(
              'Her ayın ${store.dueDay}. günü. Sonrasında ödemeyenler için uyarı gösterilir.',
            ),
            onTap: () => _editDueDay(context),
          ),
          ListTile(
            leading: const Icon(Icons.groups_outlined),
            title: const Text('Ödeme grupları'),
            subtitle: Text(
              store.groups.isEmpty
                  ? 'Ör. Yazılımcılar 300 ₺, Analistler 340 ₺'
                  : store.sortedGroups
                        .map(
                          (g) =>
                              '${g.name} ${money(g.feeFor(store.currentMonth))}',
                        )
                        .join(', '),
            ),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const GroupsScreen()),
            ),
          ),
          const _Header('Kasa'),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: const Text('Harcama kalemleri'),
            subtitle: Text(store.expenseCategories.join(', ')),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CategoriesScreen()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.savings_outlined),
            title: const Text('Kasa devri (açılış bakiyesi)'),
            subtitle: Text(
              '${money(store.openingBalance)} • Uygulamadan önce kasada olan para',
            ),
            onTap: () => _editOpening(context),
          ),
          const _Header('Yedekleme'),
          ListTile(
            leading: const Icon(Icons.upload_outlined),
            title: const Text('Yedeği kopyala'),
            subtitle: const Text(
              'Tüm veriyi panoya kopyalar. Kendinize mesaj/e-posta olarak saklayın.',
            ),
            onTap: () => copyToClipboard(
              context,
              store.exportBackup(),
              message: 'Yedek panoya kopyalandı',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: const Text('Yedekten geri yükle'),
            subtitle: const Text('Kopyaladığınız yedek metnini yapıştırın'),
            onTap: () => _import(context),
          ),
          const _Header('Tehlikeli bölge'),
          ListTile(
            leading: Icon(Icons.delete_forever_outlined, color: cs.error),
            title: Text(
              session == null
                  ? 'Tüm verileri sil'
                  : 'Ocağın tüm verilerini sil',
              style: TextStyle(color: cs.error),
            ),
            onTap: () async {
              final ok = await confirm(
                context,
                title: 'Tüm veriler silinsin mi?',
                message:
                    'Kişiler, ödemeler ve harcamalar kalıcı olarak silinir. '
                    'Önce yedek almanız önerilir.',
                okText: 'Hepsini sil',
                destructive: true,
              );
              if (ok) {
                await store.resetAll();
                if (context.mounted) showSnack(context, 'Tüm veriler silindi');
              }
            },
          ),
          const SizedBox(height: 24),
          const Center(child: Text('Çay Ocağı ☕')),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  List<Widget> _cloudSection(BuildContext context, CloudSession session) {
    final ocak = session.ocak;
    final cs = Theme.of(context).colorScheme;
    return [
      const _Header('Çay ocağı'),
      ListTile(
        leading: const Icon(Icons.emoji_food_beverage_outlined),
        title: Text(ocak?.name ?? ''),
        subtitle: Text(
          session.isOwner
              ? 'Sahibi sizsiniz • adı değiştirmek için dokunun'
              : 'Adı değiştirmek için dokunun',
        ),
        onTap: ocak == null ? null : () => _rename(context, session, ocak),
      ),
      ListTile(
        leading: const Icon(Icons.admin_panel_settings_outlined),
        title: const Text('Yöneticiler'),
        subtitle: Text('${ocak?.adminEmails.length ?? 0} yönetici'),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const AdminsScreen())),
      ),
      ListTile(
        leading: const Icon(Icons.swap_horiz),
        title: const Text('Başka ocağa geç'),
        onTap: () => session.closeOcak(),
      ),
      ListTile(
        leading: const Icon(Icons.logout),
        title: const Text('Çıkış yap'),
        subtitle: Text(session.user?.email ?? ''),
        onTap: () => session.signOut(),
      ),
      if (session.isOwner && ocak != null)
        ListTile(
          leading: Icon(Icons.delete_forever_outlined, color: cs.error),
          title: Text('Ocağı sil', style: TextStyle(color: cs.error)),
          subtitle: const Text('Ocak ve tüm verisi herkes için silinir'),
          onTap: () async {
            final ok = await confirm(
              context,
              title: '"${ocak.name}" silinsin mi?',
              message:
                  'Kişiler, ödemeler, harcamalar ve yönetici listesi kalıcı olarak '
                  'silinir; diğer yöneticiler de erişimini kaybeder. Önce yedek almanız önerilir.',
              okText: 'Ocağı sil',
              destructive: true,
            );
            if (!ok) return;
            await session.closeOcak();
            await session.ocaks.deleteOcak(ocak.id);
          },
        ),
    ];
  }

  Future<void> _rename(
    BuildContext context,
    CloudSession session,
    OcakInfo ocak,
  ) async {
    final ctrl = TextEditingController(text: ocak.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ocak adı'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await session.ocaks.rename(ocak.id, name);
  }

  Future<void> _editFee(BuildContext context) async {
    final store = StoreScope.read(context);
    final ctrl = TextEditingController(
      text: moneyInput(store.currentGeneralFee),
    );
    final formKey = GlobalKey<FormState>();
    var from = store.currentMonth;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Aylık ücret'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MoneyField(
                  controller: ctrl,
                  label: 'Yeni ücret',
                  autofocus: true,
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Geçerli olduğu ay'),
                  subtitle: Text('${monthLabel(from)} ve sonrası'),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: () async {
                    final m = await pickMonth(ctx, from);
                    if (m != null) setState(() => from = m);
                  },
                ),
                const Text(
                  'Önceki ayların tutarı değişmez.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                store.setGeneralFee(parseMoney(ctrl.text)!, fromMonth: from);
                Navigator.pop(ctx);
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editDueDay(BuildContext context) async {
    final store = StoreScope.read(context);
    final day = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Son ödeme günü'),
        children: [
          SizedBox(
            width: 300,
            height: 300,
            child: GridView.count(
              crossAxisCount: 7,
              padding: const EdgeInsets.all(8),
              children: [
                for (var d = 1; d <= 28; d++)
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => Navigator.pop(ctx, d),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: d == store.dueDay
                          ? BoxDecoration(
                              color: Theme.of(ctx).colorScheme.primary,
                              shape: BoxShape.circle,
                            )
                          : null,
                      child: Text(
                        '$d',
                        style: TextStyle(
                          color: d == store.dueDay
                              ? Theme.of(ctx).colorScheme.onPrimary
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (day != null) await store.setDueDay(day);
  }

  Future<void> _editOpening(BuildContext context) async {
    final store = StoreScope.read(context);
    final ctrl = TextEditingController(text: moneyInput(store.openingBalance));
    final formKey = GlobalKey<FormState>();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kasa devri'),
        content: Form(
          key: formKey,
          child: MoneyField(controller: ctrl, label: 'Tutar', autofocus: true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              store.setOpeningBalance(parseMoney(ctrl.text)!);
              Navigator.pop(ctx);
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
  }

  Future<void> _import(BuildContext context) async {
    final store = StoreScope.read(context);
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!context.mounted) return;
    final ctrl = TextEditingController(text: clip?.text ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yedekten geri yükle'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Mevcut verilerin YERİNE yedekteki veriler yüklenecek.'),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLines: 6,
              decoration: const InputDecoration(
                hintText: 'Yedek metnini buraya yapıştırın',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Geri yükle'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await store.importBackup(ctrl.text);
      if (context.mounted) showSnack(context, 'Yedek geri yüklendi');
    } on FormatException catch (e) {
      if (context.mounted) showSnack(context, e.message);
    }
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

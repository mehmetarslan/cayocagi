import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../main.dart';
import '../widgets.dart';
import 'person_detail_screen.dart';
import 'groups_screen.dart';
import 'person_form_screen.dart';

class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key, this.bottomBar});

  /// Ana ekrandaki alt menü (sekme ekranı olarak açıldığında).
  final Widget? bottomBar;

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final q = _query.toLowerCase();
    final people = store.sortedPeople
        .where(
          (p) =>
              q.isEmpty ||
              p.name.toLowerCase().contains(q) ||
              p.phone.contains(q),
        )
        .toList();
    final activeCount = store.activePeople.length;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      bottomNavigationBar: widget.bottomBar,
      appBar: AppBar(
        title: Text('Kişiler ($activeCount aktif)'),
        actions: [
          IconButton(
            tooltip: 'Ödeme grupları',
            icon: const Icon(Icons.groups_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const GroupsScreen()),
            ),
          ),
          const SettingsButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-people',
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Kişi ekle'),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const PersonFormScreen()),
        ),
      ),
      body: store.people.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Henüz kimse yok.\nSağ alttaki "Kişi ekle" ile başlayın.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                if (store.debtors.isNotEmpty)
                  NoticeBanner(
                    icon: Icons.warning_amber_rounded,
                    error: true,
                    text:
                        '${store.debtors.length} kişinin gecikmiş borcu var. '
                        'Toplam: ${money(store.totalOverdueDebt)}',
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'İsim veya telefon ara',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v.trim()),
                  ),
                ),
                for (final p in people)
                  Builder(
                    builder: (context) {
                      final debt = store.overdueDebtOf(p);
                      final fee = store.feeFor(p, store.currentMonth);
                      final info = <String>[
                        if (!p.active) 'Pasif',
                        '${money(fee)}/ay (${store.feeSourceOf(p)})',
                        if (p.phone.isNotEmpty) p.phone,
                      ].join(' • ');
                      return ListTile(
                        leading: PersonAvatar(p.name, dimmed: !p.active),
                        title: Text(
                          p.name,
                          style: p.active
                              ? null
                              : const TextStyle(
                                  decoration: TextDecoration.lineThrough,
                                ),
                        ),
                        subtitle: Text(info),
                        trailing: debt > 0
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'Borç',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  Text(
                                    money(debt),
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              )
                            : const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PersonDetailScreen(personId: p.id),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
    );
  }
}

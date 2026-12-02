import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../main.dart';
import '../models.dart';
import '../widgets.dart';

/// Ödeme grupları: aynı ücreti ödeyen kişiler (ör. Yazılımcılar 300 ₺).
class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final groups = store.sortedGroups;
    final ungrouped = store.activePeople.where((p) => p.groupId == null).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Ödeme grupları')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-groups',
        icon: const Icon(Icons.group_add_outlined),
        label: const Text('Grup ekle'),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const GroupFormScreen()),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              'Gruptaki herkes grubun ücretini öder. Ücret sırası: '
              'kişiye özel ücret › grup ücreti › genel ücret.',
            ),
          ),
          for (final g in groups)
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
              title: Text(g.name),
              subtitle: Text(
                '${store.membersOfGroup(g).where((p) => p.active).length} kişi',
              ),
              trailing: Text(
                '${money(g.feeFor(store.currentMonth))}/ay',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GroupFormScreen(group: g),
                ),
              ),
            ),
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: const Text('Grupsuz'),
            subtitle: Text('$ungrouped kişi'),
            trailing: Text(
              '${money(store.currentGeneralFee)}/ay',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Grup ekleme / düzenleme: ad, ücret ve üyeler.
class GroupFormScreen extends StatefulWidget {
  const GroupFormScreen({super.key, this.group});

  final PayGroup? group;

  @override
  State<GroupFormScreen> createState() => _GroupFormScreenState();
}

class _GroupFormScreenState extends State<GroupFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.group?.name);
  late final TextEditingController _fee;
  late Set<String> _members;
  MonthKey? _feeFrom;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final store = StoreScope.read(context);
    final g = widget.group;
    _fee = TextEditingController(
      text: g == null ? '' : moneyInput(g.feeFor(store.currentMonth)),
    );
    _members = g == null
        ? <String>{}
        : store.membersOfGroup(g).map((p) => p.id).toSet();
  }

  @override
  void dispose() {
    _name.dispose();
    _fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final g = widget.group;
    final people = store.activePeople;

    return Scaffold(
      appBar: AppBar(
        title: Text(g == null ? 'Yeni grup' : g.name),
        actions: [
          if (g != null)
            IconButton(
              tooltip: 'Grubu sil',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(g),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              autofocus: g == null,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Grup adı *',
                hintText: 'ör. Yazılımcılar, Analistler',
                prefixIcon: Icon(Icons.groups_outlined),
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty) return 'Ad girin';
                final dup = store.groups.any(
                  (x) =>
                      x.id != g?.id && x.name.toLowerCase() == t.toLowerCase(),
                );
                return dup ? 'Bu isimde bir grup var' : null;
              },
            ),
            const SizedBox(height: 12),
            MoneyField(controller: _fee, label: 'Aylık ücret *'),
            if (g != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ücret değişikliği geçerli olduğu ay'),
                subtitle: Text(
                  '${monthLabel(_feeFrom ?? store.currentMonth)} ve sonrası '
                  '(önceki aylar değişmez)',
                ),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: () async {
                  final m = await pickMonth(
                    context,
                    _feeFrom ?? store.currentMonth,
                  );
                  if (m != null) setState(() => _feeFrom = m);
                },
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Üyeler (${_members.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: () => setState(
                    () => _members.length == people.length
                        ? _members.clear()
                        : _members.addAll(people.map((p) => p.id)),
                  ),
                  child: Text(
                    _members.length == people.length && people.isNotEmpty
                        ? 'Hiçbiri'
                        : 'Hepsi',
                  ),
                ),
              ],
            ),
            if (people.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Henüz kişi yok. Önce "Kişiler" sekmesinden ekleyin.',
                ),
              ),
            for (final p in people)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _members.contains(p.id),
                onChanged: (v) => setState(
                  () => v == true ? _members.add(p.id) : _members.remove(p.id),
                ),
                secondary: PersonAvatar(p.name),
                title: Text(p.name),
                subtitle: Text(_memberInfo(p)),
              ),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.save),
              label: Text(g == null ? 'Grubu oluştur' : 'Kaydet'),
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }

  String _memberInfo(Person p) {
    final store = StoreScope.read(context);
    final other = store.groupById(p.groupId);
    return [
      if (other != null && other.id != widget.group?.id) 'Şu an: ${other.name}',
      if (p.customFee != null) 'Özel ücret ${money(p.customFee!)} (öncelikli)',
    ].join(' • ');
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final store = StoreScope.read(context);
    final fee = parseMoney(_fee.text)!;
    var g = widget.group;
    if (g == null) {
      g = await store.addGroup(_name.text, fee);
    } else {
      await store.renameGroup(g, _name.text);
      if (fee != g.feeFor(_feeFrom ?? store.currentMonth)) {
        await store.setGroupFee(g, fee, fromMonth: _feeFrom);
      }
    }
    await store.setGroupMembers(g, _members);
    if (!mounted) return;
    showSnack(context, '${g.name} kaydedildi');
    Navigator.of(context).pop();
  }

  Future<void> _delete(PayGroup g) async {
    final store = StoreScope.read(context);
    final ok = await confirm(
      context,
      title: 'Grubu sil',
      message:
          '"${g.name}" silinsin mi? Üyeleri grupsuz kalır ve genel ücrete döner. '
          'Önceden kaydedilmiş ödemeler değişmez.',
      okText: 'Sil',
      destructive: true,
    );
    if (!ok || !mounted) return;
    Navigator.of(context).pop();
    await store.deleteGroup(g);
  }
}

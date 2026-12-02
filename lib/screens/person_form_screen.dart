import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../main.dart';
import '../models.dart';
import '../widgets.dart';

/// Kişi ekleme / düzenleme formu.
class PersonFormScreen extends StatefulWidget {
  const PersonFormScreen({super.key, this.person});

  /// null ise yeni kişi eklenir.
  final Person? person;

  @override
  State<PersonFormScreen> createState() => _PersonFormScreenState();
}

class _PersonFormScreenState extends State<PersonFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.person?.name);
  late final _phone = TextEditingController(text: widget.person?.phone);
  late final _note = TextEditingController(text: widget.person?.note);
  late final _fee = TextEditingController(
    text: widget.person?.customFee == null
        ? ''
        : moneyInput(widget.person!.customFee!),
  );
  late bool _customFee = widget.person?.customFee != null;
  MonthKey? _startMonth;
  late String? _groupId = widget.person?.groupId;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    _fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final editing = widget.person != null;
    final start =
        _startMonth ?? widget.person?.startMonth ?? store.currentMonth;

    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Kişiyi düzenle' : 'Yeni kişi')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              autofocus: !editing,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Ad Soyad *',
                prefixIcon: Icon(Icons.person_outline),
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final name = (v ?? '').trim();
                if (name.isEmpty) return 'Ad girin';
                final duplicate = store.people.any(
                  (p) =>
                      p.id != widget.person?.id &&
                      p.name.toLowerCase() == name.toLowerCase(),
                );
                return duplicate ? 'Bu isimde biri zaten var' : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Telefon',
                prefixIcon: Icon(Icons.phone_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _note,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Not (birim, oda no vb.)',
                prefixIcon: Icon(Icons.notes),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: const Text('Başlangıç ayı'),
              subtitle: Text(
                'Bu aydan itibaren ödeme beklenir: ${monthLabel(start)}',
              ),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: () async {
                final m = await pickMonth(context, start);
                if (m != null) setState(() => _startMonth = m);
              },
            ),
            const SizedBox(height: 4),
            DropdownButtonFormField<String?>(
              initialValue: store.groupById(_groupId)?.id,
              decoration: const InputDecoration(
                labelText: 'Ödeme grubu',
                prefixIcon: Icon(Icons.groups_outlined),
                border: OutlineInputBorder(),
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(
                    'Grupsuz (genel ücret ${money(store.currentGeneralFee)})',
                  ),
                ),
                for (final g in store.sortedGroups)
                  DropdownMenuItem<String?>(
                    value: g.id,
                    child: Text(
                      '${g.name} (${money(g.feeFor(store.currentMonth))})',
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _groupId = v),
            ),
            if (store.groups.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 12),
                child: Text(
                  'Grup oluşturmak için: Kişiler › sağ üstteki grup simgesi',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Kişiye özel ücret'),
              subtitle: Text(
                _customFee
                    ? 'Grup/genel ücret yerine aşağıdaki tutar alınır'
                    : 'Kapalıyken grup ücreti, grup yoksa genel ücret alınır',
              ),
              value: _customFee,
              onChanged: (v) => setState(() => _customFee = v),
            ),
            if (_customFee) MoneyField(controller: _fee, label: 'Aylık ücret'),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.save),
              label: Text(editing ? 'Kaydet' : 'Ekle'),
              onPressed: () => _save(start),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save(MonthKey start) async {
    if (!_formKey.currentState!.validate()) return;
    final store = StoreScope.read(context);
    final fee = _customFee ? parseMoney(_fee.text) : null;
    if (widget.person == null) {
      await store.addPerson(
        name: _name.text,
        phone: _phone.text,
        note: _note.text,
        customFee: fee,
        groupId: _groupId,
        startMonth: start,
      );
    } else {
      await store.updatePerson(
        widget.person!,
        name: _name.text,
        phone: _phone.text,
        note: _note.text,
        customFee: fee,
        groupId: _groupId,
        startMonth: start,
      );
    }
    if (!mounted) return;
    showSnack(
      context,
      widget.person == null ? '${_name.text.trim()} eklendi' : 'Kaydedildi',
    );
    Navigator.of(context).pop();
  }
}

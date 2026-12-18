import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../main.dart';
import '../models.dart';
import '../widgets.dart';
import 'person_form_screen.dart';
import 'schedule_screen.dart';

/// Kişi bilgileri + aylık ödeme geçmişi.
class PersonDetailScreen extends StatelessWidget {
  const PersonDetailScreen({super.key, required this.personId});

  final String personId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final person = store.personById(personId);
    if (person == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Kişi bulunamadı')),
      );
    }

    final last = person.endMonth ?? store.currentMonth;
    final months = monthRange(person.startMonth, last).reversed.toList();
    final debt = store.overdueDebtOf(person);
    final totalPaid = store.payments
        .where((p) => p.personId == person.id)
        .fold(0.0, (s, p) => s + p.amount);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(person.name),
        actions: [
          IconButton(
            tooltip: 'Düzenle',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PersonFormScreen(person: person),
              ),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => _onMenu(context, person, v),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'toggle',
                child: ListTile(
                  leading: Icon(
                    person.active
                        ? Icons.person_off_outlined
                        : Icons.person_outline,
                  ),
                  title: Text(person.active ? 'Pasife al' : 'Tekrar aktif yap'),
                ),
              ),
              if (debt > 0)
                const PopupMenuItem(
                  value: 'copy',
                  child: ListTile(
                    leading: Icon(Icons.copy),
                    title: Text('Borç mesajı kopyala'),
                  ),
                ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(Icons.delete_outline, color: cs.error),
                  title: Text('Sil', style: TextStyle(color: cs.error)),
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (!person.active)
            NoticeBanner(
              icon: Icons.person_off_outlined,
              text:
                  'Pasif kişi (${monthLabel(person.endMonth!)} sonrası ödeme beklenmiyor).',
            ),
          Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: 'Toplam ödenen',
                          value: money(totalPaid),
                          color: Colors.green.shade700,
                        ),
                      ),
                      Expanded(
                        child: StatTile(
                          label: 'Gecikmiş borç',
                          value: money(debt),
                          color: debt > 0 ? cs.error : null,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  _info(
                    Icons.payments_outlined,
                    '${money(store.feeFor(person, store.currentMonth))} / ay'
                    ' (${store.feeSourceOf(person)})',
                  ),
                  _info(
                    Icons.event_outlined,
                    'Başlangıç: ${monthLabel(person.startMonth)}',
                  ),
                  if (person.phone.isNotEmpty)
                    _info(Icons.phone_outlined, person.phone),
                  if (person.note.isNotEmpty) _info(Icons.notes, person.note),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              'Ödeme geçmişi',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final m in months)
            Builder(
              builder: (context) {
                final st = store.statusOf(person, m);
                final pay = store.paymentFor(person.id, m);
                final who = collectorsText(store, pay);
                final overdue =
                    store.isOverdue(m) && store.remainingFor(person, m) > 0;
                return ListTile(
                  dense: true,
                  leading: Icon(
                    switch (st) {
                      PayStatus.paid => Icons.check_circle,
                      PayStatus.partial => Icons.timelapse,
                      PayStatus.unpaid =>
                        overdue ? Icons.error : Icons.radio_button_unchecked,
                      PayStatus.exempt => Icons.beach_access_outlined,
                    },
                    color: switch (st) {
                      PayStatus.paid => Colors.green.shade600,
                      PayStatus.partial => Colors.orange.shade700,
                      PayStatus.unpaid => overdue ? cs.error : null,
                      PayStatus.exempt => null,
                    },
                  ),
                  title: Text(monthLabel(m)),
                  subtitle: Text(switch (st) {
                    PayStatus.paid =>
                      '${money(pay!.amount)} • ${dateLabel(pay.date)}'
                          '${who == null ? '' : ' • $who'}',
                    PayStatus.partial =>
                      '${money(pay!.amount)} / ${money(store.feeFor(person, m))} • kalan ${money(store.remainingFor(person, m))}'
                          '${who == null ? '' : ' • $who'}',
                    PayStatus.unpaid =>
                      '${money(store.feeFor(person, m))} ödenmedi'
                          '${overdue ? ' (gecikmiş)' : ''}',
                    PayStatus.exempt => 'Muaf',
                  }),
                  trailing: StatusChip(st),
                  onTap: () => showPaymentSheet(context, person, m),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _info(IconData icon, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );

  Future<void> _onMenu(
    BuildContext context,
    Person person,
    String action,
  ) async {
    final store = StoreScope.read(context);
    switch (action) {
      case 'toggle':
        if (person.active) {
          final ok = await confirm(
            context,
            title: 'Pasife al',
            message:
                '${person.name} pasife alınsın mı? Geçmiş ödemeleri korunur, '
                '${monthLabel(addMonths(store.currentMonth, 1))} ayından itibaren ödeme beklenmez.',
          );
          if (ok) await store.deactivatePerson(person);
        } else {
          await store.reactivatePerson(person);
          if (context.mounted) {
            showSnack(
              context,
              '${person.name} tekrar aktif. Pasif kaldığı aylar muaf sayıldı.',
            );
          }
        }
      case 'copy':
        final months = store.overdueMonthsOf(person);
        final text = StringBuffer(
          'Merhaba ${person.name}, çay ocağı için ödenmemiş aidatlarınız:\n',
        );
        for (final m in months) {
          text.writeln(
            '• ${monthLabel(m)}: ${money(store.remainingFor(person, m))}',
          );
        }
        text.write(
          'Toplam: ${money(store.overdueDebtOf(person))}\nTeşekkürler ☕',
        );
        await copyToClipboard(context, text.toString());
      case 'delete':
        final ok = await confirm(
          context,
          title: 'Kişiyi sil',
          message:
              '${person.name} ve TÜM ödeme geçmişi kalıcı olarak silinecek. '
              'Kişi ayrıldıysa "Pasife al" seçeneği geçmişi korur.\n\nYine de silinsin mi?',
          okText: 'Sil',
          destructive: true,
        );
        if (ok && context.mounted) {
          Navigator.of(context).pop();
          await store.deletePerson(person);
        }
    }
  }
}

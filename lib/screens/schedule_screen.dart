import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../main.dart';
import '../models.dart';
import '../store.dart';
import '../widgets.dart';
import 'person_detail_screen.dart';

/// Aylık ödeme çizelgesi: kim ödedi, kim ödemedi, toplam ne kadar.
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key, this.bottomBar});

  /// Ana ekrandaki alt menü (sekme ekranı olarak açıldığında).
  final Widget? bottomBar;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

enum _Filter { all, unpaid, paid }

class _ScheduleScreenState extends State<ScheduleScreen> {
  MonthKey? _month;
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final month = _month ?? store.currentMonth;
    final summary = store.summaryOf(month);
    final members = store.membersOf(month);
    final visible = members.where((p) {
      final st = store.statusOf(p, month);
      return switch (_filter) {
        _Filter.all => true,
        _Filter.unpaid => st == PayStatus.unpaid || st == PayStatus.partial,
        _Filter.paid => st == PayStatus.paid || st == PayStatus.exempt,
      };
    }).toList();

    return Scaffold(
      resizeToAvoidBottomInset: false,
      bottomNavigationBar: widget.bottomBar,
      appBar: AppBar(
        title: const Text('Aylık Çizelge'),
        actions: [
          IconButton(
            tooltip: 'Hatırlatma mesajı kopyala',
            icon: const Icon(Icons.campaign_outlined),
            onPressed: summary.unpaid.isEmpty
                ? null
                : () => copyToClipboard(
                    context,
                    _reminderText(store, month, summary),
                    message: 'Hatırlatma mesajı kopyalandı, WhatsApp grubuna yapıştırabilirsiniz',
                  ),
          ),
          const SettingsButton(),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 8),
        children: [
          MonthSwitcher(
            month: month,
            max: addMonths(store.currentMonth, 1),
            onChanged: (m) => setState(() => _month = m),
          ),
          _SummaryCard(summary: summary),
          ..._notices(context, store, month, summary),
          if (members.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  const Icon(Icons.emoji_food_beverage_outlined, size: 64),
                  const SizedBox(height: 12),
                  Text(
                    store.people.isEmpty
                        ? 'Henüz kimse eklenmedi.\n"Kişiler" sekmesinden çay ocağına katılanları ekleyin.'
                        : 'Bu ay ödeme yapacak kişi yok.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: SegmentedButton<_Filter>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: _Filter.all,
                    label: Text('Hepsi (${members.length})'),
                  ),
                  ButtonSegment(
                    value: _Filter.unpaid,
                    label: Text('Ödemeyen (${summary.unpaid.length})'),
                  ),
                  ButtonSegment(
                    value: _Filter.paid,
                    label: Text(
                      'Ödeyen (${summary.paidCount + summary.exemptCount})',
                    ),
                  ),
                ],
                selected: {_filter},
                onSelectionChanged: (s) => setState(() => _filter = s.first),
              ),
            ),
            for (final p in visible) _PaymentTile(person: p, month: month),
          ],
        ],
      ),
    );
  }

  List<Widget> _notices(
    BuildContext context,
    AppStore store,
    MonthKey month,
    MonthSummary s,
  ) {
    final widgets = <Widget>[];
    final due = store.dueDateOf(month);
    if (s.unpaid.isNotEmpty) {
      if (store.isOverdue(month)) {
        widgets.add(
          NoticeBanner(
            icon: Icons.warning_amber_rounded,
            error: true,
            text:
                'Son ödeme günü (${dateLabel(due)}) geçti! ${s.unpaid.length} kişi henüz ödemedi: '
                '${s.unpaid.map((p) => p.name).join(', ')}',
          ),
        );
      } else if (month == store.currentMonth) {
        final today = DateTime(store.now.year, store.now.month, store.now.day);
        final days = due.difference(today).inDays;
        widgets.add(
          NoticeBanner(
            icon: Icons.schedule,
            text: days == 0
                ? 'Bugün son ödeme günü! ${s.unpaid.length} kişi henüz ödemedi.'
                : 'Son ödeme: ${dateLabel(due)} ($days gün kaldı). '
                      '${s.unpaid.length} kişi henüz ödemedi.',
          ),
        );
      }
    } else if (s.memberCount > 0 &&
        s.paidCount + s.exemptCount == s.memberCount) {
      widgets.add(
        const NoticeBanner(
          icon: Icons.check_circle_outline,
          text: 'Herkes ödedi, bu ay tamam!',
        ),
      );
    }

    // Önceki aylardan kalan borçlar
    final oldDebtors = store.debtors
        .where((d) => store.overdueMonthsOf(d.$1).any((m) => m != month))
        .toList();
    if (month == store.currentMonth && oldDebtors.isNotEmpty) {
      widgets.add(
        NoticeBanner(
          icon: Icons.history,
          error: true,
          text:
              'Toplam gecikmiş borç: ${money(store.totalOverdueDebt)} '
              '(${store.debtors.length} kişi). Ayrıntı için "Kişiler" sekmesine bakın.',
        ),
      );
    }
    return widgets;
  }

  String _reminderText(AppStore store, MonthKey month, MonthSummary s) {
    final buf = StringBuffer()
      ..writeln('☕ Çay Ocağı - ${monthLabel(month)} ödeme hatırlatması')
      ..writeln('Son ödeme günü: ${dateLabel(store.dueDateOf(month))}')
      ..writeln()
      ..writeln('Henüz ödemeyenler:');
    for (final p in s.unpaid) {
      buf.writeln('• ${p.name}: ${money(store.remainingFor(p, month))}');
    }
    buf
      ..writeln()
      ..write('Teşekkürler 🙏');
    return buf.toString();
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary});

  final MonthSummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final cs = Theme.of(context).colorScheme;
    final payable = s.memberCount - s.exemptCount;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: StatTile(label: 'Beklenen', value: money(s.expected)),
                ),
                Expanded(
                  child: StatTile(
                    label: 'Toplanan',
                    value: money(s.collected),
                    color: Colors.green.shade700,
                  ),
                ),
                Expanded(
                  child: StatTile(
                    label: 'Kalan',
                    value: money(s.remaining),
                    color: s.remaining > 0 ? cs.error : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: s.progress, minHeight: 10),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${s.paidCount}/$payable kişi ödedi'),
                if (s.exemptCount > 0) Text('${s.exemptCount} muaf'),
                Text('%${(s.progress * 100).round()}'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.person, required this.month});

  final Person person;
  final MonthKey month;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final status = store.statusOf(person, month);
    final fee = store.feeFor(person, month);
    final paid = store.paidAmount(person, month);
    final pastDebt = store
        .overdueMonthsOf(person)
        .where((m) => m != month)
        .fold(0.0, (s, m) => s + store.remainingFor(person, m));

    final subtitle = <String>[
      switch (status) {
        PayStatus.paid => '${money(paid)} ödendi',
        PayStatus.partial => '${money(paid)} / ${money(fee)}',
        PayStatus.unpaid => '${money(fee)} bekleniyor',
        PayStatus.exempt => 'Bu ay muaf',
      },
      if (status != PayStatus.exempt)
        ?collectorsText(store, store.paymentFor(person.id, month)),
      if (pastDebt > 0) 'Eski borç: ${money(pastDebt)}',
    ].join(' • ');

    return ListTile(
      leading: PersonAvatar(person.name),
      title: Text(person.name),
      subtitle: Text(
        subtitle,
        style: pastDebt > 0
            ? TextStyle(color: Theme.of(context).colorScheme.error)
            : null,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusChip(status),
          Checkbox(
            value: status == PayStatus.paid || status == PayStatus.exempt,
            onChanged: (v) async {
              if (v == true) {
                store.markPaidFull(person, month);
              } else if (await confirmUndoPayment(context, person, month)) {
                store.clearPayment(person, month);
              }
            },
          ),
        ],
      ),
      onTap: () => showPaymentSheet(context, person, month),
      onLongPress: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PersonDetailScreen(personId: person.id),
        ),
      ),
    );
  }
}

/// "Ali tahsil etti" / "Ali 150 ₺, Veli 150 ₺". Takip yoksa null.
String? collectorsText(AppStore store, Payment? pay) {
  if (!store.tracksHolders || pay == null || pay.amount <= 0) return null;
  final parts = pay.collectedBy;
  if (parts.isEmpty) return null;
  if (parts.length == 1 && pay.unassigned == 0) {
    return '${store.nameOf(parts.keys.first)} tahsil etti';
  }
  return 'Tahsil: ${[for (final e in parts.entries) '${store.nameOf(e.key)} ${money(e.value)}', if (pay.unassigned > 0) 'kayıtsız ${money(pay.unassigned)}'].join(', ')}';
}

/// Ödeme/muafiyet kaydını kaldırmadan önce onay ister.
Future<bool> confirmUndoPayment(
  BuildContext context,
  Person person,
  MonthKey month,
) {
  final store = StoreScope.read(context);
  final pay = store.paymentFor(person.id, month);
  if (pay == null) return Future.value(true);
  if (pay.exempt) {
    return confirm(
      context,
      title: 'Muafiyet kaldırılsın mı?',
      message:
          '${person.name} için ${monthLabel(month)} muafiyeti kaldırılacak ve '
          'ödeme bekleniyor olarak görünecek.',
      okText: 'Kaldır',
      destructive: true,
    );
  }
  final who = collectorsText(store, pay);
  return confirm(
    context,
    title: 'Ödeme geri alınsın mı?',
    message:
        '${person.name} kişisinin ${monthLabel(month)} ödemesi '
        '(${money(pay.amount)}) geri alınacak ve ödemedi olarak görünecek.'
        '${who == null ? '' : '\n\n$who.'}\n\nEmin misiniz?',
    okText: 'Geri al',
    destructive: true,
  );
}

/// Bir kişinin bir aylık ödemesini düzenleme penceresi.
Future<void> showPaymentSheet(
  BuildContext context,
  Person person,
  MonthKey month,
) {
  final store = StoreScope.read(context);
  final fee = store.feeFor(person, month);
  final existing = store.paymentFor(person.id, month);
  final ctrl = TextEditingController(
    text: moneyInput(
      existing != null && existing.amount > 0 ? existing.amount : fee,
    ),
  );
  final formKey = GlobalKey<FormState>();
  var collector = store.actor;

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
              Text(person.name, style: Theme.of(ctx).textTheme.titleLarge),
              Text('${monthLabel(month)} • Aylık ücret: ${money(fee)}'),
              if (existing != null)
                Text(
                  existing.exempt
                      ? 'Muaf olarak işaretlendi (${dateLabel(existing.date)})'
                      : 'Son işlem: ${dateLabel(existing.date)}',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              if (collectorsText(store, existing) case final who?)
                Text(who, style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: 16),
              MoneyField(
                controller: ctrl,
                label: 'Ödenen tutar',
                helper: 'Eksik ödemede kalan tutar borç olarak görünür',
              ),
              if (store.tracksHolders) ...[
                const SizedBox(height: 12),
                AdminPicker(
                  label: 'Parayı alan yönetici',
                  value: collector,
                  onChanged: (v) => setState(() => collector = v),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.check),
                label: const Text('Ödemeyi kaydet'),
                onPressed: () {
                  if (!formKey.currentState!.validate()) return;
                  store.setPayment(
                    person,
                    month,
                    parseMoney(ctrl.text)!,
                    collector: collector,
                  );
                  Navigator.pop(ctx);
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.beach_access_outlined),
                      label: const Text('Bu ay muaf'),
                      onPressed: () {
                        store.setExempt(person, month);
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.undo),
                      label: const Text('Kaydı sil'),
                      onPressed: existing == null
                          ? null
                          : () async {
                              if (!await confirmUndoPayment(
                                ctx,
                                person,
                                month,
                              )) {
                                return;
                              }
                              store.clearPayment(person, month);
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

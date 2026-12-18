import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'format.dart';
import 'main.dart';
import 'models.dart';
import 'screens/settings_screen.dart';

/// Her ekranın sağ üstündeki ayarlar butonu.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Ayarlar',
    icon: const Icon(Icons.settings_outlined),
    onPressed: () => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String okText = 'Evet',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                  foregroundColor: Theme.of(ctx).colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(okText),
        ),
      ],
    ),
  );
  return result ?? false;
}

void showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<void> copyToClipboard(
  BuildContext context,
  String text, {
  String message = 'Panoya kopyalandı',
}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showSnack(context, message);
}

/// Para girişi için TextFormField.
class MoneyField extends StatelessWidget {
  const MoneyField({
    super.key,
    required this.controller,
    required this.label,
    this.required = true,
    this.helper,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final bool required;
  final String? helper;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    autofocus: autofocus,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      suffixText: '₺',
      border: const OutlineInputBorder(),
    ),
    validator: (v) {
      if ((v ?? '').trim().isEmpty) {
        return required ? 'Tutar girin' : null;
      }
      return parseMoney(v!) == null ? 'Geçerli bir tutar girin' : null;
    },
  );
}

/// "< Aralık 2026 >" ay seçici.
class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({
    super.key,
    required this.month,
    required this.onChanged,
    this.max,
  });

  final MonthKey month;
  final ValueChanged<MonthKey> onChanged;
  final MonthKey? max;

  @override
  Widget build(BuildContext context) {
    final canNext = max == null || month.compareTo(max!) < 0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Önceki ay',
          icon: const Icon(Icons.chevron_left),
          onPressed: () => onChanged(addMonths(month, -1)),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () async {
            final picked = await pickMonth(context, month);
            if (picked != null) onChanged(picked);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              monthLabel(month),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Sonraki ay',
          icon: const Icon(Icons.chevron_right),
          onPressed: canNext ? () => onChanged(addMonths(month, 1)) : null,
        ),
      ],
    );
  }
}

/// Yıl + ay seçim penceresi.
Future<MonthKey?> pickMonth(BuildContext context, MonthKey initial) {
  var year = monthStart(initial).year;
  return showDialog<MonthKey>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              onPressed: () => setState(() => year--),
              icon: const Icon(Icons.chevron_left),
            ),
            Text('$year'),
            IconButton(
              onPressed: () => setState(() => year++),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        content: SizedBox(
          width: 300,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var m = 1; m <= 12; m++)
                ChoiceChip(
                  label: SizedBox(
                    width: 56,
                    child: Text(monthName(m), textAlign: TextAlign.center),
                  ),
                  selected: initial == monthKeyOf(DateTime(year, m)),
                  onSelected: (_) =>
                      Navigator.pop(ctx, monthKeyOf(DateTime(year, m))),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Ödeme durumunu gösteren renkli etiket.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final PayStatus status;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (text, bg, fg) = switch (status) {
      PayStatus.paid => ('Ödendi', Colors.green.shade600, Colors.white),
      PayStatus.partial => ('Kısmi', Colors.orange.shade700, Colors.white),
      PayStatus.unpaid => ('Ödenmedi', cs.errorContainer, cs.onErrorContainer),
      PayStatus.exempt => (
        'Muaf',
        cs.surfaceContainerHighest,
        cs.onSurfaceVariant,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Kişi baş harfli avatar.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar(this.name, {super.key, this.dimmed = false});

  final String name;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s.characters.first.toUpperCase())
        .join();
    return CircleAvatar(
      backgroundColor: dimmed
          ? cs.surfaceContainerHighest
          : cs.primaryContainer,
      foregroundColor: dimmed ? cs.onSurfaceVariant : cs.onPrimaryContainer,
      child: Text(initials.isEmpty ? '?' : initials),
    );
  }
}

/// Özet kartlarında kullanılan küçük değer kutusu.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.labelMedium),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: t.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

/// Uyarı / bilgi bandı.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.icon,
    required this.text,
    this.error = false,
    this.action,
  });

  final IconData icon;
  final String text;
  final bool error;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = error ? cs.errorContainer : cs.secondaryContainer;
    final fg = error ? cs.onErrorContainer : cs.onSecondaryContainer;
    return Card(
      color: bg,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Row(
          children: [
            Icon(icon, color: fg),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text, style: TextStyle(color: fg)),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// Yönetici seçimi (bulut modu): parayı alan, harcayan, teslim eden...
class AdminPicker extends StatelessWidget {
  const AdminPicker({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.exclude,
  });

  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;

  /// Listede gösterilmeyecek kişi (ör. parayı veren, alan listesinde olmaz).
  final String? exclude;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final me = store.actor;
    final choices = [
      ...{?value, ...store.holderChoices},
    ].where((e) => e != exclude).toList();
    return DropdownButtonFormField<String>(
      initialValue: choices.contains(value) ? value : null,
      key: ValueKey('$label-$value-$exclude'),
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.person_pin_outlined),
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final e in choices)
          DropdownMenuItem(
            value: e,
            child: Text(
              e == me ? '${store.nameOf(e)} (ben)' : store.nameOf(e),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      validator: (v) => v == null ? 'Seçin' : null,
      onChanged: onChanged,
    );
  }
}

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/transaction.dart';
import '../../l10n/app_text.dart';
import '../common/printable.dart';
import '../common/ui_kit.dart';
import 'pos_screen.dart';

/// Short receipt number from the sale id, easy to read out at the counter.
String receiptNumber(TransactionRecord record) {
  final id = record.id;
  return id.length <= 8 ? id : id.substring(id.length - 8);
}

/// The receipt for a saved sale, ready to print or send to the customer.
class ReceiptScreen extends StatelessWidget {
  const ReceiptScreen({
    super.key,
    required this.services,
    required this.record,
    this.changeMinor = 0,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final TransactionRecord record;

  /// Change handed back, when the customer paid more than the total.
  final int changeMinor;
  final AppLocale locale;

  String t(String key) => AppText.get(locale, key);

  String _html(String shop, String? phone, String? address) {
    final rows = StringBuffer();
    for (final l in record.lines) {
      rows.write('<tr><td>${htmlEscape(l.description)}</td>'
          '<td>${htmlEscape(formatQuantity(l.quantity, locale))}</td>'
          '<td>${htmlEscape(formatMoney(l.sellingPriceMinor, locale))}</td>'
          '<td>${htmlEscape(formatMoney(l.lineTotalMinor, locale))}</td></tr>');
    }
    String line(String label, int minor) =>
        '<tr><th colspan="3">${htmlEscape(label)}</th><td>${htmlEscape(formatMoney(minor, locale))}</td></tr>';
    final contact = [if (phone != null) phone, if (address != null) address].map(htmlEscape).join(' · ');
    final body = '''
${contact.isEmpty ? '' : '<p style="text-align:center">$contact</p>'}
<p class="meta"><span>${htmlEscape(t('receipt_no'))}: ${htmlEscape(receiptNumber(record))}</span><span>${htmlEscape(formatDate(record.createdAt, locale))} ${htmlEscape(formatTime(record.createdAt, locale))}</span></p>
<table><thead><tr><th>${htmlEscape(t('receipt_item'))}</th><th>${htmlEscape(t('receipt_qty'))}</th><th>${htmlEscape(t('receipt_rate'))}</th><th>${htmlEscape(t('total'))}</th></tr></thead>
<tbody>$rows</tbody>
<tfoot>${line(t('total'), record.totalMinor)}${line(t('amount_paid'), record.paidMinor + changeMinor)}${changeMinor > 0 ? line(t('returnable'), changeMinor) : ''}${record.dueMinor > 0 ? line(t('due'), record.dueMinor) : ''}</tfoot></table>
${record.paymentMethod == null ? '' : '<p>${htmlEscape(t('payment_method_label'))}: ${htmlEscape(t(record.paymentMethod!.name))}</p>'}
<p style="text-align:center">${htmlEscape(t('receipt_thanks'))}</p>
''';
    return printablePage(
      title: '${t('receipt')} ${receiptNumber(record)}',
      heading: shop,
      bodyHtml: body,
      lang: locale == AppLocale.bangla ? 'bn' : 'en',
    );
  }

  Future<void> _share(BuildContext context) async {
    final profile = await services.repository.getProfile();
    final shared = await sharePrintable(
      services,
      filename: 'receipt_${receiptNumber(record)}.html',
      title: t('receipt'),
      html: _html(profile?.name ?? '', profile?.phone, profile?.address),
    );
    if (context.mounted) reportShare(context, shared, failure: t('share_failed'));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('receipt'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            Icon(Icons.check_circle, size: 48, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: Space.sm),
            Text(t('sale_saved'), style: text.titleLarge, textAlign: TextAlign.center),
            Text('${t('receipt_no')}: ${receiptNumber(record)}', textAlign: TextAlign.center),
            const SizedBox(height: Space.md),
            for (final l in record.lines)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(l.description),
                subtitle: Text('${formatMoney(l.sellingPriceMinor, locale)} × ${formatQuantity(l.quantity, locale)}'),
                trailing: Text(formatMoney(l.lineTotalMinor, locale)),
              ),
            const Divider(),
            _row(text, t('total'), record.totalMinor),
            _row(text, t('amount_paid'), record.paidMinor + changeMinor),
            if (changeMinor > 0) _row(text, t('returnable'), changeMinor),
            if (record.dueMinor > 0) _row(text, t('due'), record.dueMinor),
            const SizedBox(height: Space.lg),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: () => _share(context),
              icon: const Icon(Icons.print_outlined),
              label: Text(t('share_print')),
            ),
            const SizedBox(height: Space.sm),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(t('pos_next_sale')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(TextTheme text, String label, int minor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xs),
        child: Row(
          children: [
            Expanded(child: Text(label, style: text.titleMedium)),
            Text(formatMoney(minor, locale), style: text.titleMedium),
          ],
        ),
      );
}

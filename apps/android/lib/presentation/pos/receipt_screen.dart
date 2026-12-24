import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/transaction.dart';
import '../../l10n/app_text.dart';
import '../documents/receipt_documents.dart';
import '../common/ui_kit.dart';

/// Short receipt number from the sale id, easy to read out at the counter.
String receiptNumber(TransactionRecord record) => shortReceiptNumber(record.id);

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

  Future<void> _open(BuildContext context) =>
      openSaleReceipt(context, services: services, locale: locale, record: record, changeMinor: changeMinor);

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
            Text('${t('receipt_no')}: ${receiptNumberText(record.id, locale)}', textAlign: TextAlign.center),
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
              onPressed: () => _open(context),
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(t('receipt_open')),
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

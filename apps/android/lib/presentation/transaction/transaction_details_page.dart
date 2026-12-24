import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/services/sale_returns.dart';
import '../common/ui_kit.dart';
import '../documents/receipt_documents.dart';
import 'sale_return_screen.dart';

import '../../application/sale/sale_service.dart';
import '../../domain/models/transaction.dart';
import '../../l10n/app_text.dart';
import 'share_receipt_sheet.dart';

/// Displays all details of a saved sale transaction.
/// No edit/delete actions are exposed here. Storage immutability is not yet enforced.
class TransactionDetailsPage extends StatelessWidget {
  const TransactionDetailsPage({
    super.key,
    required this.transaction,
    this.locale = AppLocale.bangla,
    this.services,
  });

  final TransactionRecord transaction;

  /// When given, the receipt opens as a printable page; otherwise as text.
  final AppServices? services;
  final AppLocale locale;

  String t(String key) => AppText.get(locale, key);

  String money(int minor) {
    final taka = minorToTaka(minor);
    final display = locale == AppLocale.bangla ? toBanglaDigits(taka) : taka;
    return locale == AppLocale.bangla ? '৳$display' : 'BDT $display';
  }

  String quantityText(double qty) {
    final text = qty == qty.truncateToDouble()
        ? qty.truncate().toString()
        : qty.toString();
    return locale == AppLocale.bangla ? toBanglaDigits(text) : text;
  }

  @override
  Widget build(BuildContext context) {
    final total = transaction.totalMinor;
    final paid = transaction.paidMinor;
    final due = transaction.dueMinor;

    return Scaffold(
      appBar: AppBar(
        title: Text(t(switch (transaction.type) {
          TransactionType.returnTransaction => 'return_done',
          TransactionType.expense => 'expense_title',
          TransactionType.purchase => 'purchase_title',
          TransactionType.paymentReceived => 'dues_payment_purpose',
          _ => 'sale_details_title',
        })),
        actions: [
          if (const {
            TransactionType.sale,
            TransactionType.serviceSale,
            TransactionType.paymentReceived,
            TransactionType.expense,
            TransactionType.purchase,
          }.contains(transaction.type))
            IconButton(
              key: const Key('transaction_paper'),
              icon: const Icon(Icons.receipt_long_outlined),
              tooltip: t(switch (transaction.type) {
                TransactionType.expense || TransactionType.purchase => 'voucher_open',
                _ => 'share_receipt',
              }),
              onPressed: () => services != null
                  ? openTransactionPaper(context, services: services!, locale: locale, record: transaction)
                  : showModalBottomSheet<void>(
                      context: context,
                      builder: (_) => ShareReceiptSheet(transaction: transaction, locale: locale),
                    ),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              transaction.lines.first.description,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              '${t('total')}: ${money(total)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Text(
              t('line_description'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final line in transaction.lines)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.description,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('${t('quantity')}: ${quantityText(line.quantity)}'),
                          Text('${t('price')}: ${money(line.sellingPriceMinor)}'),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(t('line_total')),
                          Text(money(line.lineTotalMinor)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(t('total'), style: Theme.of(context).textTheme.titleMedium),
                        Text(money(total), style: Theme.of(context).textTheme.titleMedium),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(t('amount_paid')),
                        Text(money(paid)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(t('due')),
                        Text(
                          money(due),
                          style: TextStyle(
                            color: due > 0 ? Theme.of(context).colorScheme.error : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(t('payment_method')),
                        Text(
                          transaction.paymentMethod == null
                              ? t('payment_method_unset')
                              : t(transaction.paymentMethod!.name),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(t('paid_status')),
                        Text(
                          t(transaction.paymentStatus.name == 'paid'
                              ? 'paid_status'
                              : transaction.paymentStatus.name == 'partial'
                                  ? 'partial_status'
                                  : 'unpaid_status'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '${t('receipt_no')}: ${receiptNumberText(transaction.id, locale)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (services != null &&
                (transaction.type == TransactionType.sale || transaction.type == TransactionType.serviceSale)) ...[
              const SizedBox(height: 16),
              _ReturnsSection(services: services!, sale: transaction, locale: locale),
            ],
          ],
        ),
      ),
    );
  }
}

/// Returns already taken against a sale, and the button to take one.
class _ReturnsSection extends StatefulWidget {
  const _ReturnsSection({required this.services, required this.sale, required this.locale});

  final AppServices services;
  final TransactionRecord sale;
  final AppLocale locale;

  @override
  State<_ReturnsSection> createState() => _ReturnsSectionState();
}

class _ReturnsSectionState extends State<_ReturnsSection> {
  late Future<List<TransactionRecord>> _returns = _load();

  String t(String key) => AppText.get(widget.locale, key);

  Future<List<TransactionRecord>> _load() async =>
      returnsOf(widget.sale, await widget.services.repository.getTransactions());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<TransactionRecord>>(
      future: _returns,
      builder: (_, snapshot) {
        final returns = snapshot.data ?? const <TransactionRecord>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final r in returns)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.assignment_return_outlined),
                title: Text('${t('return_done')} · ${formatMoney(r.totalMinor, widget.locale)}'),
                subtitle: Text([
                  formatDate(r.createdAt, widget.locale),
                  '${t('return_refund')}: ${formatMoney(r.paidMinor, widget.locale)}',
                  if (r.note != null) r.note!,
                ].join(' · ')),
              ),
            if (widget.services.session.canRefund) OutlinedButton.icon(
              key: const Key('open_sale_return'),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final saved = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
                  builder: (_) => SaleReturnScreen(services: widget.services, sale: widget.sale, locale: widget.locale),
                ));
                if (saved == true && mounted) {
                  setState(() {
                    _returns = _load();
                  });
                  messenger.showSnackBar(SnackBar(content: Text(t('return_saved'))));
                }
              },
              icon: const Icon(Icons.assignment_return_outlined),
              label: Text(t('return_title')),
            ),
          ],
        );
      },
    );
  }
}

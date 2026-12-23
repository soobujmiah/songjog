import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/document_style.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/models/transaction.dart';
import '../../domain/services/amount_in_words.dart';
import '../../l10n/app_text.dart';
import '../common/document_kit.dart';
import '../common/document_output.dart';
import '../common/ui_kit.dart';

/// Short receipt number from a record id: its last eight digits, easy to
/// read out at the counter.
String shortReceiptNumber(String id) {
  final digits = id.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return id.length <= 8 ? id : id.substring(id.length - 8);
  return digits.length <= 8 ? digits : digits.substring(digits.length - 8);
}

/// The receipt number as shown, in the language's own digits.
String receiptNumberText(String id, AppLocale locale) {
  final number = shortReceiptNumber(id);
  return locale == AppLocale.bangla ? toBanglaDigits(number) : number;
}

/// Page size for a counter receipt in the chosen paper.
Size receiptPageSize(DocumentStyle style) => switch (style.receiptPaper) {
      ReceiptPaper.roll58 => roll58,
      ReceiptPaper.roll80 => roll80,
      ReceiptPaper.a4 => a4Portrait,
    };

String _inWords(DocumentContext doc, int minor) => takaInWords(minor, bangla: doc.locale == AppLocale.bangla);

/// A sale receipt, laid out for a receipt roll or for A4.
class SaleReceiptPage extends StatelessWidget {
  const SaleReceiptPage({
    super.key,
    required this.doc,
    required this.record,
    this.changeMinor = 0,
    this.customerName,
  });

  final DocumentContext doc;
  final TransactionRecord record;

  /// Change handed back, when the customer paid more than the total.
  final int changeMinor;
  final String? customerName;

  String get _number => receiptNumberText(record.id, doc.locale);

  List<(String, int)> get _totals => [
        (doc.t('total'), record.totalMinor),
        (doc.t('amount_paid'), record.paidMinor + changeMinor),
        if (changeMinor > 0) (doc.t('returnable'), changeMinor),
        if (record.dueMinor > 0) (doc.t('due'), record.dueMinor),
      ];

  @override
  Widget build(BuildContext context) =>
      doc.style.receiptPaper == ReceiptPaper.a4 ? _a4() : _roll(doc.style.receiptPaper == ReceiptPaper.roll58 ? 0.5 : 0.62);

  Widget _roll(double scale) {
    final small = paperText(15.3 * scale);
    final bold = small.copyWith(fontWeight: FontWeight.bold);
    Widget pair(String label, String value, {bool strong = false}) => Row(
          children: [
            Expanded(child: Text(label, style: strong ? bold : small)),
            Text(value, style: strong ? bold : small),
          ],
        );
    Widget rule() => Padding(
          padding: EdgeInsets.symmetric(vertical: 4 * scale),
          child: Container(height: 0.7, color: paperInk),
        );
    final modern = doc.style.template == DocumentTemplate.modern;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 10 * scale),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: modern ? 0 : 10 * scale),
            child: DocumentLetterhead(doc, scale: scale),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 10 * scale),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: 6 * scale),
                Text(doc.t('receipt'), textAlign: TextAlign.center, style: bold),
                pair('${doc.t('receipt_no')}: $_number',
                    '${formatDate(record.createdAt, doc.locale)} ${formatTime(record.createdAt, doc.locale)}'),
                if (customerName != null) Text('${doc.t('receipt_customer')}: $customerName', style: small),
                rule(),
                for (final l in record.lines) ...[
                  Text(l.description, style: small),
                  pair('  ${formatQuantity(l.quantity, doc.locale)} × ${formatMoney(l.sellingPriceMinor, doc.locale)}',
                      formatMoney(l.lineTotalMinor, doc.locale)),
                ],
                rule(),
                for (final (label, minor) in _totals)
                  pair(label, formatMoney(minor, doc.locale), strong: label == doc.t('total')),
                if (record.paymentMethod != null)
                  Text('${doc.t('payment_method_label')}: ${doc.t(record.paymentMethod!.name)}', style: small),
                rule(),
                Text(doc.style.footer ?? doc.t('receipt_thanks'), textAlign: TextAlign.center, style: small),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _a4() {
    final modern = doc.style.template == DocumentTemplate.modern;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: modern ? EdgeInsets.zero : const EdgeInsets.fromLTRB(40, 36, 40, 0),
          child: DocumentLetterhead(doc),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(40, 18, 40, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DocumentTitle(doc, doc.t('receipt')),
                const SizedBox(height: 16),
                DocumentFacts([
                  (doc.t('receipt_no'), _number),
                  (doc.t('date'), '${formatDate(record.createdAt, doc.locale)} ${formatTime(record.createdAt, doc.locale)}'),
                  if (customerName != null) (doc.t('receipt_customer'), customerName!),
                  if (record.paymentMethod != null) (doc.t('payment_method_label'), doc.t(record.paymentMethod!.name)),
                ]),
                const SizedBox(height: 14),
                DocumentTable(
                  doc: doc,
                  headers: ['#', doc.t('receipt_item'), doc.t('receipt_qty'), doc.t('receipt_rate'), doc.t('total')],
                  flex: const [1, 6, 2, 3, 3],
                  numeric: const {2, 3, 4},
                  rows: [
                    for (var i = 0; i < record.lines.length; i++)
                      [
                        formatCount(i + 1, doc.locale),
                        record.lines[i].description,
                        formatQuantity(record.lines[i].quantity, doc.locale),
                        formatMoney(record.lines[i].sellingPriceMinor, doc.locale),
                        formatMoney(record.lines[i].lineTotalMinor, doc.locale),
                      ],
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: 230,
                    child: Column(
                      children: [
                        for (final (label, minor) in _totals)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: [
                                Expanded(child: Text(label, style: paperText(11.5))),
                                Text(
                                  formatMoney(minor, doc.locale),
                                  style: paperText(11.5, weight: label == doc.t('total') ? FontWeight.bold : FontWeight.normal),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text('${doc.t('receipt_in_words')}: ${_inWords(doc, record.totalMinor)}', style: paperText(11, weight: FontWeight.w600)),
                const Spacer(),
                DocumentSignatures(doc, [doc.t('receipt_customer_signature'), doc.t('receipt_received_by')]),
                const SizedBox(height: 6),
                Text(doc.style.footer ?? doc.t('receipt_thanks'), textAlign: TextAlign.center, style: paperText(10.5, color: paperMuted)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A money receipt for a payment collected from a student, patient or member.
class MoneyReceiptPage extends StatelessWidget {
  const MoneyReceiptPage({
    super.key,
    required this.doc,
    required this.collection,
    required this.person,
    this.details = const [],
    this.balanceAfterMinor,
  });

  final DocumentContext doc;
  final Collection collection;
  final Person person;

  /// Labelled details about the person, such as ID, class and guardian, in
  /// the workspace's own words.
  final List<(String, String)> details;

  /// What is still owed after this payment; negative means paid ahead.
  final int? balanceAfterMinor;

  @override
  Widget build(BuildContext context) {
    final refund = collection.amountMinor < 0;
    final amount = collection.amountMinor.abs();
    final modern = doc.style.template == DocumentTemplate.modern;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: modern ? EdgeInsets.zero : const EdgeInsets.fromLTRB(36, 28, 36, 0),
          child: DocumentLetterhead(doc),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(36, 14, 36, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DocumentTitle(doc, doc.t(refund ? 'refund_receipt' : 'money_receipt')),
                const SizedBox(height: 14),
                DocumentFacts([
                  (doc.t('receipt_no'), receiptNumberText(collection.id, doc.locale)),
                  (doc.t('date'), '${formatDate(collection.createdAt, doc.locale)} ${formatTime(collection.createdAt, doc.locale)}'),
                  (doc.t(refund ? 'receipt_paid_to' : 'receipt_received_from'), person.name),
                  ...details,
                ]),
                const SizedBox(height: 12),
                DocumentTable(
                  doc: doc,
                  headers: [doc.t('receipt_purpose'), doc.t('receipt_method'), doc.t('receipt_amount')],
                  flex: const [6, 3, 3],
                  numeric: const {2},
                  rows: [
                    [collection.purpose, doc.t('collection_method_${collection.method.name}'), formatMoney(amount, doc.locale)],
                  ],
                ),
                const SizedBox(height: 8),
                Text('${doc.t('receipt_in_words')}: ${_inWords(doc, amount)}', style: paperText(11, weight: FontWeight.w600)),
                if (balanceAfterMinor != null && balanceAfterMinor != 0)
                  Text(
                    '${doc.t(balanceAfterMinor! > 0 ? 'receipt_still_due' : 'receipt_paid_ahead')}: ${formatMoney(balanceAfterMinor!.abs(), doc.locale)}',
                    style: paperText(11),
                  ),
                const Spacer(),
                DocumentSignatures(doc, [doc.t('receipt_payer_signature'), doc.t('receipt_received_by')]),
                DocumentFooter(doc),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Half an A4 sheet, landscape: the usual size of a money receipt book.
const halfA4 = Size(595, 421);

/// Opens the printable money receipt for [collection].
Future<void> openMoneyReceipt(
  BuildContext context, {
  required AppServices services,
  required AppLocale locale,
  required Collection collection,
  required Person person,
  List<(String, String)> details = const [],
  int? balanceAfterMinor,
}) =>
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: services,
        locale: locale,
        title: AppText.get(locale, collection.amountMinor < 0 ? 'refund_receipt' : 'money_receipt'),
        filename: 'money_receipt_${safeFilename(shortReceiptNumber(collection.id))}',
        pageSize: (_) => halfA4,
        build: (doc) => MoneyReceiptPage(
          doc: doc,
          collection: collection,
          person: person,
          details: details,
          balanceAfterMinor: balanceAfterMinor,
        ),
      ),
    ));

/// Opens the printable receipt for a saved sale, in the chosen paper.
Future<void> openSaleReceipt(
  BuildContext context, {
  required AppServices services,
  required AppLocale locale,
  required TransactionRecord record,
  int changeMinor = 0,
}) async {
  String? customerName;
  if (record.customerId != null) {
    customerName = (await services.repository.getCustomer(record.customerId!))?.name;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(MaterialPageRoute<void>(
    builder: (_) => PrintableScreen(
      services: services,
      locale: locale,
      title: AppText.get(locale, 'receipt'),
      filename: 'receipt_${safeFilename(shortReceiptNumber(record.id))}',
      pageSize: (doc) => receiptPageSize(doc.style),
      build: (doc) => SaleReceiptPage(doc: doc, record: record, changeMinor: changeMinor, customerName: customerName),
    ),
  ));
}

/// A money receipt for money that is not a person's fee: a donation, an
/// event fee and the like.
class GeneralReceiptPage extends StatelessWidget {
  const GeneralReceiptPage({
    super.key,
    required this.doc,
    required this.id,
    required this.at,
    required this.title,
    required this.receivedFrom,
    required this.purpose,
    required this.method,
    required this.amountMinor,
    this.details = const [],
    this.outgoing = false,
  });

  final DocumentContext doc;
  final String id;
  final DateTime at;
  final String title;

  /// For money paid out (a voucher or pay slip), the person paid.
  final bool outgoing;
  final String receivedFrom;
  final String purpose;
  final String method;
  final int amountMinor;
  final List<(String, String)> details;

  @override
  Widget build(BuildContext context) {
    final modern = doc.style.template == DocumentTemplate.modern;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: modern ? EdgeInsets.zero : const EdgeInsets.fromLTRB(36, 28, 36, 0),
          child: DocumentLetterhead(doc),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(36, 14, 36, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DocumentTitle(doc, title),
                const SizedBox(height: 14),
                DocumentFacts([
                  (doc.t('receipt_no'), receiptNumberText(id, doc.locale)),
                  (doc.t('date'), '${formatDate(at, doc.locale)} ${formatTime(at, doc.locale)}'),
                  (doc.t(outgoing ? 'receipt_paid_to' : 'receipt_received_from'), receivedFrom),
                  ...details,
                ]),
                const SizedBox(height: 12),
                DocumentTable(
                  doc: doc,
                  headers: [doc.t('receipt_purpose'), doc.t('receipt_method'), doc.t('receipt_amount')],
                  flex: const [6, 3, 3],
                  numeric: const {2},
                  rows: [
                    [purpose, method, formatMoney(amountMinor, doc.locale)],
                  ],
                ),
                const SizedBox(height: 8),
                Text('${doc.t('receipt_in_words')}: ${_inWords(doc, amountMinor)}', style: paperText(11, weight: FontWeight.w600)),
                const Spacer(),
                DocumentSignatures(
                  doc,
                  outgoing
                      ? [doc.t('receipt_receiver_signature'), doc.t('receipt_paid_by')]
                      : [doc.t('receipt_payer_signature'), doc.t('receipt_received_by')],
                ),
                DocumentFooter(doc),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Opens a general receipt, voucher or pay slip.
Future<void> openGeneralReceipt(
  BuildContext context, {
  required AppServices services,
  required AppLocale locale,
  required String id,
  required DateTime at,
  required String title,
  required String party,
  required String purpose,
  required String method,
  required int amountMinor,
  bool outgoing = false,
  List<(String, String)> details = const [],
}) =>
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: services,
        locale: locale,
        title: title,
        filename: 'receipt_${safeFilename(shortReceiptNumber(id))}',
        pageSize: (_) => halfA4,
        build: (doc) => GeneralReceiptPage(
          doc: doc,
          id: id,
          at: at,
          title: title,
          receivedFrom: party,
          purpose: purpose,
          method: method,
          amountMinor: amountMinor,
          outgoing: outgoing,
          details: details,
        ),
      ),
    ));

/// The right paper for any money entry: a sale receipt for sales, a money
/// receipt for dues paid, a voucher for expenses and purchases, a pay slip
/// for staff pay.
Future<void> openTransactionPaper(
  BuildContext context, {
  required AppServices services,
  required AppLocale locale,
  required TransactionRecord record,
  String? party,
}) async {
  String t(String key) => AppText.get(locale, key);
  final method = record.paymentMethod == null ? t('cash') : t(record.paymentMethod!.name);
  switch (record.type) {
    case TransactionType.sale || TransactionType.serviceSale:
      return openSaleReceipt(context, services: services, locale: locale, record: record);
    case TransactionType.paymentReceived:
      return openGeneralReceipt(context,
          services: services,
          locale: locale,
          id: record.id,
          at: record.createdAt,
          title: t('money_receipt'),
          party: party ?? record.lines.first.description,
          purpose: t('dues_payment_purpose'),
          method: method,
          amountMinor: record.paidMinor);
    case TransactionType.expense || TransactionType.purchase:
      final salary = record.category == 'salary' && (record.reference ?? '').startsWith('staff:');
      final head = record.category == null || record.category!.isEmpty
          ? ''
          : record.category!.startsWith('custom:')
              ? record.category!.substring(7)
              : t('expense_head_${record.category}');
      return openGeneralReceipt(context,
          services: services,
          locale: locale,
          id: record.id,
          at: record.createdAt,
          title: t(salary ? 'pay_slip' : record.type == TransactionType.purchase ? 'purchase_voucher' : 'expense_voucher'),
          party: party ?? (salary ? record.lines.first.description : (record.note?.trim().isNotEmpty ?? false) ? record.note!.trim() : head),
          purpose: record.lines.map((l) => l.description).join(', '),
          method: method,
          amountMinor: record.paidMinor > 0 ? record.paidMinor : record.totalMinor,
          outgoing: true,
          details: [if (head.isNotEmpty && !salary) (t('voucher_head'), head)]);
    default:
      return;
  }
}

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/customer.dart';
import '../../domain/models/transaction.dart';
import '../../domain/models/change_entry.dart';
import '../../l10n/app_text.dart';
import '../../domain/models/loyalty.dart';
import '../common/change_history_screen.dart';
import '../../app/app_theme.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../common/ui_kit.dart';
import '../documents/receipt_documents.dart';
import '../transaction/transaction_details_page.dart';

class CustomerDetailScreen extends StatefulWidget {
  const CustomerDetailScreen({super.key, required this.customer, required this.services, this.locale = AppLocale.bangla});

  final Customer customer;
  final AppServices services;
  final AppLocale locale;

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  List<TransactionRecord> _transactions = const [];
  late Customer _customer = widget.customer;
  bool _loading = true;
  bool _deleting = false;
  String t(String key) => AppText.get(widget.locale, key);

  String money(int minor) {
    final taka = minorToTaka(minor);
    final display = widget.locale == AppLocale.bangla ? toBanglaDigits(taka) : taka;
    return widget.locale == AppLocale.bangla ? '৳$display' : 'BDT $display';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  int _balance = 0;
  int _points = 0;
  LoyaltyRule _rule = const LoyaltyRule();

  Future<void> _load() async {
    final all = await widget.services.repository.getTransactions();
    final filtered = all.where((tx) => tx.customerId == widget.customer.id).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final balance = await widget.services.repository.getCustomerOpenBalance(widget.customer.id);
    final rule = await widget.services.loyaltyRule();
    final points = await widget.services.loyalty.balance(widget.customer.id);
    if (mounted) {
      setState(() {
        _transactions = filtered;
        _balance = balance;
        _rule = rule;
        _points = points;
        _loading = false;
      });
    }
  }

  Map<String, String> _snapshot(Customer c) => snapshot({'customer_name': c.name, 'customer_phone': c.phone});

  Future<void> _edit() async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppText.get(widget.locale, 'staff_cannot_edit'))));
      return;
    }
    final updated = await showDialog<Customer>(
      context: context,
      builder: (_) => _CustomerEditDialog(customer: _customer, locale: widget.locale),
    );
    if (updated == null || !mounted) return;
    await widget.services.repository.saveCustomer(updated);
    await widget.services.changes.edited('customer', updated.id,
        label: updated.name, before: _snapshot(_customer), after: _snapshot(updated));
    if (mounted) setState(() => _customer = updated);
  }

  Future<void> _delete() async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppText.get(widget.locale, 'staff_cannot_edit'))));
      return;
    }
    // A customer with sales or dues keeps their record, so the money history stays whole.
    if (_transactions.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('customer_delete_blocked'))));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('confirm_delete')),
        content: Text('${t('delete_customer')} ${widget.customer.name}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('skip'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('confirm_delete'))),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      setState(() => _deleting = true);
      await widget.services.repository.deleteCustomer(widget.customer.id);
      await widget.services.changes.action('customer', _customer.id, ChangeAction.removed,
          label: _customer.name, fields: _snapshot(_customer));
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_customer.name),
        actions: [
          if (widget.services.session.canEdit) IconButton(
            key: const Key('customer_edit'),
            icon: const Icon(Icons.edit_outlined),
            tooltip: t('edit_details'),
            onPressed: _edit,
          ),
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: t('change_history'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ChangeHistoryScreen(
                services: widget.services,
                locale: widget.locale,
                entity: 'customer',
                entityId: _customer.id,
                title: _customer.name,
              ),
            )),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: t('delete_customer'),
            onPressed: _deleting ? null : _delete,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.xl),
              children: [
                if (_customer.phone != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.call_outlined),
                    title: Text(_customer.phone!),
                    subtitle: Text(t('customer_phone')),
                  ),
                ResponsiveGrid(children: [
                  StatTile(
                    icon: Icons.pending_actions_outlined,
                    label: t('open_balance'),
                    value: formatMoney(_balance, widget.locale),
                    caption: _balance > 0 ? null : t('nothing_outstanding'),
                    valueColor: _balance > 0 ? StatusColors.of(context).attention : null,
                  ),
                  if (_rule.enabled)
                    StatTile(
                      icon: Icons.loyalty_outlined,
                      label: t('loyalty_title'),
                      value: formatCount(_points, widget.locale),
                      caption: formatMoney(_rule.valueOf(_points), widget.locale),
                    ),
                ]),
                if (_balance > 0 && widget.services.session.allows(WorkspaceModule.sales)) ...[
                  const SizedBox(height: Space.md),
                  FilledButton.icon(
                    key: const Key('customer_collect_dues'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                    onPressed: _collectDues,
                    icon: const Icon(Icons.payments_outlined),
                    label: Text(t('dues_collect')),
                  ),
                ],
                SectionHeading(t('workspace_home_recent')),
                if (_transactions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(Space.lg),
                    child: Center(child: Text(t('no_customer_transactions'))),
                  ),
                for (final tx in _transactions)
                  Card(
                    margin: const EdgeInsets.only(bottom: Space.sm),
                    child: ListTile(
                      title: Text(tx.type == TransactionType.paymentReceived ? t('dues_payment_purpose') : tx.lines.first.description),
                      subtitle: Text('${formatDate(tx.createdAt, widget.locale)} · ${money(tx.type == TransactionType.paymentReceived ? tx.paidMinor : tx.totalMinor)}'),
                      trailing: Text(t(switch (tx.type) {
                        TransactionType.paymentReceived => 'dues_paid_label',
                        TransactionType.returnTransaction => 'return_done',
                        _ => tx.paymentStatus == PaymentStatus.paid ? 'paid_status' : 'unpaid_status',
                      })),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => TransactionDetailsPage(transaction: tx, locale: widget.locale, services: widget.services),
                      )),
                    ),
                  ),
              ],
            ),
    );
  }

  /// Takes a payment against what the customer owes and offers the receipt.
  Future<void> _collectDues() async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showDialog<(int, PaymentMethod)>(
      context: context,
      builder: (_) => _DuesDialog(locale: widget.locale, owedMinor: _balance),
    );
    if (result == null) return;
    final now = DateTime.now();
    final record = TransactionRecord(
      id: 'duespay-${now.microsecondsSinceEpoch}',
      type: TransactionType.paymentReceived,
      createdAt: now,
      customerId: _customer.id,
      paymentStatus: PaymentStatus.paid,
      paymentMethod: result.$2,
      paidMinor: result.$1,
      lines: [
        TransactionLine(id: 'duespay-${now.microsecondsSinceEpoch}-1', description: _customer.name, quantity: 1, sellingPriceMinor: result.$1),
      ],
    );
    await widget.services.repository.saveTransaction(record);
    await widget.services.changes.added('dues_payment', record.id,
        label: _customer.name, fields: {'receipt_amount': formatMoney(result.$1, widget.locale)});
    await _load();
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(
      content: Text(t('dues_collected')),
      action: SnackBarAction(
        label: t('receipt_open'),
        onPressed: () => openTransactionPaper(context, services: widget.services, locale: widget.locale, record: record, party: _customer.name),
      ),
    ));
  }
}

class _DuesDialog extends StatefulWidget {
  const _DuesDialog({required this.locale, required this.owedMinor});

  final AppLocale locale;
  final int owedMinor;

  @override
  State<_DuesDialog> createState() => _DuesDialogState();
}

class _DuesDialogState extends State<_DuesDialog> {
  late final _amount = TextEditingController(text: minorToTaka(widget.owedMinor));
  PaymentMethod _method = PaymentMethod.cash;
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _done() {
    int amount;
    try {
      amount = takaToMinor(_amount.text);
    } on FormatException {
      setState(() => _error = t('pos_amount_invalid'));
      return;
    }
    if (amount <= 0 || amount > widget.owedMinor) {
      setState(() => _error = t('dues_amount_range').replaceFirst('{owed}', formatMoney(widget.owedMinor, widget.locale)));
      return;
    }
    Navigator.of(context).pop((amount, _method));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(t('dues_collect')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('dues_owed').replaceFirst('{owed}', formatMoney(widget.owedMinor, widget.locale))),
          const SizedBox(height: Space.sm),
          TextField(
            key: const Key('dues_amount'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: t('receipt_amount'), errorText: _error),
          ),
          const SizedBox(height: Space.sm),
          Wrap(spacing: Space.sm, children: [
            for (final m in PaymentMethod.values)
              ChoiceChip(label: Text(t(m.name)), selected: _method == m, onSelected: (_) => setState(() => _method = m)),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('cancel'))),
          FilledButton(key: const Key('dues_save'), onPressed: _done, child: Text(t('save'))),
        ],
      );
}

class _CustomerEditDialog extends StatefulWidget {
  const _CustomerEditDialog({required this.customer, required this.locale});

  final Customer customer;
  final AppLocale locale;

  @override
  State<_CustomerEditDialog> createState() => _CustomerEditDialogState();
}

class _CustomerEditDialogState extends State<_CustomerEditDialog> {
  late final _name = TextEditingController(text: widget.customer.name);
  late final _phone = TextEditingController(text: widget.customer.phone ?? '');

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(t('edit_details')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('customer_edit_name'),
              controller: _name,
              decoration: InputDecoration(labelText: t('customer_name')),
            ),
            TextField(
              key: const Key('customer_edit_phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: t('customer_phone')),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(
            key: const Key('customer_edit_save'),
            onPressed: () {
              final name = _name.text.trim();
              if (name.isEmpty) return;
              Navigator.pop(
                context,
                Customer(id: widget.customer.id, name: name, phone: _phone.text.trim().isEmpty ? null : _phone.text.trim()),
              );
            },
            child: Text(t('save')),
          ),
        ],
      );
}

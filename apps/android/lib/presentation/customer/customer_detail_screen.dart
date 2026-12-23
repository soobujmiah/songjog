import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/customer.dart';
import '../../domain/models/transaction.dart';
import '../../domain/models/change_entry.dart';
import '../../l10n/app_text.dart';
import '../../domain/models/loyalty.dart';
import '../common/change_history_screen.dart';
import '../common/ui_kit.dart';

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

  Future<void> _load() async {
    final all = await widget.services.repository.getTransactions();
    final filtered = all.where((tx) => tx.customerId == widget.customer.id).toList();
    if (mounted) setState(() { _transactions = filtered; _loading = false; });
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
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_customer.phone != null)
                          Text('${t('customer_phone')}: ${_customer.phone}', style: Theme.of(context).textTheme.bodyLarge),
                        const SizedBox(height: 8),
                        FutureBuilder<(LoyaltyRule, int)>(
                          future: () async {
                            final rule = await widget.services.loyaltyRule();
                            return (rule, await widget.services.loyalty.balance(widget.customer.id));
                          }(),
                          builder: (ctx, snap) {
                            final data = snap.data;
                            if (data == null || !data.$1.enabled) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                t('customer_points').replaceFirst('{points}', formatCount(data.$2, widget.locale)).replaceFirst(
                                    '{value}', formatMoney(data.$1.valueOf(data.$2), widget.locale)),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            );
                          },
                        ),
                        FutureBuilder<int>(
                          future: widget.services.repository.getCustomerOpenBalance(widget.customer.id),
                          builder: (ctx, snap) {
                            if (snap.data == null) return const SizedBox.shrink();
                            return Text('${t('open_balance')}: ${money(snap.data!)}', style: Theme.of(context).textTheme.titleMedium);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(t('workspace_home_recent'), style: Theme.of(context).textTheme.titleMedium),
                  ),
                ),
                if (_transactions.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(child: Text(t('no_customer_transactions'))),
                    ),
                  )
                else
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => Card(
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: ListTile(
                          title: Text(_transactions[index].lines.first.description),
                          subtitle: Text(money(_transactions[index].totalMinor)),
                          trailing: Text(t(_transactions[index].paymentStatus.name == 'paid' ? 'paid_status' : 'unpaid_status')),
                        ),
                      ),
                      childCount: _transactions.length,
                    ),
                  ),
              ],
            ),
    );
  }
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

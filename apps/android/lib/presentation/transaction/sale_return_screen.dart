import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../data/inventory/inventory_repository.dart';
import '../../domain/models/change_entry.dart';
import '../../domain/models/loyalty.dart';
import '../../domain/models/transaction.dart';
import '../../domain/services/sale_returns.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// Take goods back from a sale. The value comes off what the customer still
/// owes first, and the rest is handed back. Stock comes back for products
/// the shop counts. The sale itself is never changed.
class SaleReturnScreen extends StatefulWidget {
  const SaleReturnScreen({super.key, required this.services, required this.sale, this.locale = AppLocale.bangla});

  final AppServices services;
  final TransactionRecord sale;
  final AppLocale locale;

  @override
  State<SaleReturnScreen> createState() => _SaleReturnScreenState();
}

class _SaleReturnScreenState extends State<SaleReturnScreen> {
  List<TransactionRecord>? _previous;
  final Map<String, double> _quantities = {};
  final _reason = TextEditingController();
  PaymentMethod _method = PaymentMethod.cash;
  bool _saving = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _method = widget.sale.paymentMethod ?? PaymentMethod.cash;
    widget.services.repository.getTransactions().then((all) {
      if (mounted) setState(() => _previous = returnsOf(widget.sale, all));
    });
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  ReturnPlan? get _plan {
    if (_previous == null || _quantities.values.every((q) => q <= 0)) return null;
    try {
      return planReturn(widget.sale, _previous!, _quantities, discountLabel: t('return_discount_share'));
    } on ArgumentError {
      return null;
    }
  }

  Future<void> _save() async {
    final plan = _plan;
    if (plan == null || _saving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('return_confirm_title')),
        content: Text(t('return_confirm_message')
            .replaceFirst('{value}', formatMoney(plan.valueMinor, widget.locale))
            .replaceFirst('{refund}', formatMoney(plan.refundMinor, widget.locale))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('return_take'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    final now = DateTime.now();
    final record = returnRecord(
      widget.sale,
      plan,
      id: 'return-${now.microsecondsSinceEpoch}',
      at: now,
      method: _method,
      reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
    );
    try {
      await widget.services.repository.saveTransaction(record);
      // Stock back for counted products, matched by name as the counter sells them.
      final products = await widget.services.repository.getProducts();
      for (final line in record.lines.where((l) => l.sellingPriceMinor > 0)) {
        for (final p in products) {
          if (p.name == line.description) {
            await widget.services.inventory.addMovement(InventoryMovement(
              id: 'return:${record.id}:${p.id}',
              productId: p.id,
              quantity: line.quantity,
              kind: InventoryMovementKind.returned,
              at: now,
              transactionId: record.id,
            ));
            break;
          }
        }
      }
      final customerId = widget.sale.customerId;
      if (customerId != null) {
        final rule = await widget.services.loyaltyRule();
        final undo = rule.pointsFor(plan.valueMinor);
        final balance = await widget.services.loyalty.balance(customerId);
        final take = undo < balance ? undo : balance;
        if (take > 0) {
          await widget.services.loyalty.add(LoyaltyEntry(
            id: 'return:${record.id}',
            customerId: customerId,
            points: -take,
            at: now,
            transactionId: record.id,
          ));
        }
      }
      await widget.services.changes.added('return', record.id,
          label: widget.sale.lines.first.description,
          fields: snapshot({
            'return_value': formatMoney(plan.valueMinor, widget.locale),
            'return_refund': formatMoney(plan.refundMinor, widget.locale),
            'return_reason': record.note,
          }));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      widget.services.diagnostics.record(level: 'error', category: 'database', operation: 'sale_return', message: 'Return could not be saved');
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final previous = _previous;
    final text = Theme.of(context).textTheme;
    if (previous == null) {
      return Scaffold(appBar: AppBar(title: Text(t('return_title'))), body: const Center(child: CircularProgressIndicator()));
    }
    final lines = returnableLines(widget.sale, previous);
    final plan = _plan;
    return Scaffold(
      appBar: AppBar(title: Text(t('return_title'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            Text(t('return_hint'), style: text.bodySmall),
            const SizedBox(height: Space.md),
            for (final r in lines)
              Card(
                child: ListTile(
                  title: Text(r.line.description),
                  subtitle: Text(t('return_line_info')
                      .replaceFirst('{sold}', formatQuantity(r.line.quantity, widget.locale))
                      .replaceFirst('{left}', formatQuantity(r.remaining, widget.locale))),
                  trailing: r.remaining <= 0
                      ? Text(t('return_all_back'))
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: t('return_less'),
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: (_quantities[r.line.id] ?? 0) <= 0
                                  ? null
                                  : () => setState(() => _quantities[r.line.id] = ((_quantities[r.line.id] ?? 0) - 1).clamp(0, r.remaining).toDouble()),
                            ),
                            Text(formatQuantity(_quantities[r.line.id] ?? 0, widget.locale), style: text.titleMedium),
                            IconButton(
                              key: Key('return_more_${r.line.id}'),
                              tooltip: t('return_more'),
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: (_quantities[r.line.id] ?? 0) >= r.remaining
                                  ? null
                                  : () => setState(() => _quantities[r.line.id] = ((_quantities[r.line.id] ?? 0) + 1).clamp(0, r.remaining).toDouble()),
                            ),
                          ],
                        ),
                ),
              ),
            const SizedBox(height: Space.md),
            TextField(
              key: const Key('return_reason'),
              controller: _reason,
              decoration: InputDecoration(labelText: t('return_reason'), hintText: t('return_reason_hint')),
            ),
            const SizedBox(height: Space.md),
            DropdownButtonFormField<PaymentMethod>(
              initialValue: _method,
              decoration: InputDecoration(labelText: t('return_method')),
              items: [for (final m in PaymentMethod.values) DropdownMenuItem(value: m, child: Text(t(m.name)))],
              onChanged: (m) => setState(() => _method = m ?? _method),
            ),
            if (plan != null) ...[
              const SizedBox(height: Space.md),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: Column(
                    children: [
                      _row(t('return_value'), plan.valueMinor, text.titleMedium),
                      if (plan.creditMinor > 0) _row(t('return_credit'), plan.creditMinor, text.bodyLarge),
                      _row(t('return_refund'), plan.refundMinor, text.titleMedium),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: Space.lg),
            FilledButton.icon(
              key: const Key('return_save'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: plan == null || _saving ? null : _save,
              icon: const Icon(Icons.assignment_return_outlined),
              label: Text(t('return_take')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, int minor, TextStyle? style) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(child: Text(label, style: style)),
            Text(formatMoney(minor, widget.locale), style: style),
          ],
        ),
      );
}

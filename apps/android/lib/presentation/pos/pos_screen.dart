import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/product.dart';
import '../../domain/models/transaction.dart';
import '../../l10n/app_text.dart';
import '../../domain/models/customer.dart';
import '../../domain/models/loyalty.dart';
import '../common/ui_kit.dart';
import 'receipt_screen.dart';

class _CartLine {
  _CartLine({required this.description, required this.priceMinor, this.product}) : quantity = 1;

  final Product? product;
  final String description;
  final int priceMinor;
  double quantity;

  int get totalMinor => (priceMinor * quantity).round();
}

/// Counter sale: tap products to fill the cart, take the money, print or
/// share the receipt. Saves the same sale record as the full sale form, with
/// each product's cost so profit is known, and takes tracked stock.
class PosScreen extends StatefulWidget {
  const PosScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _search = TextEditingController();
  final _paid = TextEditingController();
  final _discount = TextEditingController();
  bool _discountPercent = false;
  final List<_CartLine> _cart = [];
  List<Product> _products = const [];
  Map<String, double> _stock = const {};
  PaymentMethod _method = PaymentMethod.cash;
  bool _loading = true;
  bool _saving = false;
  Customer? _customer;
  int _points = 0;
  bool _usePoints = false;
  LoyaltyRule _rule = const LoyaltyRule();

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    _paid.addListener(() => setState(() {}));
    _discount.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _paid.dispose();
    _discount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final products = await widget.services.repository.getProducts();
    final stock = await widget.services.inventory.getStock();
    final rule = await widget.services.loyaltyRule();
    if (!mounted) return;
    setState(() {
      _rule = rule;
      _products = [...products]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _stock = stock;
      _loading = false;
    });
  }

  int get _subtotalMinor => _cart.fold(0, (sum, l) => sum + l.totalMinor);

  /// The discount on the whole cart, as entered; -1 when it cannot be read.
  int get _discountMinor {
    final text = toLatinDigits(_discount.text.trim());
    if (text.isEmpty) return 0;
    if (_discountPercent) {
      final percent = double.tryParse(text);
      if (percent == null || percent < 0 || percent > 100) return -1;
      return (_subtotalMinor * percent / 100).round();
    }
    try {
      final amount = takaToMinor(text);
      return amount > _subtotalMinor ? -1 : amount;
    } on FormatException {
      return -1;
    }
  }

  int get _afterDiscountMinor => _subtotalMinor - (_discountMinor < 0 ? 0 : _discountMinor);

  /// Money off from the customer's points, never more than the bill.
  int get _pointsOffMinor {
    if (!_usePoints || _customer == null || !_rule.enabled || _points <= 0) return 0;
    final value = _rule.valueOf(_points);
    return value < _afterDiscountMinor ? value : _afterDiscountMinor;
  }

  int get _totalMinor => _afterDiscountMinor - _pointsOffMinor;

  Future<void> _pickCustomer() async {
    final picked = await showModalBottomSheet<Customer>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CustomerPicker(services: widget.services, locale: widget.locale),
    );
    if (picked == null || !mounted) return;
    final points = await widget.services.loyalty.balance(picked.id);
    if (!mounted) return;
    setState(() {
      _customer = picked;
      _points = points;
      _usePoints = false;
    });
  }

  /// A scanner types the barcode and presses Enter: add that product.
  void _scan(String raw) {
    final code = toLatinDigits(raw.trim());
    if (code.isEmpty) return;
    final byCode = _products.where((p) => p.barcode == code).toList();
    final byName = _products.where((p) => p.name.toLowerCase() == code.toLowerCase()).toList();
    final match = byCode.length == 1 ? byCode.single : (byName.length == 1 ? byName.single : null);
    if (match == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('pos_code_not_found'))));
      return;
    }
    _add(match);
    _search.clear();
  }

  int? get _paidMinor {
    final text = _paid.text.trim();
    if (text.isEmpty) return null;
    try {
      return takaToMinor(text);
    } on FormatException {
      return -1;
    }
  }

  double _inCart(Product p) => _cart.where((l) => l.product?.id == p.id).fold(0.0, (s, l) => s + l.quantity);

  void _add(Product p) {
    final stock = _stock[p.id];
    if (stock != null && _inCart(p) + 1 > stock) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(t('pos_stock_limit').replaceFirst('{count}', formatQuantity(stock, widget.locale))),
      ));
      return;
    }
    setState(() {
      final existing = _cart.where((l) => l.product?.id == p.id).firstOrNull;
      if (existing != null) {
        existing.quantity += 1;
      } else {
        _cart.add(_CartLine(product: p, description: p.name, priceMinor: p.sellingPriceMinor));
      }
    });
  }

  void _change(_CartLine line, double delta) {
    final stock = line.product == null ? null : _stock[line.product!.id];
    if (delta > 0 && stock != null && _inCart(line.product!) + delta > stock) return;
    setState(() {
      line.quantity += delta;
      if (line.quantity <= 0) _cart.remove(line);
    });
  }

  Future<void> _customItem() async {
    final item = await showDialog<(String, int)>(context: context, builder: (_) => _CustomItemDialog(locale: widget.locale));
    if (item == null) return;
    setState(() => _cart.add(_CartLine(description: item.$1, priceMinor: item.$2)));
  }

  Future<void> _complete() async {
    final total = _totalMinor;
    final entered = _paidMinor ?? total;
    if (_cart.isEmpty || entered < 0 || _saving || _discountMinor < 0) return;
    final discount = _discountMinor;
    final pointsOff = _pointsOffMinor;
    setState(() => _saving = true);
    try {
      final record = await SaleEntryService(widget.services.repository, widget.services.diagnostics).saveSale(
        lines: [
          for (final l in _cart)
            (description: l.description, quantity: l.quantity, priceMinor: l.priceMinor, costMinor: l.product?.costPriceMinor),
          // A discount is its own line with no cost, so the total and the
          // profit both come down by it.
          if (discount > 0) (description: t('pos_discount_line'), quantity: 1.0, priceMinor: -discount, costMinor: 0),
          if (pointsOff > 0) (description: t('pos_points_line'), quantity: 1.0, priceMinor: -pointsOff, costMinor: 0),
        ],
        paidMinor: clampPaid(entered, total),
        paymentMethod: _method,
        customerId: _customer?.id,
      );
      final customer = _customer;
      if (customer != null && _rule.enabled) {
        try {
          final used = _rule.pointsForValue(pointsOff);
          if (used > 0) {
            await widget.services.loyalty.add(LoyaltyEntry(
              id: 'redeem:${record.id}',
              customerId: customer.id,
              points: -used,
              at: record.createdAt,
              transactionId: record.id,
            ));
          }
          final earned = _rule.pointsFor(record.totalMinor);
          if (earned > 0) {
            await widget.services.loyalty.add(LoyaltyEntry(
              id: 'earn:${record.id}',
              customerId: customer.id,
              points: earned,
              at: record.createdAt,
              transactionId: record.id,
            ));
          }
        } catch (_) {
          widget.services.diagnostics.record(level: 'error', category: 'loyalty', operation: 'points', message: 'Points not recorded for sale');
        }
      }
      final quantities = <String, double>{};
      for (final l in _cart) {
        if (l.product != null) quantities[l.product!.id] = (quantities[l.product!.id] ?? 0) + l.quantity;
      }
      if (quantities.isNotEmpty) {
        try {
          await widget.services.inventory.recordSale(record.id, quantities, record.createdAt);
        } catch (_) {
          // The sale is saved; a stock update that failed is reported, not hidden.
          widget.services.diagnostics.record(
            level: 'error',
            category: 'inventory',
            operation: 'record_sale',
            message: 'Stock not updated for sale',
          );
        }
      }
      if (!mounted) return;
      final change = calculateReturnable(entered, total);
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ReceiptScreen(services: widget.services, locale: widget.locale, record: record, changeMinor: change),
        ),
      );
      if (!mounted) return;
      setState(() {
        _cart.clear();
        _paid.clear();
        _discount.clear();
        _discountPercent = false;
        _method = PaymentMethod.cash;
        _customer = null;
        _points = 0;
        _usePoints = false;
        _saving = false;
      });
      await _load();
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('sale_failed'))));
      }
    }
  }

  Widget _productGrid() {
    final q = _search.text.trim().toLowerCase();
    final code = toLatinDigits(q);
    final shown = q.isEmpty
        ? _products
        : _products.where((p) => p.name.toLowerCase().contains(q) || (p.barcode?.contains(code) ?? false)).toList();
    if (_products.isEmpty) {
      return EmptyState(icon: Icons.inventory_2_outlined, title: t('pos_no_products'), message: t('pos_no_products_hint'));
    }
    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        for (final p in shown)
          ActionChip(
            avatar: _inCart(p) > 0 ? CircleAvatar(child: Text(formatQuantity(_inCart(p), widget.locale))) : null,
            label: Text([
              p.name,
              formatMoney(p.sellingPriceMinor, widget.locale),
              if (_stock[p.id] != null) t('pos_left').replaceFirst('{count}', formatQuantity(_stock[p.id]!, widget.locale)),
            ].join(' · ')),
            onPressed: (_stock[p.id] ?? 1) <= 0 ? null : () => _add(p),
          ),
        ActionChip(
          avatar: const Icon(Icons.add),
          label: Text(t('pos_custom_item')),
          onPressed: _customItem,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final total = _totalMinor;
    final paid = _paidMinor;
    final change = paid == null || paid < 0 ? 0 : calculateReturnable(paid, total);
    final due = paid == null || paid < 0 ? 0 : total - clampPaid(paid, total);
    return Scaffold(
      appBar: AppBar(title: Text(t('pos'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(Space.md),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('pos_search'),
                    controller: _search,
                    textInputAction: TextInputAction.done,
                    onSubmitted: _scan,
                    decoration: InputDecoration(
                      helperText: t('pos_scan_hint'),
                      prefixIcon: const Icon(Icons.search),
                      hintText: t('pos_search'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  _productGrid(),
                  const Divider(height: Space.xl),
                  Text(t('pos_cart'), style: text.titleMedium),
                  if (_cart.isEmpty)
                    Padding(padding: const EdgeInsets.all(Space.md), child: Text(t('pos_cart_empty')))
                  else
                    for (final line in _cart)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(line.description),
                        subtitle: Text(
                          '${formatMoney(line.priceMinor, widget.locale)} × ${formatQuantity(line.quantity, widget.locale)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: t('pos_less'),
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () => _change(line, -1),
                            ),
                            Text(formatMoney(line.totalMinor, widget.locale)),
                            IconButton(
                              tooltip: t('pos_more'),
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: () => _change(line, 1),
                            ),
                          ],
                        ),
                      ),
                  const Divider(height: Space.xl),
                  if (_cart.isNotEmpty) ...[
                    if (_discountMinor > 0) ...[
                      Row(
                        children: [
                          Expanded(child: Text(t('pos_subtotal'))),
                          Text(formatMoney(_subtotalMinor, widget.locale)),
                        ],
                      ),
                      const SizedBox(height: Space.sm),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('pos_discount'),
                            controller: _discount,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: t('pos_discount'),
                              errorText: _discountMinor < 0 ? t('pos_discount_invalid') : null,
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: Space.sm),
                        SegmentedButton<bool>(
                          segments: [
                            ButtonSegment(value: false, label: Text(t('pos_discount_taka'))),
                            const ButtonSegment(value: true, label: Text('%')),
                          ],
                          selected: {_discountPercent},
                          onSelectionChanged: (v) => setState(() => _discountPercent = v.first),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                  ListTile(
                    key: const Key('pos_customer'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_outline),
                    title: Text(_customer?.name ?? t('pos_customer_pick')),
                    subtitle: _customer == null
                        ? Text(t('pos_customer_hint'))
                        : (_rule.enabled
                            ? Text(t('pos_points_balance')
                                .replaceFirst('{points}', formatCount(_points, widget.locale))
                                .replaceFirst('{value}', formatMoney(_rule.valueOf(_points), widget.locale)))
                            : null),
                    trailing: _customer == null
                        ? const Icon(Icons.chevron_right)
                        : IconButton(
                            tooltip: t('pos_customer_clear'),
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() {
                              _customer = null;
                              _points = 0;
                              _usePoints = false;
                            }),
                          ),
                    onTap: _pickCustomer,
                  ),
                  if (_customer != null && _rule.enabled && _points > 0 && _cart.isNotEmpty)
                    SwitchListTile(
                      key: const Key('pos_use_points'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(t('pos_use_points')),
                      subtitle: _usePoints ? Text('− ${formatMoney(_pointsOffMinor, widget.locale)}') : null,
                      value: _usePoints,
                      onChanged: (v) => setState(() => _usePoints = v),
                    ),
                  const SizedBox(height: Space.sm),
                  Row(
                    children: [
                      Expanded(child: Text(t('total'), style: text.titleLarge)),
                      Text(formatMoney(total, widget.locale), style: text.titleLarge),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  TextField(
                    controller: _paid,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: t('amount_paid'),
                      helperText: t('pos_paid_hint'),
                      errorText: paid == -1 ? t('pos_amount_invalid') : null,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Wrap(
                    spacing: Space.sm,
                    children: [
                      for (final m in PaymentMethod.values)
                        ChoiceChip(
                          label: Text(t(m.name)),
                          selected: _method == m,
                          onSelected: (_) => setState(() => _method = m),
                        ),
                    ],
                  ),
                  if (change > 0) ...[
                    const SizedBox(height: Space.sm),
                    Text('${t('change_due')}: ${formatMoney(change, widget.locale)}', style: text.titleMedium),
                  ],
                  if (due > 0) ...[
                    const SizedBox(height: Space.sm),
                    Text('${t('due')}: ${formatMoney(due, widget.locale)}',
                        style: text.titleMedium?.copyWith(color: Theme.of(context).colorScheme.error)),
                    if (_customer == null) Text(t('pos_due_needs_customer'), style: text.bodySmall),
                  ],
                  const SizedBox(height: Space.lg),
                  FilledButton.icon(
                    key: const Key('pos_complete'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                    onPressed: _cart.isEmpty || paid == -1 || _discountMinor < 0 || _saving ? null : _complete,
                    icon: const Icon(Icons.point_of_sale),
                    label: Text(t('complete_sale')),
                  ),
                ],
                ),
              ),
      ),
    );
  }
}

class _CustomItemDialog extends StatefulWidget {
  const _CustomItemDialog({required this.locale});

  final AppLocale locale;

  @override
  State<_CustomItemDialog> createState() => _CustomItemDialogState();
}

class _CustomItemDialogState extends State<_CustomItemDialog> {
  final _name = TextEditingController();
  final _price = TextEditingController();
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  void _submit() {
    int? price;
    try {
      price = takaToMinor(_price.text.trim());
    } on FormatException {
      price = null;
    }
    if (_name.text.trim().isEmpty || price == null || price <= 0) {
      setState(() => _error = t('pos_custom_invalid'));
      return;
    }
    Navigator.of(context).pop((_name.text.trim(), price));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t('pos_custom_item')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            decoration: InputDecoration(labelText: t('pos_item_name'), border: const OutlineInputBorder()),
          ),
          const SizedBox(height: Space.md),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: t('pos_item_price'), border: const OutlineInputBorder()),
          ),
          if (_error != null) ...[
            const SizedBox(height: Space.sm),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('cancel'))),
        FilledButton(onPressed: _submit, child: Text(t('pos_add_to_cart'))),
      ],
    );
  }
}

/// Pick a customer for the sale, or add one on the spot.
class _CustomerPicker extends StatefulWidget {
  const _CustomerPicker({required this.services, required this.locale});

  final AppServices services;
  final AppLocale locale;

  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  List<Customer> _all = const [];
  final _query = TextEditingController();
  final _phone = TextEditingController();

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    widget.services.repository.getCustomers().then((c) {
      if (mounted) setState(() => _all = c);
    });
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _addNew() async {
    final name = _query.text.trim();
    if (name.isEmpty) return;
    final customer = Customer(
      id: newLocalId('customer'),
      name: name,
      phone: _phone.text.trim().isEmpty ? null : toLatinDigits(_phone.text.trim()),
    );
    await widget.services.repository.saveCustomer(customer);
    await widget.services.changes.added('customer', customer.id, label: customer.name, fields: {'customer_name': customer.name});
    if (mounted) Navigator.of(context).pop(customer);
  }

  @override
  Widget build(BuildContext context) {
    final q = toLatinDigits(_query.text.trim().toLowerCase());
    final matches = [
      for (final c in _all)
        if (q.isEmpty || c.name.toLowerCase().contains(q) || (c.phone ?? '').contains(q)) c,
    ];
    final exact = _all.any((c) => c.name.toLowerCase() == q);
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.md + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('pos_customer_pick'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: Space.sm),
          TextField(
            key: const Key('customer_picker_query'),
            controller: _query,
            autofocus: true,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('customer_picker_hint')),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final c in matches.take(30))
                  ListTile(
                    title: Text(c.name),
                    subtitle: c.phone == null ? null : Text(c.phone!),
                    onTap: () => Navigator.of(context).pop(c),
                  ),
              ],
            ),
          ),
          if (q.isNotEmpty && !exact) ...[
            TextField(
              key: const Key('customer_picker_phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: t('customer_phone')),
            ),
            const SizedBox(height: Space.sm),
            FilledButton.icon(
              key: const Key('customer_picker_add'),
              onPressed: _addNew,
              icon: const Icon(Icons.person_add_alt),
              label: Text(t('customer_picker_add').replaceFirst('{name}', _query.text.trim())),
            ),
          ],
        ],
      ),
    );
  }
}

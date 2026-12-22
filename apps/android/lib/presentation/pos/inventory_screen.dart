import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../data/inventory/inventory_repository.dart';
import '../../domain/models/product.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import 'pos_screen.dart';

/// Product stock. A product is counted from the first time stock is
/// received; sales at the counter then take from it.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  List<Product> _products = const [];
  Map<String, double> _stock = const {};
  bool _loading = true;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final products = await widget.services.repository.getProducts();
    final stock = await widget.services.inventory.getStock();
    if (!mounted) return;
    setState(() {
      _products = [...products]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _stock = stock;
      _loading = false;
    });
  }

  Future<void> _move(Product product) async {
    final entry = await showModalBottomSheet<(InventoryMovementKind, double, String?)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _StockSheet(locale: widget.locale, product: product, stock: _stock[product.id]),
    );
    if (entry == null) return;
    final quantity = entry.$1 == InventoryMovementKind.received ? entry.$2 : -entry.$2;
    await widget.services.inventory.addMovement(InventoryMovement(
      id: newLocalId('stk'),
      productId: product.id,
      quantity: quantity,
      kind: entry.$1,
      at: DateTime.now(),
      note: entry.$3,
    ));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('inventory'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _products.isEmpty
                ? EmptyState(icon: Icons.inventory_2_outlined, title: t('pos_no_products'), message: t('pos_no_products_hint'))
                : ListView(
                    padding: const EdgeInsets.all(Space.md),
                    children: [
                      Text(t('inventory_hint'), style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: Space.sm),
                      for (final p in _products)
                        Card(
                          child: ListTile(
                            leading: Icon(
                              (_stock[p.id] ?? 1) <= 0 ? Icons.remove_shopping_cart_outlined : Icons.inventory_2_outlined,
                              color: (_stock[p.id] ?? 1) <= 0 ? Theme.of(context).colorScheme.error : null,
                            ),
                            title: Text(p.name),
                            subtitle: Text(_stock[p.id] == null
                                ? t('inventory_not_counted')
                                : t('pos_left').replaceFirst('{count}', formatQuantity(_stock[p.id]!, widget.locale))),
                            trailing: const Icon(Icons.edit_note),
                            onTap: () => _move(p),
                          ),
                        ),
                    ],
                  ),
      ),
    );
  }
}

class _StockSheet extends StatefulWidget {
  const _StockSheet({required this.locale, required this.product, required this.stock});

  final AppLocale locale;
  final Product product;
  final double? stock;

  @override
  State<_StockSheet> createState() => _StockSheetState();
}

class _StockSheetState extends State<_StockSheet> {
  final _quantity = TextEditingController();
  final _note = TextEditingController();
  InventoryMovementKind _kind = InventoryMovementKind.received;
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _quantity.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final quantity = double.tryParse(toLatinDigits(_quantity.text.trim()));
    if (quantity == null || quantity <= 0) {
      setState(() => _error = t('stock_quantity_invalid'));
      return;
    }
    if (_kind != InventoryMovementKind.received && quantity > (widget.stock ?? 0)) {
      setState(() => _error = t('stock_more_than_available'));
      return;
    }
    if (_kind == InventoryMovementKind.adjusted && _note.text.trim().isEmpty) {
      setState(() => _error = t('stock_reason_required'));
      return;
    }
    Navigator.of(context).pop((_kind, quantity, _note.text.trim().isEmpty ? null : _note.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final kinds = [
      InventoryMovementKind.received,
      if (widget.stock != null) ...[InventoryMovementKind.adjusted, InventoryMovementKind.damaged],
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.lg + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.product.name, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.sm,
            children: [
              for (final k in kinds)
                ChoiceChip(
                  label: Text(t('inventory_kind_${k.name}')),
                  selected: _kind == k,
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ],
          ),
          const SizedBox(height: Space.md),
          TextField(
            controller: _quantity,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: t('stock_quantity'), border: const OutlineInputBorder()),
          ),
          const SizedBox(height: Space.md),
          TextField(
            controller: _note,
            decoration: InputDecoration(
              labelText: t(_kind == InventoryMovementKind.received ? 'stock_note_supplier' : 'stock_note_reason'),
              border: const OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: Space.sm),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: Space.lg),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
            onPressed: _submit,
            child: Text(t('save')),
          ),
        ],
      ),
    );
  }
}

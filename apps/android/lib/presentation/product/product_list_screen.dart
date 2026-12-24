import 'package:flutter/material.dart';

import '../../domain/models/change_entry.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/product.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import 'barcode_label_screen.dart';

/// The shop's products: add, look up, change and remove. A barcode lets the
/// counter find a product with a scanner.
class ProductListScreen extends StatefulWidget {
  const ProductListScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends State<ProductListScreen> {
  List<Product> _products = const [];
  bool _loading = true;
  String t(String key) => AppText.get(widget.locale, key);
  String money(int minor) => formatMoney(minor, widget.locale);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final products = await widget.services.repository.getProducts();
    if (mounted) {
      setState(() {
        _products = products;
        _loading = false;
      });
    }
  }

  Future<void> _edit([Product? product]) async {
    if (product != null && !widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppText.get(widget.locale, 'staff_cannot_edit'))));
      return;
    }
    final result = await showModalBottomSheet<Product?>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ProductForm(
        locale: widget.locale,
        product: product,
        existing: _products,
      ),
    );
    if (result != null && mounted) {
      await widget.services.repository.saveProduct(result);
      Map<String, String> fields(Product p) => snapshot({
            'product_name': p.name,
            'product_price': minorToTaka(p.sellingPriceMinor),
            'product_cost': p.costPriceMinor == null ? null : minorToTaka(p.costPriceMinor!),
            'product_category': p.category,
            'product_barcode': p.barcode,
          });
      if (product == null) {
        await widget.services.changes.added('product', result.id, label: result.name, fields: fields(result));
      } else {
        await widget.services.changes.edited('product', result.id, label: result.name, before: fields(product), after: fields(result));
      }
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('product_saved'))));
    }
  }

  Future<bool> _confirmDelete(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('confirm_delete')),
        content: Text(t('product_delete_message').replaceFirst('{name}', product.name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(
            key: const Key('confirm_product_delete'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('delete_product')),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _delete(Product product) async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppText.get(widget.locale, 'staff_cannot_edit'))));
      return;
    }
    await widget.services.repository.deleteProduct(product.id);
    await widget.services.changes.action('product', product.id, ChangeAction.removed, label: product.name);
    await _load();
  }

  /// Makes one product for each size and colour of [base], so each has its
  /// own price, stock and barcode at the counter.
  Future<void> _variants(Product base) async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final names = await showDialog<List<String>>(context: context, builder: (_) => _VariantDialog(locale: widget.locale, base: base.name));
    if (names == null || names.isEmpty) return;
    final existing = {for (final p in _products) p.name};
    var made = 0;
    var i = 0;
    for (final name in names) {
      if (existing.contains(name)) continue;
      final p = Product(
        id: '${base.id}-v${DateTime.now().microsecondsSinceEpoch}-${i++}',
        name: name,
        sellingPriceMinor: base.sellingPriceMinor,
        costPriceMinor: base.costPriceMinor,
        category: base.category,
      );
      await widget.services.repository.saveProduct(p);
      await widget.services.changes.added('product', p.id, label: p.name, fields: {'product_name': p.name, 'product_price': minorToTaka(p.sellingPriceMinor)});
      made++;
    }
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('variants_made').replaceFirst('{count}', formatCount(made, widget.locale)))));
    }
  }

  void _details(Product product) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(product.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${t('product_price')}: ${money(product.sellingPriceMinor)}'),
            if (product.costPriceMinor != null) Text('${t('product_cost')}: ${money(product.costPriceMinor!)}'),
            if (product.category != null) Text('${t('product_category')}: ${product.category}'),
            if (product.barcode != null) Text('${t('product_barcode')}: ${product.barcode}'),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('product_variants'),
            onPressed: () {
              Navigator.pop(ctx);
              _variants(product);
            },
            child: Text(t('variants_make')),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (await _confirmDelete(product)) await _delete(product);
            },
            child: Text(t('delete_product')),
          ),
          FilledButton(
            key: const Key('product_edit'),
            onPressed: () {
              Navigator.pop(ctx);
              _edit(product);
            },
            child: Text(t('edit')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('products')),
        actions: [
          IconButton(
            key: const Key('open_labels'),
            tooltip: t('labels_title'),
            icon: const Icon(Icons.qr_code_2_outlined),
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => BarcodeLabelScreen(services: widget.services, locale: widget.locale),
              ));
              await _load();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: t('new_product'),
        onPressed: _loading ? null : () => _edit(),
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _products.isEmpty
              ? EmptyState(icon: Icons.inventory_2_outlined, title: t('no_products'))
              : ListView.builder(
                  padding: const EdgeInsets.all(Space.md),
                  itemCount: _products.length,
                  itemBuilder: (context, index) {
                    final p = _products[index];
                    final subtitle = [
                      if (p.category != null) p.category!,
                      if (p.barcode != null) p.barcode!,
                    ].join(' · ');
                    return Dismissible(
                      key: Key(p.id),
                      direction: DismissDirection.endToStart,
                      confirmDismiss: (_) => _confirmDelete(p),
                      onDismissed: (_) => _delete(p),
                      background: Container(
                        color: Theme.of(context).colorScheme.error,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: Space.md),
                        child: Icon(Icons.delete, color: Theme.of(context).colorScheme.onError),
                      ),
                      child: Card(
                        child: ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.inventory_2)),
                          title: Text(p.name),
                          subtitle: subtitle.isEmpty ? null : Text(subtitle),
                          trailing: Text(money(p.sellingPriceMinor)),
                          onTap: () => _details(p),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

/// Add or change a product. Prices accept Bangla or Latin digits.
class ProductForm extends StatefulWidget {
  const ProductForm({super.key, this.locale = AppLocale.bangla, this.product, this.existing = const []});

  final AppLocale locale;
  final Product? product;

  /// Other products, to refuse a barcode that is already in use.
  final List<Product> existing;

  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.product?.name ?? '');
  late final _price = TextEditingController(
    text: widget.product == null ? '' : minorToTaka(widget.product!.sellingPriceMinor),
  );
  late final _cost = TextEditingController(
    text: widget.product?.costPriceMinor == null ? '' : minorToTaka(widget.product!.costPriceMinor!),
  );
  late final _category = TextEditingController(text: widget.product?.category ?? '');
  late final _barcode = TextEditingController(text: widget.product?.barcode ?? '');

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _cost.dispose();
    _category.dispose();
    _barcode.dispose();
    super.dispose();
  }

  int? _parse(String text) {
    try {
      return takaToMinor(text);
    } on FormatException {
      return null;
    }
  }

  String? _priceError(String? value, {required bool required}) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return required ? t('product_price_required') : null;
    return _parse(text) == null ? t('pos_amount_invalid') : null;
  }

  String? _barcodeError(String? value) {
    final code = toLatinDigits((value ?? '').trim());
    if (code.isEmpty) return null;
    final taken = widget.existing.any((p) => p.barcode == code && p.id != widget.product?.id);
    return taken ? t('product_barcode_taken') : null;
  }

  void _save() {
    if (!(_form.currentState?.validate() ?? false)) return;
    String? optional(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final barcode = optional(_barcode);
    Navigator.pop(
      context,
      Product(
        id: widget.product?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        name: _name.text.trim(),
        sellingPriceMinor: _parse(_price.text.trim())!,
        costPriceMinor: _cost.text.trim().isEmpty ? null : _parse(_cost.text.trim()),
        category: optional(_category),
        barcode: barcode == null ? null : toLatinDigits(barcode),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: Space.lg,
        right: Space.lg,
        top: Space.lg,
        bottom: MediaQuery.viewInsetsOf(context).bottom + Space.lg,
      ),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.product == null ? t('new_product') : t('product_edit_title'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('product_name_field'),
                controller: _name,
                decoration: InputDecoration(labelText: t('product_name')),
                validator: (v) => (v ?? '').trim().isEmpty ? t('product_name_required') : null,
              ),
              const SizedBox(height: Space.sm),
              TextFormField(
                key: const Key('product_price_field'),
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: t('product_price')),
                validator: (v) => _priceError(v, required: true),
              ),
              const SizedBox(height: Space.sm),
              TextFormField(
                controller: _cost,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: t('product_cost')),
                validator: (v) => _priceError(v, required: false),
              ),
              const SizedBox(height: Space.sm),
              TextFormField(controller: _category, decoration: InputDecoration(labelText: t('product_category'))),
              const SizedBox(height: Space.sm),
              TextFormField(
                key: const Key('product_barcode_field'),
                controller: _barcode,
                decoration: InputDecoration(
                  labelText: t('product_barcode'),
                  helperText: t('product_barcode_hint'),
                  prefixIcon: const Icon(Icons.qr_code_scanner),
                ),
                validator: _barcodeError,
              ),
              const SizedBox(height: Space.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
                  const SizedBox(width: Space.sm),
                  FilledButton(key: const Key('product_save'), onPressed: _save, child: Text(t('save'))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Splits a typed list on commas (Bangla or Latin) and new lines.
List<String> splitList(String text) => [
      for (final part in text.split(RegExp(r'[,،\n]')))
        if (part.trim().isNotEmpty) part.trim(),
    ];

/// Every size and colour pair as a product name, such as "Shirt (M, Red)".
List<String> variantNames(String base, List<String> sizes, List<String> colours) {
  if (sizes.isEmpty && colours.isEmpty) return const [];
  if (sizes.isEmpty) return [for (final c in colours) '$base ($c)'];
  if (colours.isEmpty) return [for (final s in sizes) '$base ($s)'];
  return [for (final s in sizes) for (final c in colours) '$base ($s, $c)'];
}

class _VariantDialog extends StatefulWidget {
  const _VariantDialog({required this.locale, required this.base});

  final AppLocale locale;
  final String base;

  @override
  State<_VariantDialog> createState() => _VariantDialogState();
}

class _VariantDialogState extends State<_VariantDialog> {
  final _sizes = TextEditingController();
  final _colours = TextEditingController();

  String t(String key) => AppText.get(widget.locale, key);

  List<String> get _names => variantNames(widget.base, splitList(_sizes.text), splitList(_colours.text));

  @override
  void initState() {
    super.initState();
    _sizes.addListener(() => setState(() {}));
    _colours.addListener(() => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final names = _names;
    return AlertDialog(
      title: Text(t('variants_make')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('variants_hint'), style: Theme.of(context).textTheme.bodySmall),
          TextField(
            key: const Key('variant_sizes'),
            controller: _sizes,
            decoration: InputDecoration(labelText: t('variants_sizes'), hintText: t('variants_sizes_hint')),
          ),
          TextField(
            key: const Key('variant_colours'),
            controller: _colours,
            decoration: InputDecoration(labelText: t('variants_colours'), hintText: t('variants_colours_hint')),
          ),
          const SizedBox(height: Space.sm),
          if (names.isNotEmpty) ...[
            Text(t('variants_preview').replaceFirst('{count}', formatCount(names.length, widget.locale)),
                style: Theme.of(context).textTheme.labelLarge),
            for (final n in names.take(6)) Text(n, style: Theme.of(context).textTheme.bodySmall),
            if (names.length > 6) Text('…', style: Theme.of(context).textTheme.bodySmall),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
        FilledButton(
          key: const Key('variant_save'),
          onPressed: names.isEmpty || names.length > 60 ? null : () => Navigator.pop(context, names),
          child: Text(t('variants_create')),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/product.dart';
import '../../l10n/app_text.dart';
import '../common/document_kit.dart';
import '../common/ui_kit.dart';
import '../documents/barcode_labels.dart';

/// A shop's own code for a product with no printed barcode: 12 digits
/// starting with 2, the range kept for in-store codes.
String inStoreCode(Set<String> taken, int seed) {
  var n = seed % 100000000000;
  while (true) {
    final code = '2${n.toString().padLeft(11, '0')}';
    if (!taken.contains(code)) return code;
    n = (n + 1) % 100000000000;
  }
}

/// Picks how many price labels to print for each product, makes a code for
/// products that have none, and prints them on an A4 label sheet.
class BarcodeLabelScreen extends StatefulWidget {
  const BarcodeLabelScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<BarcodeLabelScreen> createState() => _BarcodeLabelScreenState();
}

class _BarcodeLabelScreenState extends State<BarcodeLabelScreen> {
  List<Product>? _products;
  final Map<String, int> _counts = {};

  String t(String key) => AppText.get(widget.locale, key);

  int get _total => _counts.values.fold(0, (s, v) => s + v);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final products = await widget.services.repository.getProducts();
    if (mounted) setState(() => _products = products);
  }

  Future<void> _makeCode(Product p) async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final taken = {for (final x in _products!) if (x.barcode != null) x.barcode!};
    final code = inStoreCode(taken, DateTime.now().microsecondsSinceEpoch ~/ 1000);
    final next = Product(
      id: p.id,
      name: p.name,
      sellingPriceMinor: p.sellingPriceMinor,
      costPriceMinor: p.costPriceMinor,
      category: p.category,
      barcode: code,
    );
    await widget.services.repository.saveProduct(next);
    await widget.services.changes.edited('product', p.id, label: p.name, before: {'product_barcode': ''}, after: {'product_barcode': code});
    await _load();
  }

  void _change(Product p, int delta) {
    final now = _counts[p.id] ?? 0;
    final room = LabelSheetPage.perSheet - _total;
    final next = (now + delta).clamp(0, now + (room > 0 ? room : 0));
    setState(() => _counts[p.id] = next);
  }

  Future<void> _print() async {
    final labels = [
      for (final p in _products!)
        for (var i = 0; i < (_counts[p.id] ?? 0); i++) p,
    ];
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: widget.services,
        locale: widget.locale,
        title: t('labels_title'),
        filename: 'price_labels',
        build: (doc) => LabelSheetPage(doc: doc, labels: labels),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final products = _products;
    return Scaffold(
      appBar: AppBar(title: Text(t('labels_title'))),
      bottomNavigationBar: products == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(Space.md),
                child: FilledButton.icon(
                  key: const Key('labels_print'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                  onPressed: _total == 0 ? null : _print,
                  icon: const Icon(Icons.print_outlined),
                  label: Text(t('labels_print').replaceFirst('{count}', formatCount(_total, widget.locale))),
                ),
              ),
            ),
      body: products == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(Space.md),
              children: [
                Text(t('labels_hint'), style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: Space.sm),
                if (products.isEmpty) EmptyState(icon: Icons.inventory_2_outlined, title: t('no_products')),
                for (final p in products)
                  Card(
                    child: ListTile(
                      key: Key('label_${p.id}'),
                      title: Text(p.name),
                      subtitle: Text(p.barcode == null ? t('labels_no_code') : p.barcode!),
                      trailing: p.barcode == null
                          ? TextButton(key: Key('label_make_code_${p.id}'), onPressed: () => _makeCode(p), child: Text(t('labels_make_code')))
                          : Row(mainAxisSize: MainAxisSize.min, children: [
                              IconButton(onPressed: () => _change(p, -1), icon: const Icon(Icons.remove_circle_outline)),
                              Text(formatCount(_counts[p.id] ?? 0, widget.locale)),
                              IconButton(key: Key('label_more_${p.id}'), onPressed: () => _change(p, 1), icon: const Icon(Icons.add_circle_outline)),
                            ]),
                    ),
                  ),
              ],
            ),
    );
  }
}

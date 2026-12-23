import 'package:flutter/material.dart';

import '../../domain/models/change_entry.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/clinical_records.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// The medicine store: what is in stock, what is running low, and every
/// unit received, dispensed, adjusted or written off.
class MedicineStoreScreen extends StatefulWidget {
  const MedicineStoreScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<MedicineStoreScreen> createState() => _MedicineStoreScreenState();
}

class _MedicineStoreScreenState extends State<MedicineStoreScreen> {
  List<Medicine> _medicines = const [];
  Map<String, int> _stock = const {};
  bool _loading = true;
  bool _failed = false;
  bool _lowOnly = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final medicines = await widget.services.clinical.getMedicines();
      final stock = await widget.services.clinical.getStock();
      if (!mounted) return;
      setState(() {
        _medicines = medicines;
        _stock = stock;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  bool _isLow(Medicine m) => (_stock[m.id] ?? 0) <= m.reorderLevel;

  Future<void> _add() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => MedicineFormScreen(services: widget.services, locale: widget.locale)),
    );
    if (saved == true) await _load();
  }

  Future<void> _open(Medicine medicine) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MedicineDetailScreen(services: widget.services, locale: widget.locale, medicine: medicine),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final low = _medicines.where(_isLow).length;
    final shown = _lowOnly ? _medicines.where(_isLow).toList() : _medicines;
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_failed) {
      body = LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load);
    } else if (_medicines.isEmpty) {
      body = EmptyState(icon: Icons.medication_outlined, title: t('medicines_empty'), message: t('medicines_empty_hint'));
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
        children: [
          if (low > 0)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: SwitchListTile(
                secondary: const Icon(Icons.warning_amber_outlined),
                title: Text(t('medicines_low_count').replaceFirst('{count}', formatCount(low, widget.locale))),
                subtitle: Text(t('medicines_low_only')),
                value: _lowOnly,
                onChanged: (value) => setState(() => _lowOnly = value),
              ),
            ),
          for (final m in shown)
            Card(
              child: ListTile(
                leading: Icon(_isLow(m) ? Icons.warning_amber_outlined : Icons.medication_outlined,
                    color: _isLow(m) ? Theme.of(context).colorScheme.error : null),
                title: Text(m.label),
                subtitle: Text('${t('medicine_form_${m.form.name}')} · ${formatMoney(m.unitPriceMinor, widget.locale)}'),
                trailing: Text(
                  t('in_stock_units').replaceFirst('{count}', formatCount(_stock[m.id] ?? 0, widget.locale)),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                onTap: () => _open(m),
              ),
            ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('medicine_store'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(t('medicine_add')),
      ),
      body: SafeArea(child: body),
    );
  }
}

class MedicineFormScreen extends StatefulWidget {
  const MedicineFormScreen({super.key, required this.services, this.locale = AppLocale.bangla, this.existing});

  final AppServices services;
  final AppLocale locale;
  final Medicine? existing;

  @override
  State<MedicineFormScreen> createState() => _MedicineFormScreenState();
}

class _MedicineFormScreenState extends State<MedicineFormScreen> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _strength = TextEditingController(text: widget.existing?.strength ?? '');
  late final _price = TextEditingController(
    text: widget.existing == null ? '' : minorToTaka(widget.existing!.unitPriceMinor),
  );
  late final _reorder = TextEditingController(text: '${widget.existing?.reorderLevel ?? 10}');
  late MedicineForm _form = widget.existing?.form ?? MedicineForm.tablet;
  String? _error;
  bool _saving = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    for (final c in [_name, _strength, _price, _reorder]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    int? price;
    try {
      price = takaToMinor(_price.text.trim());
    } on FormatException {
      price = null;
    }
    final reorder = int.tryParse(toLatinDigits(_reorder.text.trim()));
    if (_name.text.trim().isEmpty || price == null || price < 0 || reorder == null || reorder < 0) {
      setState(() => _error = t('medicine_invalid'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final medicine = Medicine(
        id: widget.existing?.id ?? newLocalId('med'),
        name: _name.text.trim(),
        strength: _strength.text.trim().isEmpty ? null : _strength.text.trim(),
        form: _form,
        unitPriceMinor: price,
        reorderLevel: reorder,
        active: widget.existing?.active ?? true,
      );
      await widget.services.clinical.saveMedicine(medicine);
      Map<String, String> fields(Medicine m) => snapshot({
            'medicine_name': m.name,
            'medicine_strength': m.strength,
            'medicine_unit_price': minorToTaka(m.unitPriceMinor),
            'medicine_reorder': '${m.reorderLevel}',
          });
      final old = widget.existing;
      if (old == null) {
        await widget.services.changes.added('medicine', medicine.id, label: medicine.name, fields: fields(medicine));
      } else {
        await widget.services.changes.edited('medicine', medicine.id, label: medicine.name, before: fields(old), after: fields(medicine));
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = t('save_failed');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration field(String key) => InputDecoration(labelText: t(key), border: const OutlineInputBorder());
    return Scaffold(
      appBar: AppBar(title: Text(t(widget.existing == null ? 'medicine_add' : 'medicine_edit'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            TextField(controller: _name, decoration: field('medicine_name')),
            const SizedBox(height: Space.md),
            TextField(controller: _strength, decoration: field('medicine_strength')),
            const SizedBox(height: Space.md),
            DropdownButtonFormField<MedicineForm>(
              initialValue: _form,
              decoration: field('medicine_form'),
              items: [
                for (final f in MedicineForm.values) DropdownMenuItem(value: f, child: Text(t('medicine_form_${f.name}'))),
              ],
              onChanged: (value) => setState(() => _form = value ?? _form),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: field('medicine_unit_price'),
            ),
            const SizedBox(height: Space.md),
            TextField(controller: _reorder, keyboardType: TextInputType.number, decoration: field('medicine_reorder')),
            if (_error != null) ...[
              const SizedBox(height: Space.sm),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: Space.lg),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _saving ? null : _save,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

class MedicineDetailScreen extends StatefulWidget {
  const MedicineDetailScreen({super.key, required this.services, required this.medicine, this.locale = AppLocale.bangla});

  final AppServices services;
  final Medicine medicine;
  final AppLocale locale;

  @override
  State<MedicineDetailScreen> createState() => _MedicineDetailScreenState();
}

class _MedicineDetailScreenState extends State<MedicineDetailScreen> {
  late Medicine _medicine = widget.medicine;
  List<StockMovement> _movements = const [];
  int _stock = 0;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final movements = await widget.services.clinical.getMovements(_medicine.id);
    final stock = await widget.services.clinical.getStock();
    if (!mounted) return;
    setState(() {
      _movements = movements;
      _stock = stock[_medicine.id] ?? 0;
    });
  }

  Future<void> _move(StockMovementKind kind) async {
    final entry = await showModalBottomSheet<(int, String?)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _MovementSheet(locale: widget.locale, kind: kind, stock: _stock),
    );
    if (entry == null) return;
    final quantity = kind == StockMovementKind.received ? entry.$1 : -entry.$1;
    await widget.services.clinical.addStockMovement(StockMovement(
      id: newLocalId('mv'),
      medicineId: _medicine.id,
      quantity: quantity,
      kind: kind,
      at: DateTime.now(),
      note: entry.$2,
    ));
    await _load();
  }

  Future<void> _edit() async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppText.get(widget.locale, 'staff_cannot_edit'))));
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => MedicineFormScreen(services: widget.services, locale: widget.locale, existing: _medicine),
      ),
    );
    if (saved != true) return;
    final updated = (await widget.services.clinical.getMedicines(includeInactive: true))
        .where((m) => m.id == _medicine.id)
        .firstOrNull;
    if (updated != null && mounted) setState(() => _medicine = updated);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_medicine.label),
        actions: [IconButton(tooltip: t('edit'), icon: const Icon(Icons.edit_outlined), onPressed: _edit)],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            StatTile(
              icon: Icons.inventory_2_outlined,
              label: t('in_stock'),
              value: formatCount(_stock, widget.locale),
              emphasis: _stock <= _medicine.reorderLevel,
            ),
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                FilledButton.icon(
                  onPressed: () => _move(StockMovementKind.received),
                  icon: const Icon(Icons.add_box_outlined),
                  label: Text(t('stock_receive')),
                ),
                OutlinedButton.icon(
                  onPressed: () => _move(StockMovementKind.adjusted),
                  icon: const Icon(Icons.tune),
                  label: Text(t('stock_adjust')),
                ),
                OutlinedButton.icon(
                  onPressed: () => _move(StockMovementKind.expired),
                  icon: const Icon(Icons.event_busy_outlined),
                  label: Text(t('stock_expired')),
                ),
              ],
            ),
            const SizedBox(height: Space.lg),
            Text(t('stock_history'), style: text.titleMedium),
            if (_movements.isEmpty)
              Padding(padding: const EdgeInsets.all(Space.md), child: Text(t('stock_history_empty')))
            else
              for (final m in _movements)
                ListTile(
                  dense: true,
                  leading: Icon(m.quantity > 0 ? Icons.arrow_downward : Icons.arrow_upward),
                  title: Text('${t('stock_kind_${m.kind.name}')} · ${formatCount(m.quantity.abs(), widget.locale)}'),
                  subtitle: Text([formatDate(m.at, widget.locale), if (m.note != null) m.note!].join(' · ')),
                ),
          ],
        ),
      ),
    );
  }
}

class _MovementSheet extends StatefulWidget {
  const _MovementSheet({required this.locale, required this.kind, required this.stock});

  final AppLocale locale;
  final StockMovementKind kind;
  final int stock;

  @override
  State<_MovementSheet> createState() => _MovementSheetState();
}

class _MovementSheetState extends State<_MovementSheet> {
  final _quantity = TextEditingController();
  final _note = TextEditingController();
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _quantity.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final quantity = int.tryParse(toLatinDigits(_quantity.text.trim()));
    if (quantity == null || quantity <= 0) {
      setState(() => _error = t('stock_quantity_invalid'));
      return;
    }
    if (widget.kind != StockMovementKind.received && quantity > widget.stock) {
      setState(() => _error = t('stock_more_than_available'));
      return;
    }
    if (widget.kind == StockMovementKind.adjusted && _note.text.trim().isEmpty) {
      setState(() => _error = t('stock_reason_required'));
      return;
    }
    Navigator.of(context).pop((quantity, _note.text.trim().isEmpty ? null : _note.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.lg + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('stock_kind_${widget.kind.name}'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: Space.md),
          TextField(
            controller: _quantity,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t('stock_quantity'), border: const OutlineInputBorder()),
          ),
          const SizedBox(height: Space.md),
          TextField(
            controller: _note,
            decoration: InputDecoration(
              labelText: t(widget.kind == StockMovementKind.received ? 'stock_note_supplier' : 'stock_note_reason'),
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

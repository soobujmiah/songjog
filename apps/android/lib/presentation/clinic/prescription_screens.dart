import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/clinical_records.dart';
import '../../domain/models/institution_records.dart';
import '../../l10n/app_text.dart';
import '../common/printable.dart';
import '../common/ui_kit.dart';

/// Prescriptions, newest first, for every patient or one.
class PrescriptionListScreen extends StatefulWidget {
  const PrescriptionListScreen({super.key, required this.services, this.locale = AppLocale.bangla, this.personId});

  final AppServices services;
  final AppLocale locale;
  final String? personId;

  @override
  State<PrescriptionListScreen> createState() => _PrescriptionListScreenState();
}

class _PrescriptionListScreenState extends State<PrescriptionListScreen> {
  List<Prescription> _items = const [];
  Map<String, String> _names = const {};
  bool _loading = true;
  bool _failed = false;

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
      final items = await widget.services.clinical.getPrescriptions(personId: widget.personId);
      final people = await widget.services.institution.getPeople(includeArchived: true);
      if (!mounted) return;
      setState(() {
        _items = items;
        _names = {for (final p in people) p.id: p.name};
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

  Future<void> _new() async {
    final created = await Navigator.of(context).push<Prescription>(
      MaterialPageRoute<Prescription>(
        builder: (_) => PrescriptionFormScreen(services: widget.services, locale: widget.locale, personId: widget.personId),
      ),
    );
    if (created == null) return;
    await _load();
    if (mounted) await _open(created);
  }

  Future<void> _open(Prescription prescription) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PrescriptionViewScreen(
          services: widget.services,
          locale: widget.locale,
          prescriptionId: prescription.id,
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_failed) {
      body = LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load);
    } else if (_items.isEmpty) {
      body = EmptyState(icon: Icons.receipt_long_outlined, title: t('prescriptions_empty'), message: t('prescriptions_empty_hint'));
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
        children: [
          for (final p in _items)
            Card(
              child: ListTile(
                leading: Icon(p.isDispensed ? Icons.task_alt : Icons.receipt_long_outlined),
                title: Text(_names[p.personId] ?? '—'),
                subtitle: Text([
                  formatDate(p.issuedAt, widget.locale),
                  if (p.diagnosis != null) p.diagnosis!,
                  t('rx_medicine_count').replaceFirst('{count}', formatCount(p.items.length, widget.locale)),
                  if (p.isDispensed) t('rx_dispensed'),
                ].join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(p),
              ),
            ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('prescriptions'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _new,
        icon: const Icon(Icons.add),
        label: Text(t('rx_new')),
      ),
      body: SafeArea(child: body),
    );
  }
}

class _ItemRow {
  _ItemRow()
      : name = TextEditingController(),
        dose = TextEditingController(text: '1+0+1'),
        days = TextEditingController(text: '5'),
        instruction = TextEditingController();

  final TextEditingController name;
  final TextEditingController dose;
  final TextEditingController days;
  final TextEditingController instruction;
  String? medicineId;

  void dispose() {
    name.dispose();
    dose.dispose();
    days.dispose();
    instruction.dispose();
  }
}

class PrescriptionFormScreen extends StatefulWidget {
  const PrescriptionFormScreen({super.key, required this.services, this.locale = AppLocale.bangla, this.personId});

  final AppServices services;
  final AppLocale locale;
  final String? personId;

  @override
  State<PrescriptionFormScreen> createState() => _PrescriptionFormScreenState();
}

class _PrescriptionFormScreenState extends State<PrescriptionFormScreen> {
  final _doctor = TextEditingController();
  final _complaints = TextEditingController();
  final _diagnosis = TextEditingController();
  final _advice = TextEditingController();
  final List<_ItemRow> _rows = [_ItemRow()];
  List<Person> _patients = const [];
  List<Medicine> _medicines = const [];
  String? _personId;
  DateTime? _followUp;
  String? _error;
  bool _saving = false;
  bool _loading = true;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final patients = await widget.services.institution.getPeople();
    final medicines = await widget.services.clinical.getMedicines();
    if (!mounted) return;
    setState(() {
      _patients = patients;
      _medicines = medicines;
      _personId = patients.any((p) => p.id == widget.personId)
          ? widget.personId
          : (patients.isEmpty ? null : patients.first.id);
      _loading = false;
    });
  }

  @override
  void dispose() {
    for (final c in [_doctor, _complaints, _diagnosis, _advice]) {
      c.dispose();
    }
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  String? _optional(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _pickFollowUp() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _followUp ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) setState(() => _followUp = picked);
  }

  Future<void> _save() async {
    if (_saving || _personId == null) return;
    final items = <PrescriptionItem>[];
    for (final row in _rows) {
      if (row.name.text.trim().isEmpty) continue;
      final days = int.tryParse(toLatinDigits(row.days.text.trim()));
      final dose = toLatinDigits(row.dose.text.trim());
      if (days == null || days <= 0 || dose.isEmpty) {
        setState(() => _error = t('rx_item_invalid').replaceFirst('{name}', row.name.text.trim()));
        return;
      }
      final linked = _medicines.where((m) => m.id == row.medicineId && m.label == row.name.text.trim()).firstOrNull;
      items.add(PrescriptionItem(
        medicineName: row.name.text.trim(),
        medicineId: linked?.id,
        dose: dose,
        days: days,
        instruction: _optional(row.instruction),
      ));
    }
    if (items.isEmpty) {
      setState(() => _error = t('rx_needs_medicine'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final prescription = Prescription(
      id: newLocalId('rx'),
      personId: _personId!,
      issuedAt: DateTime.now(),
      items: items,
      doctor: _optional(_doctor),
      complaints: _optional(_complaints),
      diagnosis: _optional(_diagnosis),
      advice: _optional(_advice),
      followUpOn: _followUp,
    );
    try {
      await widget.services.clinical.savePrescription(prescription);
      if (mounted) Navigator.of(context).pop(prescription);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = t('save_failed');
        });
      }
    }
  }

  Widget _itemEditor(int index) {
    final row = _rows[index];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.sm),
        child: Column(
          children: [
            Autocomplete<Medicine>(
              optionsBuilder: (value) {
                final q = value.text.trim().toLowerCase();
                if (q.isEmpty) return const Iterable<Medicine>.empty();
                return _medicines.where((m) => m.label.toLowerCase().contains(q));
              },
              displayStringForOption: (m) => m.label,
              onSelected: (m) {
                row.name.text = m.label;
                row.medicineId = m.id;
              },
              fieldViewBuilder: (context, controller, focusNode, onSubmit) {
                return TextField(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: (value) {
                    row.name.text = value;
                    row.medicineId = null;
                  },
                  decoration: InputDecoration(
                    labelText: t('rx_medicine'),
                    border: const OutlineInputBorder(),
                    suffixIcon: _rows.length == 1
                        ? null
                        : IconButton(
                            tooltip: t('rx_remove_medicine'),
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => _rows.removeAt(index).dispose()),
                          ),
                  ),
                );
              },
            ),
            const SizedBox(height: Space.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: row.dose,
                    decoration: InputDecoration(labelText: t('rx_dose'), helperText: '1+0+1', border: const OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: TextField(
                    controller: row.days,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: t('rx_days'), border: const OutlineInputBorder()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            TextField(
              controller: row.instruction,
              decoration: InputDecoration(
                labelText: t('rx_instruction'),
                hintText: t('rx_instruction_hint'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration field(String key) => InputDecoration(labelText: t(key), border: const OutlineInputBorder());
    return Scaffold(
      appBar: AppBar(title: Text(t('rx_new'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _patients.isEmpty
                ? EmptyState(icon: Icons.person_off_outlined, title: t('rx_needs_patient'))
                : ListView(
                    padding: const EdgeInsets.all(Space.md),
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _personId,
                        decoration: field('rx_patient'),
                        items: [for (final p in _patients) DropdownMenuItem(value: p.id, child: Text(p.name))],
                        onChanged: (value) => setState(() => _personId = value),
                      ),
                      const SizedBox(height: Space.md),
                      TextField(controller: _doctor, decoration: field('rx_doctor')),
                      const SizedBox(height: Space.md),
                      TextField(controller: _complaints, maxLines: 2, decoration: field('rx_complaints')),
                      const SizedBox(height: Space.md),
                      TextField(controller: _diagnosis, decoration: field('rx_diagnosis')),
                      const SizedBox(height: Space.lg),
                      Text(t('rx_medicines'), style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: Space.sm),
                      for (var i = 0; i < _rows.length; i++) _itemEditor(i),
                      TextButton.icon(
                        onPressed: () => setState(() => _rows.add(_ItemRow())),
                        icon: const Icon(Icons.add),
                        label: Text(t('rx_add_medicine')),
                      ),
                      const SizedBox(height: Space.md),
                      TextField(controller: _advice, maxLines: 3, decoration: field('rx_advice')),
                      const SizedBox(height: Space.md),
                      OutlinedButton.icon(
                        onPressed: _pickFollowUp,
                        icon: const Icon(Icons.event_repeat),
                        label: Text(_followUp == null
                            ? t('rx_follow_up_pick')
                            : '${t('rx_follow_up')}: ${formatDate(_followUp!, widget.locale)}'),
                      ),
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

/// One prescription: read, print or share it, and hand over the medicines
/// held in this store, which bills the patient.
class PrescriptionViewScreen extends StatefulWidget {
  const PrescriptionViewScreen({
    super.key,
    required this.services,
    required this.prescriptionId,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final String prescriptionId;
  final AppLocale locale;

  @override
  State<PrescriptionViewScreen> createState() => _PrescriptionViewScreenState();
}

class _PrescriptionViewScreenState extends State<PrescriptionViewScreen> {
  Prescription? _prescription;
  Person? _patient;
  Map<String, Medicine> _medicines = const {};
  Map<String, int> _stock = const {};
  bool _busy = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final clinical = widget.services.clinical;
    final prescription = await clinical.getPrescription(widget.prescriptionId);
    final medicines = await clinical.getMedicines(includeInactive: true);
    final stock = await clinical.getStock();
    final patient = prescription == null ? null : await widget.services.institution.getPerson(prescription.personId);
    if (!mounted) return;
    setState(() {
      _prescription = prescription;
      _patient = patient;
      _medicines = {for (final m in medicines) m.id: m};
      _stock = stock;
    });
  }

  List<DispenseLine> get _lines {
    final p = _prescription;
    if (p == null) return const [];
    return [
      for (final item in p.items)
        if (item.medicineId != null && _medicines[item.medicineId] != null && (item.courseQuantity ?? 0) > 0)
          DispenseLine(medicine: _medicines[item.medicineId]!, quantity: item.courseQuantity!),
    ];
  }

  Future<void> _dispense() async {
    final lines = _lines;
    final p = _prescription;
    if (p == null || lines.isEmpty || _busy) return;
    final total = lines.fold<int>(0, (sum, l) => sum + l.amountMinor);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('rx_dispense_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final l in lines)
              Text('${l.medicine.label} × ${formatCount(l.quantity, widget.locale)} = ${formatMoney(l.amountMinor, widget.locale)}'),
            const SizedBox(height: Space.sm),
            Text('${t('rx_bill_total')}: ${formatMoney(total, widget.locale)}',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: Space.xs),
            Text(t('rx_dispense_note')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(t('rx_dispense'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    final now = DateTime.now();
    try {
      await widget.services.clinical.dispense(
        prescriptionId: p.id,
        lines: lines,
        at: now,
        movementId: (_) => newLocalId('mv'),
        charge: total == 0
            ? null
            : Charge(
                id: newLocalId('chg'),
                personId: p.personId,
                amountMinor: total,
                purpose: t('rx_bill_purpose'),
                createdAt: now,
              ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('rx_dispensed_done'))));
      await _load();
    } on InsufficientStockException catch (e) {
      if (!mounted) return;
      final name = _medicines[e.medicineId]?.label ?? '';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(t('rx_stock_short')
            .replaceFirst('{name}', name)
            .replaceFirst('{available}', formatCount(e.available, widget.locale))),
      ));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _itemLine(PrescriptionItem item) => [
        item.dose,
        t('rx_for_days').replaceFirst('{days}', formatCount(item.days, widget.locale)),
        if (item.instruction != null) item.instruction!,
      ].join(' · ');

  Future<void> _share() async {
    final p = _prescription;
    if (p == null) return;
    final profile = await widget.services.repository.getProfile();
    String row(String label, String? value) =>
        value == null ? '' : '<p><strong>${htmlEscape(label)}:</strong> ${htmlEscape(value)}</p>';
    final items = StringBuffer();
    for (final item in p.items) {
      items.write('<tr><td>${htmlEscape(item.medicineName)}</td><td>${htmlEscape(_itemLine(item))}</td></tr>');
    }
    final body = '''
<p class="meta"><span>${htmlEscape(t('rx_patient'))}: <strong>${htmlEscape(_patient?.name ?? '')}</strong></span><span>${htmlEscape(formatDate(p.issuedAt, widget.locale))}</span></p>
${row(t('rx_doctor'), p.doctor)}${row(t('rx_complaints'), p.complaints)}${row(t('rx_diagnosis'), p.diagnosis)}
<table><thead><tr><th>${htmlEscape(t('rx_medicine'))}</th><th>${htmlEscape(t('rx_dose'))}</th></tr></thead><tbody>$items</tbody></table>
${row(t('rx_advice'), p.advice)}${row(t('rx_follow_up'), p.followUpOn == null ? null : formatDate(p.followUpOn!, widget.locale))}
<div class="sign"><span>${htmlEscape(t('rx_doctor_signature'))}</span></div>
''';
    final shared = await sharePrintable(
      widget.services,
      filename: 'prescription_${p.issuedAt.millisecondsSinceEpoch}.html',
      title: t('prescription'),
      html: printablePage(
        title: '${t('prescription')} ${_patient?.name ?? ''}',
        heading: profile?.name ?? '',
        bodyHtml: body,
        lang: widget.locale == AppLocale.bangla ? 'bn' : 'en',
      ),
    );
    if (mounted) reportShare(context, shared, failure: t('share_failed'));
  }

  @override
  Widget build(BuildContext context) {
    final p = _prescription;
    final text = Theme.of(context).textTheme;
    final lines = _lines;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('prescription')),
        actions: [
          if (p != null) IconButton(tooltip: t('share_print'), icon: const Icon(Icons.ios_share), onPressed: _share),
        ],
      ),
      body: SafeArea(
        child: p == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  Text(_patient?.name ?? '—', style: text.titleLarge),
                  Text([formatDate(p.issuedAt, widget.locale), if (p.doctor != null) p.doctor!].join(' · '),
                      style: text.bodySmall),
                  if (p.complaints != null) ...[const SizedBox(height: Space.sm), Text('${t('rx_complaints')}: ${p.complaints}')],
                  if (p.diagnosis != null) Text('${t('rx_diagnosis')}: ${p.diagnosis}'),
                  const SizedBox(height: Space.md),
                  for (final item in p.items)
                    Card(
                      child: ListTile(
                        leading: Icon(item.medicineId == null ? Icons.medication_liquid_outlined : Icons.medication_outlined),
                        title: Text(item.medicineName),
                        subtitle: Text(_itemLine(item)),
                        trailing: item.medicineId == null
                            ? null
                            : Text(t('in_stock_units')
                                .replaceFirst('{count}', formatCount(_stock[item.medicineId] ?? 0, widget.locale))),
                      ),
                    ),
                  if (p.advice != null) ...[const SizedBox(height: Space.sm), Text('${t('rx_advice')}: ${p.advice}')],
                  if (p.followUpOn != null) Text('${t('rx_follow_up')}: ${formatDate(p.followUpOn!, widget.locale)}'),
                  const SizedBox(height: Space.lg),
                  if (p.isDispensed)
                    ListTile(
                      leading: const Icon(Icons.task_alt),
                      title: Text(t('rx_dispensed')),
                      subtitle: Text(formatDate(p.dispensedAt!, widget.locale)),
                    )
                  else if (lines.isNotEmpty)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                      onPressed: _busy ? null : _dispense,
                      icon: const Icon(Icons.local_pharmacy_outlined),
                      label: Text(t('rx_dispense')),
                    )
                  else
                    Text(t('rx_nothing_to_dispense'), style: text.bodySmall),
                ],
              ),
      ),
    );
  }
}

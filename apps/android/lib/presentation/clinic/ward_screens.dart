import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/app_theme.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/change_entry.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/models/ward.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/document_kit.dart';
import '../common/ui_kit.dart';
import '../documents/statement_documents.dart';
import '../institution/person_detail_screen.dart';

String _newId(String prefix) => '$prefix-${DateTime.now().microsecondsSinceEpoch}';

/// Picks one patient from a searchable list.
Future<Person?> pickPatient(BuildContext context, AppServices services, AppLocale locale) async {
  final people = await services.institution.getPeople();
  if (!context.mounted) return null;
  return showModalBottomSheet<Person>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _PatientPicker(people: people, locale: locale),
  );
}

class _PatientPicker extends StatefulWidget {
  const _PatientPicker({required this.people, required this.locale});

  final List<Person> people;
  final AppLocale locale;

  @override
  State<_PatientPicker> createState() => _PatientPickerState();
}

class _PatientPickerState extends State<_PatientPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final list = widget.people
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q) || (p.phone ?? '').contains(q) || (p.identifier ?? '').contains(q))
        .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(Space.md),
              child: TextField(
                key: const Key('patient_search'),
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  labelText: AppText.get(widget.locale, 'ward_pick_patient'),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(child: Text(AppText.get(widget.locale, 'ward_no_patient')))
                  : ListView(children: [
                      for (final p in list)
                        ListTile(
                          key: Key('patient_${p.id}'),
                          title: Text(p.name),
                          subtitle: Text([if (p.identifier != null) p.identifier!, if (p.phone != null) p.phone!].join(' · ')),
                          onTap: () => Navigator.pop(context, p),
                        ),
                    ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The bed map: every bed by ward, free or taken, with admit and discharge.
class BedBoardScreen extends StatefulWidget {
  const BedBoardScreen({super.key, required this.services, required this.workspace, this.locale = AppLocale.bangla, this.clock});

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;
  final DateTime Function()? clock;

  @override
  State<BedBoardScreen> createState() => _BedBoardScreenState();
}

class _BedBoardScreenState extends State<BedBoardScreen> {
  WardBook? _book;
  Map<String, String> _names = const {};

  String t(String key) => AppText.get(widget.locale, key);
  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final book = await widget.services.ward();
    final people = await widget.services.institution.getPeople(includeArchived: true);
    if (!mounted) return;
    setState(() {
      _book = book;
      _names = {for (final p in people) p.id: p.name};
    });
  }

  bool _guard() {
    if (widget.services.session.canEdit) return true;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
    return false;
  }

  Map<String, String> _bedFields(Bed b) => {
        'ward_bed_label': b.label,
        'ward_name': b.ward,
        'ward_bed_kind': t('ward_kind_${b.kind.name}'),
        'ward_daily_rent': formatMoney(b.dailyMinor, widget.locale),
      };

  Future<void> _editBed([Bed? bed]) async {
    if (!_guard()) return;
    final saved = await showDialog<Bed>(
      context: context,
      builder: (_) => _BedDialog(locale: widget.locale, existing: bed, wards: _book?.wards ?? const []),
    );
    if (saved == null) return;
    final book = await widget.services.ward();
    await widget.services.saveWard(book.withBed(saved));
    if (bed == null) {
      await widget.services.changes.added('bed', saved.id, label: saved.label, fields: _bedFields(saved));
    } else {
      await widget.services.changes.edited('bed', saved.id, label: saved.label, before: _bedFields(bed), after: _bedFields(saved));
    }
    await _load();
  }

  Future<void> _admit(Bed bed) async {
    final person = await pickPatient(context, widget.services, widget.locale);
    if (person == null || !mounted) return;
    final book = await widget.services.ward();
    if (book.occupant(bed.id) != null) return;
    if (book.admissions.any((a) => a.open && a.personId == person.id)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('ward_already_admitted'))));
      return;
    }
    final admission = Admission(
      id: _newId('adm'),
      bedId: bed.id,
      personId: person.id,
      admittedAt: _now(),
      dailyMinor: bed.dailyMinor,
    );
    await widget.services.saveWard(book.withAdmission(admission));
    await widget.services.changes.added('admission', admission.id,
        label: '${person.name} · ${bed.label}', fields: {'ward_bed_label': bed.label, 'person_name': person.name});
    await _load();
  }

  Future<void> _discharge(Bed bed, Admission a) async {
    final now = _now();
    final days = stayDays(a.admittedAt, now);
    final amount = days * a.dailyMinor;
    final name = _names[a.personId] ?? '';
    final diagnosis = TextEditingController();
    final advice = TextEditingController();
    var summary = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setInner) => AlertDialog(
          title: Text(t('ward_discharge_title').replaceFirst('{name}', name)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('ward_discharge_message')
                  .replaceFirst('{days}', formatCount(days, widget.locale))
                  .replaceFirst('{rate}', formatMoney(a.dailyMinor, widget.locale))
                  .replaceFirst('{total}', formatMoney(amount, widget.locale))),
              CheckboxListTile(
                key: const Key('ward_summary_toggle'),
                contentPadding: EdgeInsets.zero,
                value: summary,
                title: Text(t('discharge_summary_make')),
                onChanged: (v) => setInner(() => summary = v ?? false),
              ),
              if (summary) ...[
                TextField(
                  key: const Key('ward_summary_diagnosis'),
                  controller: diagnosis,
                  maxLines: 2,
                  decoration: InputDecoration(labelText: t('discharge_diagnosis')),
                ),
                TextField(
                  key: const Key('ward_summary_advice'),
                  controller: advice,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: t('discharge_advice'), hintText: t('discharge_advice_hint')),
                ),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
            FilledButton(key: const Key('ward_discharge_yes'), onPressed: () => Navigator.pop(ctx, true), child: Text(t('ward_discharge'))),
          ],
        ),
      ),
    );
    final diagnosisText = diagnosis.text.trim();
    final adviceText = advice.text.trim();
    diagnosis.dispose();
    advice.dispose();
    if (ok != true) return;
    final book = await widget.services.ward();
    final current = book.admissions.where((x) => x.id == a.id && x.open).firstOrNull;
    if (current == null) return;
    if (amount > 0) {
      await widget.services.institution.addCharge(Charge(
        id: 'bed-${a.id}',
        personId: a.personId,
        amountMinor: amount,
        purpose: t('ward_charge_purpose')
            .replaceFirst('{bed}', bed.label)
            .replaceFirst('{days}', formatCount(days, widget.locale)),
        createdAt: now,
      ));
    }
    await widget.services.saveWard(book.withAdmission(Admission(
      id: a.id,
      bedId: a.bedId,
      personId: a.personId,
      admittedAt: a.admittedAt,
      dailyMinor: a.dailyMinor,
      dischargedAt: now,
      note: a.note,
      chargedMinor: amount,
    )));
    await widget.services.changes.action('admission', a.id, ChangeAction.archived,
        label: '$name · ${bed.label}', fields: {'ward_charged': formatMoney(amount, widget.locale)});
    await _load();
    if (!mounted) return;
    if (summary) {
      final person = await widget.services.institution.getPerson(a.personId);
      if (!mounted) return;
      await Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => PrintableScreen(
          services: widget.services,
          locale: widget.locale,
          title: t('discharge_summary'),
          filename: 'discharge_${safeFilename(a.id)}',
          build: (doc) => StatementPage(
            doc: doc,
            title: t('discharge_summary'),
            facts: [
              (t('discharge_patient'), name),
              if (person?.identifier != null) (t('identifier_patient'), person!.identifier!),
              if (person?.phone != null) (t('phone'), person!.phone!),
              (t('discharge_bed'), '${bed.ward} · ${bed.label}'),
              (t('discharge_admitted'), '${formatDate(a.admittedAt, widget.locale)}, ${formatTime(a.admittedAt, widget.locale)}'),
              (t('discharge_released'), '${formatDate(now, widget.locale)}, ${formatTime(now, widget.locale)}'),
              (t('discharge_days'), formatCount(days, widget.locale)),
            ],
            headers: [t('discharge_item'), t('discharge_rate'), t('receipt_amount')],
            numeric: const {1, 2},
            flex: const [5, 3, 3],
            rows: [
              [
                t('ward_charge_purpose').replaceFirst('{bed}', bed.label).replaceFirst('{days}', formatCount(days, widget.locale)),
                formatMoney(a.dailyMinor, widget.locale),
                formatMoney(amount, widget.locale),
              ],
            ],
            total: (t('discharge_bed_total'), formatMoney(amount, widget.locale)),
            sections: [
              if (diagnosisText.isNotEmpty) (t('discharge_diagnosis'), diagnosisText),
              if (adviceText.isNotEmpty) (t('discharge_advice'), adviceText),
            ],
            signatures: const ['rx_doctor_signature', 'receipt_received_by'],
          ),
        ),
      ));
      if (!mounted) return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t('ward_discharged').replaceFirst('{total}', formatMoney(amount, widget.locale))),
      action: SnackBarAction(
        label: t('ward_collect'),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => PersonDetailScreen(
            services: widget.services,
            workspace: widget.workspace,
            personId: a.personId,
            locale: widget.locale,
            startWithCollection: true,
          ),
        )),
      ),
    ));
  }

  /// Moves a patient to a free bed. The days in the old bed are charged at
  /// its rent; the new bed's rent runs from now.
  Future<void> _move(Bed from, Admission a) async {
    final book = _book!;
    final free = book.beds.where((b) => b.active && b.id != from.id && book.occupant(b.id) == null).toList();
    if (free.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('ward_no_free_bed'))));
      return;
    }
    final to = await showDialog<Bed>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(t('ward_move_to')),
        children: [
          for (final b in free)
            SimpleDialogOption(
              key: Key('ward_move_to_${b.id}'),
              onPressed: () => Navigator.pop(ctx, b),
              child: Text('${b.ward.isEmpty ? '' : '${b.ward} · '}${b.label} · ${formatMoney(b.dailyMinor, widget.locale)}'),
            ),
        ],
      ),
    );
    if (to == null) return;
    final now = _now();
    final days = stayDays(a.admittedAt, now);
    final amount = days * a.dailyMinor;
    final current = await widget.services.ward();
    if (current.admissions.where((x) => x.id == a.id && x.open).isEmpty || current.occupant(to.id) != null) return;
    if (amount > 0) {
      await widget.services.institution.addCharge(Charge(
        id: 'bed-${a.id}',
        personId: a.personId,
        amountMinor: amount,
        purpose: t('ward_charge_purpose').replaceFirst('{bed}', from.label).replaceFirst('{days}', formatCount(days, widget.locale)),
        createdAt: now,
      ));
    }
    final moved = Admission(id: _newId('adm'), bedId: to.id, personId: a.personId, admittedAt: now, dailyMinor: to.dailyMinor, note: a.note);
    await widget.services.saveWard(current
        .withAdmission(Admission(
          id: a.id,
          bedId: a.bedId,
          personId: a.personId,
          admittedAt: a.admittedAt,
          dailyMinor: a.dailyMinor,
          dischargedAt: now,
          note: a.note,
          chargedMinor: amount,
        ))
        .withAdmission(moved));
    await widget.services.changes.edited('admission', moved.id,
        label: _names[a.personId] ?? '', before: {'ward_bed_label': from.label}, after: {'ward_bed_label': to.label});
    await _load();
  }

  Future<void> _tap(Bed bed) async {
    final a = _book?.occupant(bed.id);
    if (a == null) {
      await _admit(bed);
      return;
    }
    final now = _now();
    final days = stayDays(a.admittedAt, now);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(_names[a.personId] ?? ''),
            subtitle: Text(t('ward_since')
                .replaceFirst('{date}', '${formatDate(a.admittedAt, widget.locale)} ${formatTime(a.admittedAt, widget.locale)}')
                .replaceFirst('{days}', formatCount(days, widget.locale))
                .replaceFirst('{total}', formatMoney(days * a.dailyMinor, widget.locale))),
          ),
          ListTile(
            leading: const Icon(Icons.folder_shared_outlined),
            title: Text(t('ward_open_patient')),
            onTap: () => Navigator.pop(ctx, 'open'),
          ),
          ListTile(
            key: const Key('ward_move'),
            leading: const Icon(Icons.swap_horiz),
            title: Text(t('ward_move')),
            onTap: () => Navigator.pop(ctx, 'move'),
          ),
          ListTile(
            key: const Key('ward_discharge'),
            leading: const Icon(Icons.logout),
            title: Text(t('ward_discharge')),
            onTap: () => Navigator.pop(ctx, 'discharge'),
          ),
        ]),
      ),
    );
    if (!mounted) return;
    if (choice == 'discharge') {
      await _discharge(bed, a);
    } else if (choice == 'move') {
      await _move(bed, a);
    } else if (choice == 'open') {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PersonDetailScreen(services: widget.services, workspace: widget.workspace, personId: a.personId, locale: widget.locale),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final colors = Theme.of(context).colorScheme;
    final status = StatusColors.of(context);
    final now = _now();
    return Scaffold(
      appBar: AppBar(title: Text(t('module_beds'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('ward_add_bed'),
        onPressed: () => _editBed(),
        icon: const Icon(Icons.add),
        label: Text(t('ward_add_bed')),
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
                children: [
                  ResponsiveGrid(minTileWidth: 140, children: [
                    StatTile(icon: Icons.bed_outlined, label: t('ward_total_beds'), value: formatCount(book.activeBeds, widget.locale)),
                    StatTile(icon: Icons.hotel, label: t('ward_occupied'), value: formatCount(book.occupied, widget.locale)),
                    StatTile(
                      icon: Icons.check_circle_outline,
                      label: t('ward_free'),
                      value: formatCount(book.activeBeds - book.occupied, widget.locale),
                    ),
                  ]),
                  if (book.activeBeds == 0)
                    EmptyState(icon: Icons.bed_outlined, title: t('ward_empty'), message: t('ward_empty_hint')),
                  for (final ward in book.wards) ...[
                    SectionHeading(ward.isEmpty ? t('ward_general') : ward),
                    Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
                      for (final bed in book.beds.where((b) => b.active && b.ward == ward))
                        Builder(builder: (context) {
                          final a = book.occupant(bed.id);
                          final taken = a != null;
                          return SizedBox(
                            width: 112,
                            height: 104,
                            child: Material(
                              color: taken ? colors.errorContainer : colors.primaryContainer.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                key: Key('bed_${bed.id}'),
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _tap(bed),
                                onLongPress: () => _editBed(bed),
                                child: Padding(
                                  padding: const EdgeInsets.all(Space.sm),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: [
                                      Icon(bed.kind == BedKind.icu ? Icons.monitor_heart_outlined : Icons.bed_outlined, size: 16),
                                      const SizedBox(width: 3),
                                      Expanded(child: Text(bed.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall)),
                                    ]),
                                    const Spacer(),
                                    Text(
                                      taken ? (_names[a.personId] ?? '') : t('ward_free_bed'),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: taken ? null : status.positive),
                                    ),
                                    Text(
                                      taken
                                          ? t('ward_days').replaceFirst('{count}', formatCount(stayDays(a.admittedAt, now), widget.locale))
                                          : formatMoney(bed.dailyMinor, widget.locale),
                                      style: Theme.of(context).textTheme.labelSmall,
                                    ),
                                  ]),
                                ),
                              ),
                            ),
                          );
                        }),
                    ]),
                  ],
                  if (book.activeBeds > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.md),
                      child: Text(t('ward_hint'), style: Theme.of(context).textTheme.bodySmall),
                    ),
                ],
              ),
            ),
    );
  }
}

class _BedDialog extends StatefulWidget {
  const _BedDialog({required this.locale, required this.wards, this.existing});

  final AppLocale locale;
  final List<String> wards;
  final Bed? existing;

  @override
  State<_BedDialog> createState() => _BedDialogState();
}

class _BedDialogState extends State<_BedDialog> {
  late final _label = TextEditingController(text: widget.existing?.label ?? '');
  late final _ward = TextEditingController(text: widget.existing?.ward ?? (widget.wards.isEmpty ? '' : widget.wards.first));
  late final _rent = TextEditingController(text: widget.existing == null ? '' : minorToTaka(widget.existing!.dailyMinor));
  late BedKind _kind = widget.existing?.kind ?? BedKind.general;
  late bool _active = widget.existing?.active ?? true;
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _label.dispose();
    _ward.dispose();
    _rent.dispose();
    super.dispose();
  }

  void _save() {
    int? rent;
    try {
      rent = takaToMinor(_rent.text.trim().isEmpty ? '0' : _rent.text.trim());
    } on FormatException {
      rent = null;
    }
    if (_label.text.trim().isEmpty || rent == null || rent < 0) {
      setState(() => _error = t('ward_bed_invalid'));
      return;
    }
    final old = widget.existing;
    Navigator.pop(
      context,
      old == null
          ? Bed(id: _newId('bed'), label: _label.text.trim(), ward: _ward.text.trim(), dailyMinor: rent, kind: _kind)
          : old.copyWith(label: _label.text.trim(), ward: _ward.text.trim(), dailyMinor: rent, kind: _kind, active: _active),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.existing == null ? t('ward_add_bed') : t('edit_details')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(key: const Key('ward_bed_label'), controller: _label, decoration: InputDecoration(labelText: t('ward_bed_label'), hintText: t('ward_bed_label_hint'))),
            TextField(key: const Key('ward_bed_ward'), controller: _ward, decoration: InputDecoration(labelText: t('ward_name'), hintText: t('ward_name_hint'))),
            TextField(
              key: const Key('ward_bed_rent'),
              controller: _rent,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: t('ward_daily_rent')),
            ),
            const SizedBox(height: Space.sm),
            DropdownButtonFormField<BedKind>(
              initialValue: _kind,
              decoration: InputDecoration(labelText: t('ward_bed_kind')),
              items: [for (final k in BedKind.values) DropdownMenuItem(value: k, child: Text(t('ward_kind_${k.name}')))],
              onChanged: (v) => setState(() => _kind = v ?? _kind),
            ),
            if (widget.existing != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                title: Text(t('ward_bed_in_use')),
                onChanged: (v) => setState(() => _active = v),
              ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(key: const Key('ward_bed_save'), onPressed: _save, child: Text(t('save'))),
        ],
      );
}

/// Ambulance trips; each fee is charged to the patient.
class AmbulanceScreen extends StatefulWidget {
  const AmbulanceScreen({super.key, required this.services, required this.workspace, this.locale = AppLocale.bangla});

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;

  @override
  State<AmbulanceScreen> createState() => _AmbulanceScreenState();
}

class _AmbulanceScreenState extends State<AmbulanceScreen> {
  WardBook? _book;
  Map<String, String> _names = const {};

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final book = await widget.services.ward();
    final people = await widget.services.institution.getPeople(includeArchived: true);
    if (!mounted) return;
    setState(() {
      _book = book;
      _names = {for (final p in people) p.id: p.name};
    });
  }

  Future<void> _add() async {
    final person = await pickPatient(context, widget.services, widget.locale);
    if (person == null || !mounted) return;
    final trip = await Navigator.of(context).push<AmbulanceTrip>(MaterialPageRoute<AmbulanceTrip>(
      builder: (_) => _TripForm(locale: widget.locale, person: person),
    ));
    if (trip == null) return;
    final book = await widget.services.ward();
    await widget.services.saveWard(book.withTrip(trip));
    if (trip.feeMinor > 0) {
      await widget.services.institution.addCharge(Charge(
        id: 'amb-${trip.id}',
        personId: person.id,
        amountMinor: trip.feeMinor,
        purpose: t('ambulance_charge_purpose').replaceFirst('{from}', trip.from).replaceFirst('{to}', trip.to),
        createdAt: trip.at,
      ));
    }
    await widget.services.changes.added('ambulance', trip.id, label: person.name, fields: {
      'ambulance_from': trip.from,
      'ambulance_to': trip.to,
      'ambulance_fee': formatMoney(trip.feeMinor, widget.locale),
      'ambulance_vehicle': trip.vehicle ?? '',
      'ambulance_driver': trip.driver ?? '',
    });
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t('ambulance_saved')),
      action: SnackBarAction(
        label: t('ward_collect'),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => PersonDetailScreen(
            services: widget.services,
            workspace: widget.workspace,
            personId: person.id,
            locale: widget.locale,
            startWithCollection: true,
          ),
        )),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final trips = book == null ? const <AmbulanceTrip>[] : ([...book.trips]..sort((a, b) => b.at.compareTo(a.at)));
    final thisMonth = trips.where((x) => !x.at.isBefore(month));
    return Scaffold(
      appBar: AppBar(title: Text(t('module_ambulance'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('ambulance_add'),
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(t('ambulance_new')),
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
                children: [
                  ResponsiveGrid(minTileWidth: 140, children: [
                    StatTile(icon: Icons.airport_shuttle_outlined, label: t('ambulance_trips_month'), value: formatCount(thisMonth.length, widget.locale)),
                    StatTile(
                      icon: Icons.payments_outlined,
                      label: t('ambulance_fees_month'),
                      value: formatMoney(thisMonth.fold<int>(0, (s, x) => s + x.feeMinor), widget.locale),
                    ),
                  ]),
                  if (trips.isEmpty) EmptyState(icon: Icons.airport_shuttle_outlined, title: t('ambulance_empty')),
                  for (final trip in trips)
                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.airport_shuttle_outlined)),
                        title: Text(t('ambulance_route').replaceFirst('{from}', trip.from).replaceFirst('{to}', trip.to)),
                        subtitle: Text([
                          _names[trip.personId] ?? '',
                          '${formatDate(trip.at, widget.locale)} ${formatTime(trip.at, widget.locale)}',
                          if (trip.vehicle != null) trip.vehicle!,
                        ].join(' · ')),
                        trailing: Text(formatMoney(trip.feeMinor, widget.locale)),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _TripForm extends StatefulWidget {
  const _TripForm({required this.locale, required this.person});

  final AppLocale locale;
  final Person person;

  @override
  State<_TripForm> createState() => _TripFormState();
}

class _TripFormState extends State<_TripForm> {
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _fee = TextEditingController();
  final _vehicle = TextEditingController();
  final _driver = TextEditingController();
  final _note = TextEditingController();
  DateTime _at = DateTime.now();
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    for (final c in [_from, _to, _fee, _vehicle, _driver, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickTime() async {
    final date = await showDatePicker(context: context, initialDate: _at, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_at));
    if (!mounted) return;
    setState(() => _at = DateTime(date.year, date.month, date.day, time?.hour ?? _at.hour, time?.minute ?? _at.minute));
  }

  void _save() {
    int? fee;
    try {
      fee = takaToMinor(_fee.text.trim().isEmpty ? '0' : _fee.text.trim());
    } on FormatException {
      fee = null;
    }
    if (_from.text.trim().isEmpty || _to.text.trim().isEmpty || fee == null || fee < 0) {
      setState(() => _error = t('ambulance_invalid'));
      return;
    }
    String? clean(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    Navigator.pop(
      context,
      AmbulanceTrip(
        id: _newId('trip'),
        personId: widget.person.id,
        at: _at,
        from: _from.text.trim(),
        to: _to.text.trim(),
        feeMinor: fee,
        vehicle: clean(_vehicle),
        driver: clean(_driver),
        note: clean(_note),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('ambulance_new'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.person_outline), title: Text(widget.person.name)),
            TextField(key: const Key('ambulance_from'), controller: _from, decoration: InputDecoration(labelText: t('ambulance_from'), border: const OutlineInputBorder())),
            const SizedBox(height: Space.md),
            TextField(key: const Key('ambulance_to'), controller: _to, decoration: InputDecoration(labelText: t('ambulance_to'), border: const OutlineInputBorder())),
            const SizedBox(height: Space.md),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text('${formatDate(_at, widget.locale)} ${formatTime(_at, widget.locale)}'),
              trailing: TextButton(onPressed: _pickTime, child: Text(t('ambulance_change_time'))),
            ),
            TextField(
              key: const Key('ambulance_fee'),
              controller: _fee,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: t('ambulance_fee'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(controller: _vehicle, decoration: InputDecoration(labelText: t('ambulance_vehicle'), border: const OutlineInputBorder())),
            const SizedBox(height: Space.md),
            TextField(controller: _driver, decoration: InputDecoration(labelText: t('ambulance_driver'), border: const OutlineInputBorder())),
            const SizedBox(height: Space.md),
            TextField(controller: _note, decoration: InputDecoration(labelText: t('note'), border: const OutlineInputBorder())),
            if (_error != null) ...[
              const SizedBox(height: Space.sm),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: Space.lg),
            FilledButton(
              key: const Key('ambulance_save'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _save,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

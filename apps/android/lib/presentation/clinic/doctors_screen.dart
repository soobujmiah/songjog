import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/change_entry.dart';
import '../../domain/models/doctors.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

const _weekOrder = [DateTime.saturday, DateTime.sunday, DateTime.monday, DateTime.tuesday, DateTime.wednesday, DateTime.thursday, DateTime.friday];

/// The doctors who see patients here: speciality, the days they sit, their
/// hours and consultation fee.
class DoctorsScreen extends StatefulWidget {
  const DoctorsScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<DoctorsScreen> createState() => _DoctorsScreenState();
}

class _DoctorsScreenState extends State<DoctorsScreen> {
  DoctorBook? _book;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final book = await widget.services.doctors();
    if (mounted) setState(() => _book = book);
  }

  String _days(Doctor d) => d.days.isEmpty
      ? t('doctor_every_day')
      : [for (final w in _weekOrder) if (d.days.contains(w)) t('weekday_short_$w')].join(', ');

  Future<void> _edit([Doctor? existing]) async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final d = await showDialog<Doctor>(context: context, builder: (_) => _DoctorDialog(locale: widget.locale, existing: existing));
    if (d == null) return;
    await widget.services.saveDoctors((await widget.services.doctors()).save(d));
    Map<String, String> fields(Doctor x) => {
          'doctor_name': x.name,
          'doctor_specialty': x.specialty ?? '',
          'doctor_days': _days(x),
          'doctor_hours': x.hours ?? '',
          'doctor_fee': x.feeMinor == null ? '' : formatMoney(x.feeMinor!, widget.locale),
        };
    if (existing == null) {
      await widget.services.changes.added('doctor', d.id, label: d.name, fields: fields(d));
    } else {
      await widget.services.changes.edited('doctor', d.id, label: d.name, before: fields(existing), after: fields(d));
    }
    await _load();
  }

  Future<void> _remove(Doctor d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('doctor_remove_q').replaceFirst('{name}', d.name)),
        content: Text(t('doctor_remove_body')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('lms_remove'))),
        ],
      ),
    );
    if (ok != true) return;
    await widget.services.saveDoctors((await widget.services.doctors()).remove(d.id));
    await widget.services.changes.action('doctor', d.id, ChangeAction.removed, label: d.name);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return Scaffold(
      appBar: AppBar(title: Text(t('doctors_title'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('doctor_add'),
        onPressed: () => _edit(),
        icon: const Icon(Icons.person_add_alt_outlined),
        label: Text(t('doctor_add')),
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
                children: [
                  if (book.doctors.isEmpty) EmptyState(icon: Icons.medical_services_outlined, title: t('doctor_none'), message: t('doctor_none_hint')),
                  for (final d in book.doctors)
                    Card(
                      child: ListTile(
                        key: Key('doctor_${d.id}'),
                        leading: const CircleAvatar(child: Icon(Icons.medical_services_outlined)),
                        title: Text(d.name),
                        subtitle: Text([
                          if (d.specialty != null) d.specialty!,
                          _days(d),
                          if (d.hours != null) d.hours!,
                          if (d.feeMinor != null) t('doctor_fee_value').replaceFirst('{fee}', formatMoney(d.feeMinor!, widget.locale)),
                        ].join(' · ')),
                        onTap: () => _edit(d),
                        trailing: IconButton(tooltip: t('lms_remove'), icon: const Icon(Icons.delete_outline), onPressed: () => _remove(d)),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _DoctorDialog extends StatefulWidget {
  const _DoctorDialog({required this.locale, this.existing});

  final AppLocale locale;
  final Doctor? existing;

  @override
  State<_DoctorDialog> createState() => _DoctorDialogState();
}

class _DoctorDialogState extends State<_DoctorDialog> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _specialty = TextEditingController(text: widget.existing?.specialty ?? '');
  late final _hours = TextEditingController(text: widget.existing?.hours ?? '');
  late final _fee = TextEditingController(text: widget.existing?.feeMinor == null ? '' : minorToTaka(widget.existing!.feeMinor!));
  late final Set<int> _days = {...?widget.existing?.days};
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  void _save() {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = t('doctor_need_name'));
      return;
    }
    int? fee;
    if (_fee.text.trim().isNotEmpty) {
      try {
        fee = takaToMinor(_fee.text.trim());
      } on FormatException {
        setState(() => _error = t('amount_invalid'));
        return;
      }
    }
    String? s(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    Navigator.pop(
      context,
      Doctor(
        id: widget.existing?.id ?? newLocalId('doctor'),
        name: _name.text.trim(),
        specialty: s(_specialty),
        days: _days,
        hours: s(_hours),
        feeMinor: fee != null && fee > 0 ? fee : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.existing == null ? t('doctor_add') : t('edit_details')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(key: const Key('doctor_name'), controller: _name, decoration: InputDecoration(labelText: t('doctor_name'))),
            TextField(
              key: const Key('doctor_specialty'),
              controller: _specialty,
              decoration: InputDecoration(labelText: t('doctor_specialty'), hintText: t('doctor_specialty_hint')),
            ),
            const SizedBox(height: Space.sm),
            Text(t('doctor_days'), style: Theme.of(context).textTheme.labelLarge),
            Wrap(spacing: 4, runSpacing: 4, children: [
              for (final w in _weekOrder)
                FilterChip(
                  key: Key('doctor_day_$w'),
                  label: Text(t('weekday_short_$w')),
                  selected: _days.contains(w),
                  onSelected: (v) => setState(() => v ? _days.add(w) : _days.remove(w)),
                ),
            ]),
            Text(t('doctor_days_hint'), style: Theme.of(context).textTheme.bodySmall),
            TextField(
              key: const Key('doctor_hours'),
              controller: _hours,
              decoration: InputDecoration(labelText: t('doctor_hours'), hintText: t('doctor_hours_hint')),
            ),
            TextField(
              key: const Key('doctor_fee'),
              controller: _fee,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: t('doctor_fee')),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(key: const Key('doctor_save'), onPressed: _save, child: Text(t('save'))),
        ],
      );
}

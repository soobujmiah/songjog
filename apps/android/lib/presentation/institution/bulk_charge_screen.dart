import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/class_setup.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/models/standing_discount.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// Adds the same fee to a whole class or to everyone at once, such as this
/// month's tuition or the exam fee. Each person's dues go up by the amount.
class BulkChargeScreen extends StatefulWidget {
  const BulkChargeScreen({
    super.key,
    required this.services,
    required this.workspace,
    this.locale = AppLocale.bangla,
    this.groupId,
    this.clock,
  });

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;

  /// Starts with this class chosen.
  final String? groupId;
  final DateTime Function()? clock;

  @override
  State<BulkChargeScreen> createState() => _BulkChargeScreenState();
}

class _BulkChargeScreenState extends State<BulkChargeScreen> {
  final _amount = TextEditingController();
  final _purpose = TextEditingController();
  List<PersonGroup> _groups = const [];
  List<Person> _people = const [];
  List<String> _heads = const [];
  late String _target = widget.groupId == null ? 'all' : 'g:${widget.groupId}';
  DateTime? _dueAt;
  bool _saving = false;
  final Set<String> _skip = {};
  ClassSetupBook _setup = const ClassSetupBook();
  DiscountBook _discounts = const DiscountBook();
  bool _applyDiscounts = true;

  /// Fills in this month's tuition from the class's own monthly fee.
  void _monthFee() {
    final now = (widget.clock ?? DateTime.now)();
    final fee = _target.startsWith('g:') ? _setup.group(_target.substring(2)).monthlyFeeMinor : null;
    setState(() {
      _purpose.text = t('bulk_charge_month_fee').replaceFirst('{month}', t('month_${now.month}'));
      if (fee != null) _amount.text = minorToTaka(fee);
    });
  }

  String t(String key) => AppText.get(widget.locale, key);
  PersonKind get _kind => widget.workspace.personKind ?? PersonKind.student;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
    _purpose.addListener(() => setState(() {}));
    _load();
  }

  Future<void> _load() async {
    final groups = await widget.services.institution.getGroups();
    final people = await widget.services.institution.getPeople();
    final heads = await widget.services.feeHeads(_kind, widget.locale);
    final setup = await widget.services.classSetup();
    final discounts = await widget.services.discounts();
    if (!mounted) return;
    _setup = setup;
    _discounts = discounts;
    setState(() {
      _groups = groups;
      _people = people;
      _heads = heads;
      if (_purpose.text.isEmpty && heads.isNotEmpty) _purpose.text = heads.length > 1 ? heads[1] : heads.first;
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _purpose.dispose();
    super.dispose();
  }

  List<Person> get _chosen {
    final list = _target == 'all' ? _people : _people.where((p) => 'g:${p.groupId}' == _target).toList();
    return list.where((p) => !_skip.contains(p.id)).toList();
  }

  List<Person> get _inTarget => _target == 'all' ? _people : _people.where((p) => 'g:${p.groupId}' == _target).toList();

  List<Person> _withDiscount(List<Person> people) => [for (final p in people) if (_discounts.of(p.id) != null) p];

  int? get _parsed {
    try {
      final v = takaToMinor(_amount.text);
      return v > 0 ? v : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _pickDue() async {
    final now = (widget.clock ?? DateTime.now)();
    final picked = await showDatePicker(context: context, initialDate: _dueAt ?? now, firstDate: DateTime(now.year - 1), lastDate: DateTime(now.year + 2));
    if (picked != null) setState(() => _dueAt = picked);
  }

  Future<void> _save() async {
    final amount = _parsed;
    final purpose = _purpose.text.trim();
    final people = _chosen;
    if (amount == null || purpose.isEmpty || people.isEmpty || _saving) return;
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('bulk_charge_confirm_title')),
        content: Text(t('bulk_charge_confirm')
            .replaceFirst('{purpose}', purpose)
            .replaceFirst('{amount}', formatMoney(amount, widget.locale))
            .replaceFirst('{count}', formatCount(people.length, widget.locale))
            .replaceFirst('{total}', formatMoney(amount * people.length, widget.locale)) +
            (_applyDiscounts && _withDiscount(people).isNotEmpty
                ? '\n\n${t('bulk_charge_discount_note').replaceFirst('{count}', formatCount(_withDiscount(people).length, widget.locale))}'
                : '')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(key: const Key('bulk_charge_yes'), onPressed: () => Navigator.pop(ctx, true), child: Text(t('bulk_charge_add'))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _saving = true);
    final discounted = _applyDiscounts ? _withDiscount(people) : const <Person>[];
    final now = (widget.clock ?? DateTime.now)();
    final batch = now.microsecondsSinceEpoch;
    var i = 0;
    for (final p in people) {
      await widget.services.institution.addCharge(Charge(
        id: 'bulk-$batch-${i++}',
        personId: p.id,
        amountMinor: amount,
        purpose: purpose,
        createdAt: now,
        dueAt: _dueAt,
      ));
      final d = _discounts.of(p.id);
      if (d != null && discounted.contains(p) && d.off(amount) > 0) {
        await widget.services.institution.addCharge(Charge(
          id: 'bulk-$batch-${i++}',
          personId: p.id,
          amountMinor: -d.off(amount),
          purpose: '${d.label}: $purpose',
          createdAt: now,
          dueAt: _dueAt,
        ));
      }
    }
    await widget.services.changes.added('bulk_charge', 'bulk-$batch', label: purpose, fields: {
      'purpose': purpose,
      'amount': formatMoney(amount, widget.locale),
      'bulk_charge_people': formatCount(people.length, widget.locale),
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t('bulk_charge_done').replaceFirst('{count}', formatCount(people.length, widget.locale))),
    ));
    Navigator.of(context).maybePop(true);
  }

  @override
  Widget build(BuildContext context) {
    final amount = _parsed;
    final chosen = _chosen;
    final inTarget = _inTarget;
    return Scaffold(
      appBar: AppBar(title: Text(t('bulk_charge_title'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            Text(t('bulk_charge_hint'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: Space.md),
            DropdownButtonFormField<String>(
              key: ValueKey('bulk_charge_target_${_groups.length}'),
              initialValue: _target == 'all' || _groups.any((g) => 'g:${g.id}' == _target) ? _target : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: t('bulk_charge_who'), border: const OutlineInputBorder()),
              items: [
                DropdownMenuItem(value: 'all', child: Text(t('bulk_charge_everyone_${_kind.name}'))),
                for (final g in _groups) DropdownMenuItem(value: 'g:${g.id}', child: Text(g.name)),
              ],
              onChanged: (v) => setState(() {
                _target = v ?? 'all';
                _skip.clear();
              }),
            ),
            const SizedBox(height: Space.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const Key('bulk_charge_month'),
                onPressed: _monthFee,
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(t('bulk_charge_this_month')),
              ),
            ),
            const SizedBox(height: Space.md),
            Text(t('entry_head'), style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: Space.xs),
            Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
              for (final h in _heads)
                ChoiceChip(label: Text(h), selected: _purpose.text.trim() == h, onSelected: (_) => setState(() => _purpose.text = h)),
            ]),
            const SizedBox(height: Space.md),
            TextField(
              key: const Key('bulk_charge_purpose'),
              controller: _purpose,
              decoration: InputDecoration(labelText: t('purpose'), helperText: t('bulk_charge_purpose_hint'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(
              key: const Key('bulk_charge_amount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: t('bulk_charge_each'),
                prefixText: widget.locale == AppLocale.bangla ? '৳ ' : 'BDT ',
                errorText: _amount.text.isNotEmpty && amount == null ? t('amount_invalid') : null,
                border: const OutlineInputBorder(),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(_dueAt == null ? t('bulk_charge_due_now') : t('bulk_charge_due_on').replaceFirst('{date}', formatDate(_dueAt!, widget.locale))),
              trailing: TextButton(onPressed: _pickDue, child: Text(t('bulk_charge_pick_date'))),
            ),
            if (_withDiscount(chosen).isNotEmpty)
              SwitchListTile(
                key: const Key('bulk_charge_discounts'),
                contentPadding: EdgeInsets.zero,
                value: _applyDiscounts,
                title: Text(t('bulk_charge_apply_discounts')),
                subtitle: Text(t('bulk_charge_apply_discounts_sub').replaceFirst('{count}', formatCount(_withDiscount(chosen).length, widget.locale))),
                onChanged: (v) => setState(() => _applyDiscounts = v),
              ),
            ResponsiveGrid(minTileWidth: 140, children: [
              StatTile(icon: Icons.people_alt_outlined, label: t('bulk_charge_people'), value: formatCount(chosen.length, widget.locale)),
              StatTile(icon: Icons.summarize_outlined, label: t('bulk_charge_total'), value: amount == null ? '—' : formatMoney(amount * chosen.length, widget.locale)),
            ]),
            if (inTarget.isNotEmpty) ...[
              SectionHeading(t('bulk_charge_list')),
              Text(t('bulk_charge_untick'), style: Theme.of(context).textTheme.bodySmall),
              for (final p in inTarget)
                CheckboxListTile(
                  key: Key('bulk_charge_person_${p.id}'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: !_skip.contains(p.id),
                  title: Text(p.name),
                  subtitle: p.identifier == null ? null : Text(p.identifier!),
                  onChanged: (v) => setState(() => v == true ? _skip.remove(p.id) : _skip.add(p.id)),
                ),
            ],
            const SizedBox(height: Space.lg),
            FilledButton(
              key: const Key('bulk_charge_save'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: amount == null || _purpose.text.trim().isEmpty || chosen.isEmpty || _saving ? null : _save,
              child: Text(t('bulk_charge_add')),
            ),
          ],
        ),
      ),
    );
  }
}

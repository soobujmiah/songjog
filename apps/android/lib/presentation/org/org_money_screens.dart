import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/org_records.dart';
import '../../l10n/app_text.dart';
import '../common/change_history_screen.dart';
import '../common/document_kit.dart';
import '../documents/receipt_documents.dart';
import '../documents/statement_documents.dart';
import '../common/ui_kit.dart';
import 'org_form.dart';
import 'org_support.dart';

/// Donations with donor receipts. A saved amount never changes; donor,
/// project and note can be corrected.
class DonationsScreen extends StatefulWidget {
  const DonationsScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<DonationsScreen> createState() => _DonationsScreenState();
}

class _DonationsScreenState extends State<DonationsScreen> {
  List<OrgRecord>? _donations;
  Map<String, String> _projects = const {};

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final donations = await widget.services.org.all(kind: OrgKind.donation);
    final projects = await projectOptions(widget.services, widget.locale);
    if (mounted) {
      setState(() {
        _donations = donations;
        _projects = projects;
      });
    }
  }

  Map<String, String> _fields(OrgRecord r) => {
        'donation_donor': r.text('name'),
        'donation_phone': r.text('phone'),
        'receipt_amount': formatMoney(r.incomeMinor, widget.locale),
        'receipt_method': methodLabel(r.text('method'), widget.locale),
        'donation_project': _projects[r.text('project_id')] ?? '',
        'note': r.text('note'),
      };

  Future<void> _edit([OrgRecord? existing]) async {
    if (existing != null && !widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final members = await memberOptions(widget.services, widget.locale);
    if (!mounted) return;
    final v = await showOrgForm(context, locale: widget.locale, title: t(existing == null ? 'donation_new' : 'donation_edit'), fields: [
      OrgField('name', t('donation_donor'), required: true, initial: existing?.text('name')),
      OrgField('phone', t('donation_phone'), type: OrgFieldType.phone, initial: existing?.text('phone')),
      OrgField('person_id', t('donation_member'), type: OrgFieldType.choice, options: members, initial: existing?.text('person_id')),
      OrgField('amount_minor', t('receipt_amount'),
          type: OrgFieldType.money, required: true, initial: existing == null ? null : '${existing.incomeMinor}', locked: existing != null),
      OrgField('method', t('receipt_method'), type: OrgFieldType.choice, options: methodOptions(widget.locale), initial: existing?.text('method') ?? 'cash'),
      OrgField('project_id', t('donation_project'), type: OrgFieldType.choice, options: _projects, initial: existing?.text('project_id')),
      OrgField('note', t('note'), type: OrgFieldType.multiline, initial: existing?.text('note')),
    ]);
    if (v == null) return;
    final record = OrgRecord(
      id: existing?.id ?? newLocalId('donation'),
      kind: OrgKind.donation,
      at: existing?.at ?? DateTime.now(),
      data: {
        'name': v['name'],
        'phone': orNull(v['phone']),
        'person_id': orNull(v['person_id']),
        'amount_minor': existing?.incomeMinor ?? int.parse(v['amount_minor']!),
        'method': v['method']!.isEmpty ? 'cash' : v['method'],
        'project_id': orNull(v['project_id']),
        'note': orNull(v['note']),
      },
    );
    await saveOrgRecord(widget.services, record, label: record.text('name'), before: existing, fields: _fields);
    await _load();
    if (existing == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(t('donation_saved')),
        action: SnackBarAction(label: t('receipt_open'), onPressed: () => _receipt(record)),
      ));
    }
  }

  void _receipt(OrgRecord r) => openOrgReceipt(
        context,
        services: widget.services,
        locale: widget.locale,
        record: r,
        purpose: r.maybe('project_id') == null
            ? t('donation_purpose')
            : '${t('donation_purpose')}: ${_projects[r.text('project_id')] ?? ''}',
        details: [if (r.maybe('phone') != null) (t('donation_phone'), r.text('phone'))],
      );

  @override
  Widget build(BuildContext context) {
    final list = _donations;
    final now = DateTime.now();
    final month = list?.where((d) => d.at.year == now.year && d.at.month == now.month).fold<int>(0, (s, d) => s + d.incomeMinor) ?? 0;
    final year = list?.where((d) => d.at.year == now.year).fold<int>(0, (s, d) => s + d.incomeMinor) ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(t('module_donations'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('donation_add'),
        onPressed: () => _edit(),
        icon: const Icon(Icons.volunteer_activism_outlined),
        label: Text(t('donation_new')),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                OrgTotals([
                  (Icons.calendar_month_outlined, t('org_this_month'), formatMoney(month, widget.locale)),
                  (Icons.event_repeat_outlined, t('org_this_year'), formatMoney(year, widget.locale)),
                  (Icons.people_outline, t('donation_count'), formatCount(list.length, widget.locale)),
                ]),
                if (list.isEmpty)
                  OrgEmpty(icon: Icons.volunteer_activism_outlined, title: t('donation_none'), hint: t('donation_hint')),
                for (final d in list)
                  ListTile(
                    key: Key('donation_${d.id}'),
                    leading: const Icon(Icons.volunteer_activism_outlined),
                    title: Text(d.text('name')),
                    subtitle: Text([
                      formatDate(d.at, widget.locale),
                      methodLabel(d.text('method'), widget.locale),
                      if (d.maybe('project_id') != null) _projects[d.text('project_id')] ?? '',
                    ].where((s) => s.isNotEmpty).join(' · ')),
                    trailing: Text(formatMoney(d.incomeMinor, widget.locale), style: Theme.of(context).textTheme.titleSmall),
                    onTap: () => _receipt(d),
                    onLongPress: () => _menu(d),
                  ),
              ],
            ),
    );
  }

  /// Everything one donor gave in the year of [d], as a statement they can
  /// keep for their records or tax.
  Future<void> _statement(OrgRecord d) async {
    final year = d.at.year;
    final person = d.maybe('person_id');
    bool same(OrgRecord r) => person != null
        ? r.maybe('person_id') == person
        : r.text('name').trim() == d.text('name').trim() && r.text('phone') == d.text('phone');
    final gifts = [for (final r in _donations ?? const <OrgRecord>[]) if (r.at.year == year && same(r)) r]..sort((a, b) => a.at.compareTo(b.at));
    final total = gifts.fold<int>(0, (s, r) => s + r.incomeMinor);
    final yearText = formatCount(year, widget.locale).replaceAll(RegExp(r'[,،]'), '');
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: widget.services,
        locale: widget.locale,
        title: t('donor_statement'),
        filename: 'donor_statement_${year}_${safeFilename(d.id)}',
        build: (doc) => StatementPage(
          doc: doc,
          title: t('donor_statement_title').replaceFirst('{year}', yearText),
          facts: [
            (t('donation_donor'), d.text('name')),
            if (d.maybe('phone') != null) (t('donation_phone'), d.text('phone')),
            (t('donor_statement_period'), t('donor_statement_period_value').replaceFirst('{year}', yearText)),
            (t('donor_statement_issued'), formatDate(DateTime.now(), widget.locale)),
          ],
          headers: [t('cert_date'), t('receipt_no'), t('donation_project'), t('receipt_method'), t('receipt_amount')],
          flex: const [3, 3, 4, 3, 3],
          numeric: const {4},
          rows: [
            for (final g in gifts)
              [
                formatDate(g.at, widget.locale),
                receiptNumberText(g.id, widget.locale),
                _projects[g.text('project_id')] ?? t('donation_general'),
                methodLabel(g.text('method'), widget.locale),
                formatMoney(g.incomeMinor, widget.locale),
              ],
          ],
          total: (t('donor_statement_total'), formatMoney(total, widget.locale)),
          closing: t('donor_statement_closing')
              .replaceFirst('{name}', d.text('name'))
              .replaceFirst('{year}', yearText)
              .replaceFirst('{total}', formatMoney(total, widget.locale)),
          signatures: const ['receipt_received_by', 'head_signature'],
        ),
      ),
    ));
  }

  Future<void> _menu(OrgRecord d) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.receipt_long_outlined), title: Text(t('receipt_open')), onTap: () => Navigator.pop(ctx, 'receipt')),
          ListTile(
            key: const Key('donation_statement'),
            leading: const Icon(Icons.summarize_outlined),
            title: Text(t('donor_statement')),
            onTap: () => Navigator.pop(ctx, 'statement'),
          ),
          ListTile(leading: const Icon(Icons.edit_outlined), title: Text(t('edit_details')), onTap: () => Navigator.pop(ctx, 'edit')),
          ListTile(leading: const Icon(Icons.history), title: Text(t('change_history')), onTap: () => Navigator.pop(ctx, 'history')),
        ]),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'receipt':
        _receipt(d);
      case 'statement':
        await _statement(d);
      case 'edit':
        await _edit(d);
      case 'history':
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ChangeHistoryScreen(
              services: widget.services, locale: widget.locale, entity: 'org_donation', entityId: d.id, title: d.text('name')),
        ));
    }
  }
}

/// Events, each with registrations and fees.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  List<OrgRecord>? _events;
  List<OrgRecord> _registrations = const [];

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final events = await widget.services.org.all(kind: OrgKind.event);
    final regs = await widget.services.org.all(kind: OrgKind.registration);
    if (mounted) {
      setState(() {
        _events = events;
        _registrations = regs;
      });
    }
  }

  Future<void> _edit([OrgRecord? existing]) async {
    final saved = await editEvent(context, widget.services, widget.locale, existing);
    if (saved) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = _events;
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    final coming = [for (final e in list ?? const <OrgRecord>[]) if (!(e.date('on') ?? e.at).isBefore(day)) e];
    final past = [for (final e in list ?? const <OrgRecord>[]) if ((e.date('on') ?? e.at).isBefore(day)) e];
    Widget tile(OrgRecord e) {
      final regs = _registrations.where((r) => r.text('event_id') == e.id);
      return ListTile(
        key: Key('event_${e.id}'),
        leading: const Icon(Icons.event_available_outlined),
        title: Text(e.text('title')),
        subtitle: Text([
          formatDate(e.date('on') ?? e.at, widget.locale),
          if (e.maybe('place') != null) e.text('place'),
          t('event_registered').replaceFirst('{count}', formatCount(regs.length, widget.locale)),
        ].join(' · ')),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => EventDetailScreen(services: widget.services, locale: widget.locale, event: e),
          ));
          await _load();
        },
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(t('module_events'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('event_add'),
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(t('event_new')),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                if (list.isEmpty) OrgEmpty(icon: Icons.event_available_outlined, title: t('event_none'), hint: t('event_hint')),
                if (coming.isNotEmpty) ListTile(title: Text(t('org_coming'), style: Theme.of(context).textTheme.titleMedium)),
                for (final e in coming.reversed) tile(e),
                if (past.isNotEmpty) ListTile(title: Text(t('org_past'), style: Theme.of(context).textTheme.titleMedium)),
                for (final e in past) tile(e),
              ],
            ),
    );
  }
}

/// Add or change an event; true when saved.
Future<bool> editEvent(BuildContext context, AppServices services, AppLocale locale, OrgRecord? existing) async {
  String t(String key) => AppText.get(locale, key);
  if (existing != null && !services.session.canEdit) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
    return false;
  }
  final v = await showOrgForm(context, locale: locale, title: t(existing == null ? 'event_new' : 'event_edit'), fields: [
    OrgField('title', t('event_title'), required: true, initial: existing?.text('title')),
    OrgField('on', t('event_date'), type: OrgFieldType.date, required: true, initial: existing?.text('on')),
    OrgField('time', t('event_time'), initial: existing?.text('time')),
    OrgField('place', t('event_place'), initial: existing?.text('place')),
    OrgField('fee_minor', t('event_fee'), type: OrgFieldType.money, initial: existing == null ? null : '${existing.whole('fee_minor')}'),
    OrgField('seats', t('event_seats'), type: OrgFieldType.number, initial: existing?.data['seats']?.toString()),
    OrgField('about', t('event_about'), type: OrgFieldType.multiline, initial: existing?.text('about')),
  ]);
  if (v == null) return false;
  final record = OrgRecord(
    id: existing?.id ?? newLocalId('event'),
    kind: OrgKind.event,
    at: existing?.at ?? DateTime.now(),
    data: {
      'title': v['title'],
      'on': v['on'],
      'time': orNull(v['time']),
      'place': orNull(v['place']),
      'fee_minor': int.tryParse(v['fee_minor'] ?? '') ?? 0,
      'seats': int.tryParse(v['seats'] ?? ''),
      'about': orNull(v['about']),
    },
  );
  Map<String, String> fields(OrgRecord r) => {
        'event_title': r.text('title'),
        'event_date': r.date('on') == null ? '' : formatDate(r.date('on')!, locale),
        'event_place': r.text('place'),
        'event_fee': formatMoney(r.whole('fee_minor'), locale),
      };
  await saveOrgRecord(services, record, label: record.text('title'), before: existing, fields: fields);
  return true;
}

/// One event: details, registrations and the money taken.
class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({super.key, required this.services, required this.event, this.locale = AppLocale.bangla});

  final AppServices services;
  final OrgRecord event;
  final AppLocale locale;

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  late OrgRecord _event = widget.event;
  List<OrgRecord>? _regs;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final event = await widget.services.org.byId(_event.id) ?? _event;
    final regs = [for (final r in await widget.services.org.all(kind: OrgKind.registration)) if (r.text('event_id') == event.id) r];
    if (mounted) {
      setState(() {
        _event = event;
        _regs = regs;
      });
    }
  }

  Future<void> _register() async {
    final seats = _event.data['seats'];
    if (seats is int && seats > 0 && (_regs?.length ?? 0) >= seats) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('event_full'))));
      return;
    }
    final members = await memberOptions(widget.services, widget.locale);
    if (!mounted) return;
    final fee = _event.whole('fee_minor');
    final v = await showOrgForm(context, locale: widget.locale, title: t('event_register'), fields: [
      OrgField('person_id', t('donation_member'), type: OrgFieldType.choice, options: members),
      OrgField('name', t('event_guest_name')),
      OrgField('phone', t('donation_phone'), type: OrgFieldType.phone),
      OrgField('amount_minor', t('event_paid'), type: OrgFieldType.money, initial: fee > 0 ? '$fee' : null),
      OrgField('method', t('receipt_method'), type: OrgFieldType.choice, options: methodOptions(widget.locale), initial: 'cash'),
    ]);
    if (v == null) return;
    final memberName = v['person_id']!.isEmpty ? null : members[v['person_id']];
    final name = orNull(v['name']) ?? memberName;
    if (name == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('event_name_needed'))));
      return;
    }
    final record = OrgRecord(
      id: newLocalId('registration'),
      kind: OrgKind.registration,
      at: DateTime.now(),
      data: {
        'event_id': _event.id,
        'person_id': orNull(v['person_id']),
        'name': name,
        'phone': orNull(v['phone']),
        'amount_minor': int.tryParse(v['amount_minor'] ?? '') ?? 0,
        'method': v['method']!.isEmpty ? 'cash' : v['method'],
      },
    );
    await saveOrgRecord(widget.services, record, label: '${_event.text('title')}: $name', fields: (r) => {
          'event_guest_name': r.text('name'),
          'event_paid': formatMoney(r.incomeMinor, widget.locale),
        });
    await _load();
  }

  void _receipt(OrgRecord r) => openOrgReceipt(
        context,
        services: widget.services,
        locale: widget.locale,
        record: r,
        purpose: '${t('event_fee')}: ${_event.text('title')}',
      );

  @override
  Widget build(BuildContext context) {
    final regs = _regs;
    final text = Theme.of(context).textTheme;
    final taken = regs?.fold<int>(0, (s, r) => s + r.incomeMinor) ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(_event.text('title')),
        actions: [
          IconButton(
            key: const Key('event_calendar'),
            tooltip: t('google_calendar_add'),
            icon: const Icon(Icons.edit_calendar_outlined),
            onPressed: () => openInGoogleCalendar(context, widget.locale,
                title: _event.text('title'),
                on: _event.date('on') ?? _event.at,
                details: [if (_event.maybe('time') != null) _event.text('time'), if (_event.maybe('about') != null) _event.text('about')].join('\n'),
                place: _event.maybe('place')),
          ),
          if (widget.services.session.canEdit)
            IconButton(
              key: const Key('event_edit'),
              tooltip: t('edit_details'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                if (await editEvent(context, widget.services, widget.locale, _event)) await _load();
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('event_register'),
        onPressed: _register,
        icon: const Icon(Icons.how_to_reg_outlined),
        label: Text(t('event_register')),
      ),
      body: regs == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                ListTile(
                  leading: const Icon(Icons.event_outlined),
                  title: Text([
                    formatDate(_event.date('on') ?? _event.at, widget.locale),
                    if (_event.maybe('time') != null) _event.text('time'),
                  ].join(' · ')),
                  subtitle: _event.maybe('place') == null ? null : Text(_event.text('place')),
                ),
                if (_event.maybe('about') != null)
                  Padding(padding: const EdgeInsets.symmetric(horizontal: Space.md), child: Text(_event.text('about'))),
                OrgTotals([
                  (Icons.people_outline, t('event_registrations'), formatCount(regs.length, widget.locale)),
                  (Icons.payments_outlined, t('event_collected'), formatMoney(taken, widget.locale)),
                  (Icons.sell_outlined, t('event_fee'), formatMoney(_event.whole('fee_minor'), widget.locale)),
                ]),
                if (regs.isNotEmpty) ListTile(title: Text(t('event_registrations'), style: text.titleMedium)),
                for (final r in regs)
                  ListTile(
                    key: Key('registration_${r.id}'),
                    leading: const Icon(Icons.person_outline),
                    title: Text(r.text('name')),
                    subtitle: Text([formatDate(r.at, widget.locale), if (r.maybe('phone') != null) r.text('phone')].join(' · ')),
                    trailing: r.incomeMinor > 0 ? Text(formatMoney(r.incomeMinor, widget.locale)) : Text(t('event_free')),
                    onTap: r.incomeMinor > 0 ? () => _receipt(r) : null,
                  ),
              ],
            ),
    );
  }
}

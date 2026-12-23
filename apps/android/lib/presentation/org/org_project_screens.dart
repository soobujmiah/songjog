import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/org_records.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import 'org_form.dart';
import 'org_support.dart';

/// Projects with what each raised, spent and how many people it helped.
class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  List<OrgRecord>? _projects;
  List<OrgRecord> _all = const [];

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await widget.services.org.all(includeArchived: true);
    if (mounted) {
      setState(() {
        _all = all;
        _projects = [for (final r in all) if (r.kind == OrgKind.project && !r.archived) r];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _projects;
    return Scaffold(
      appBar: AppBar(title: Text(t('module_projects'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('project_add'),
        onPressed: () async {
          if (await editProject(context, widget.services, widget.locale, null)) await _load();
        },
        icon: const Icon(Icons.add),
        label: Text(t('project_new')),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                if (list.isEmpty) OrgEmpty(icon: Icons.account_tree_outlined, title: t('project_none'), hint: t('project_hint')),
                for (final p in list)
                  Builder(builder: (context) {
                    final totals = projectTotals(p.id, _all);
                    final goal = p.whole('goal_minor');
                    return Card(
                      margin: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.sm),
                      child: ListTile(
                        key: Key('project_${p.id}'),
                        title: Text(p.text('name')),
                        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text([
                            '${t('project_raised')}: ${formatMoney(totals.raisedMinor, widget.locale)}',
                            '${t('project_spent')}: ${formatMoney(totals.spentMinor, widget.locale)}',
                          ].join(' · ')),
                          if (goal > 0) ...[
                            const SizedBox(height: 4),
                            LinearProgressIndicator(value: (totals.raisedMinor / goal).clamp(0, 1).toDouble()),
                          ],
                          if (p.data['closed'] == true) Text(t('project_closed')),
                        ]),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          await Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => ProjectDetailScreen(services: widget.services, locale: widget.locale, project: p),
                          ));
                          await _load();
                        },
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}

Future<bool> editProject(BuildContext context, AppServices services, AppLocale locale, OrgRecord? existing) async {
  String t(String key) => AppText.get(locale, key);
  if (existing != null && !services.session.canEdit) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
    return false;
  }
  final v = await showOrgForm(context, locale: locale, title: t(existing == null ? 'project_new' : 'project_edit'), fields: [
    OrgField('name', t('project_name'), required: true, initial: existing?.text('name')),
    OrgField('goal_minor', t('project_goal'), type: OrgFieldType.money, initial: existing == null ? null : '${existing.whole('goal_minor')}'),
    OrgField('start_on', t('project_start'), type: OrgFieldType.date, initial: existing?.text('start_on')),
    OrgField('end_on', t('project_end'), type: OrgFieldType.date, initial: existing?.text('end_on')),
    OrgField('area', t('project_area'), initial: existing?.text('area')),
    OrgField('about', t('project_about'), type: OrgFieldType.multiline, initial: existing?.text('about')),
    OrgField('closed', t('project_status'),
        type: OrgFieldType.choice,
        options: {'open': t('project_running'), 'closed': t('project_closed')},
        initial: existing?.data['closed'] == true ? 'closed' : 'open'),
  ]);
  if (v == null) return false;
  final record = OrgRecord(
    id: existing?.id ?? newLocalId('project'),
    kind: OrgKind.project,
    at: existing?.at ?? DateTime.now(),
    data: {
      'name': v['name'],
      'goal_minor': int.tryParse(v['goal_minor'] ?? '') ?? 0,
      'start_on': orNull(v['start_on']),
      'end_on': orNull(v['end_on']),
      'area': orNull(v['area']),
      'about': orNull(v['about']),
      'closed': v['closed'] == 'closed',
    },
  );
  await saveOrgRecord(services, record, label: record.text('name'), before: existing, fields: (r) => {
        'project_name': r.text('name'),
        'project_goal': formatMoney(r.whole('goal_minor'), locale),
        'project_area': r.text('area'),
        'project_status': t(r.data['closed'] == true ? 'project_closed' : 'project_running'),
      });
  return true;
}

/// One project: totals, donations, spending and help given.
class ProjectDetailScreen extends StatefulWidget {
  const ProjectDetailScreen({super.key, required this.services, required this.project, this.locale = AppLocale.bangla});

  final AppServices services;
  final OrgRecord project;
  final AppLocale locale;

  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen> {
  late OrgRecord _project = widget.project;
  List<OrgRecord>? _all;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final project = await widget.services.org.byId(_project.id) ?? _project;
    final all = await widget.services.org.all(includeArchived: true);
    if (mounted) {
      setState(() {
        _project = project;
        _all = all;
      });
    }
  }

  Future<void> _spend() async {
    final v = await showOrgForm(context, locale: widget.locale, title: t('project_spend_new'), fields: [
      OrgField('purpose', t('project_spend_purpose'), required: true),
      OrgField('amount_minor', t('receipt_amount'), type: OrgFieldType.money, required: true),
      OrgField('on', t('date'), type: OrgFieldType.date, initial: DateTime.now().toIso8601String()),
      OrgField('voucher', t('project_spend_voucher')),
    ]);
    if (v == null) return;
    final on = DateTime.tryParse(v['on'] ?? '');
    final now = DateTime.now();
    final record = OrgRecord(
      id: newLocalId('spend'),
      kind: OrgKind.projectSpend,
      at: on == null ? now : DateTime(on.year, on.month, on.day, now.hour, now.minute),
      data: {
        'project_id': _project.id,
        'purpose': v['purpose'],
        'amount_minor': int.parse(v['amount_minor']!),
        'voucher': orNull(v['voucher']),
      },
    );
    await saveOrgRecord(widget.services, record, label: '${_project.text('name')}: ${record.text('purpose')}', fields: (r) => {
          'project_spend_purpose': r.text('purpose'),
          'receipt_amount': formatMoney(r.spendingMinor, widget.locale),
        });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final text = Theme.of(context).textTheme;
    final mine = [
      for (final r in all ?? const <OrgRecord>[])
        if (r.text('project_id') == _project.id && const {OrgKind.donation, OrgKind.projectSpend, OrgKind.help}.contains(r.kind)) r,
    ];
    final totals = projectTotals(_project.id, mine);
    final goal = _project.whole('goal_minor');
    final names = {for (final r in all ?? const <OrgRecord>[]) if (r.kind == OrgKind.beneficiary) r.id: r.text('name')};
    return Scaffold(
      appBar: AppBar(
        title: Text(_project.text('name')),
        actions: [
          if (widget.services.session.canEdit)
            IconButton(
              key: const Key('project_edit'),
              tooltip: t('edit_details'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                if (await editProject(context, widget.services, widget.locale, _project)) await _load();
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('project_spend'),
        onPressed: _spend,
        icon: const Icon(Icons.outbox_outlined),
        label: Text(t('project_spend_new')),
      ),
      body: all == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                OrgTotals([
                  (Icons.savings_outlined, t('project_raised'), formatMoney(totals.raisedMinor, widget.locale)),
                  (Icons.outbox_outlined, t('project_spent'), formatMoney(totals.spentMinor, widget.locale)),
                  (Icons.account_balance_wallet_outlined, t('project_balance'), formatMoney(totals.balanceMinor, widget.locale)),
                  (Icons.diversity_1_outlined, t('project_helped'), formatCount(totals.helped, widget.locale)),
                ]),
                if (goal > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md),
                    child: Text(t('project_goal_progress')
                        .replaceFirst('{raised}', formatMoney(totals.raisedMinor, widget.locale))
                        .replaceFirst('{goal}', formatMoney(goal, widget.locale))),
                  ),
                if (_project.maybe('about') != null)
                  Padding(padding: const EdgeInsets.all(Space.md), child: Text(_project.text('about'))),
                ListTile(title: Text(t('project_activity'), style: text.titleMedium)),
                if (mine.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: Space.md), child: Text(t('project_no_activity'))),
                for (final r in mine)
                  ListTile(
                    leading: Icon(switch (r.kind) {
                      OrgKind.donation => Icons.volunteer_activism_outlined,
                      OrgKind.help => Icons.diversity_1_outlined,
                      _ => Icons.outbox_outlined,
                    }),
                    title: Text(switch (r.kind) {
                      OrgKind.donation => '${t('donation_from')} ${r.text('name')}',
                      OrgKind.help => '${names[r.text('beneficiary_id')] ?? ''}: ${r.text('what')}',
                      OrgKind.beneficiary => r.text('name'),
                      _ => r.text('purpose'),
                    }),
                    subtitle: Text(formatDate(r.at, widget.locale)),
                    trailing: r.incomeMinor > 0
                        ? Text('+${formatMoney(r.incomeMinor, widget.locale)}')
                        : r.spendingMinor > 0
                            ? Text('−${formatMoney(r.spendingMinor, widget.locale)}')
                            : null,
                  ),
              ],
            ),
    );
  }
}

/// People the organization helps, and what each got.
class BeneficiariesScreen extends StatefulWidget {
  const BeneficiariesScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<BeneficiariesScreen> createState() => _BeneficiariesScreenState();
}

class _BeneficiariesScreenState extends State<BeneficiariesScreen> {
  List<OrgRecord>? _people;
  List<OrgRecord> _help = const [];
  final _query = TextEditingController();

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final people = await widget.services.org.all(kind: OrgKind.beneficiary);
    final help = await widget.services.org.all(kind: OrgKind.help);
    if (mounted) {
      setState(() {
        _people = people;
        _help = help;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final list = [
      for (final p in _people ?? const <OrgRecord>[])
        if (q.isEmpty || p.text('name').toLowerCase().contains(q) || p.text('phone').contains(q)) p,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(t('module_beneficiaries'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('beneficiary_add'),
        onPressed: () async {
          if (await editBeneficiary(context, widget.services, widget.locale, null)) await _load();
        },
        icon: const Icon(Icons.person_add_alt),
        label: Text(t('beneficiary_new')),
      ),
      body: _people == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: TextField(
                    controller: _query,
                    decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('customer_picker_hint')),
                  ),
                ),
                if (_people!.isEmpty)
                  OrgEmpty(icon: Icons.diversity_1_outlined, title: t('beneficiary_none'), hint: t('beneficiary_hint')),
                for (final p in list)
                  ListTile(
                    key: Key('beneficiary_${p.id}'),
                    leading: const Icon(Icons.person_outline),
                    title: Text(p.text('name')),
                    subtitle: Text([
                      if (p.maybe('phone') != null) p.text('phone'),
                      t('beneficiary_help_count')
                          .replaceFirst('{count}', formatCount(_help.where((h) => h.text('beneficiary_id') == p.id).length, widget.locale)),
                    ].join(' · ')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => BeneficiaryDetailScreen(services: widget.services, locale: widget.locale, person: p),
                      ));
                      await _load();
                    },
                  ),
              ],
            ),
    );
  }
}

Future<bool> editBeneficiary(BuildContext context, AppServices services, AppLocale locale, OrgRecord? existing) async {
  String t(String key) => AppText.get(locale, key);
  if (existing != null && !services.session.canEdit) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
    return false;
  }
  final projects = await projectOptions(services, locale);
  if (!context.mounted) return false;
  final v = await showOrgForm(context, locale: locale, title: t(existing == null ? 'beneficiary_new' : 'beneficiary_edit'), fields: [
    OrgField('name', t('beneficiary_name'), required: true, initial: existing?.text('name')),
    OrgField('phone', t('donation_phone'), type: OrgFieldType.phone, initial: existing?.text('phone')),
    OrgField('address', t('page_address'), initial: existing?.text('address')),
    OrgField('household', t('beneficiary_household'), type: OrgFieldType.number, initial: existing?.data['household']?.toString()),
    OrgField('project_id', t('donation_project'), type: OrgFieldType.choice, options: projects, initial: existing?.text('project_id')),
    OrgField('note', t('note'), type: OrgFieldType.multiline, initial: existing?.text('note')),
  ]);
  if (v == null) return false;
  final record = OrgRecord(
    id: existing?.id ?? newLocalId('beneficiary'),
    kind: OrgKind.beneficiary,
    at: existing?.at ?? DateTime.now(),
    data: {
      'name': v['name'],
      'phone': orNull(v['phone']),
      'address': orNull(v['address']),
      'household': int.tryParse(v['household'] ?? ''),
      'project_id': orNull(v['project_id']),
      'note': orNull(v['note']),
    },
  );
  await saveOrgRecord(services, record, label: record.text('name'), before: existing, fields: (r) => {
        'beneficiary_name': r.text('name'),
        'donation_phone': r.text('phone'),
        'page_address': r.text('address'),
        'donation_project': projects[r.text('project_id')] ?? '',
      });
  return true;
}

/// One person helped: details and every help given.
class BeneficiaryDetailScreen extends StatefulWidget {
  const BeneficiaryDetailScreen({super.key, required this.services, required this.person, this.locale = AppLocale.bangla});

  final AppServices services;
  final OrgRecord person;
  final AppLocale locale;

  @override
  State<BeneficiaryDetailScreen> createState() => _BeneficiaryDetailScreenState();
}

class _BeneficiaryDetailScreenState extends State<BeneficiaryDetailScreen> {
  late OrgRecord _person = widget.person;
  List<OrgRecord>? _help;
  Map<String, String> _projects = const {};

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final person = await widget.services.org.byId(_person.id) ?? _person;
    final help = [for (final h in await widget.services.org.all(kind: OrgKind.help)) if (h.text('beneficiary_id') == person.id) h];
    final projects = await projectOptions(widget.services, widget.locale);
    if (mounted) {
      setState(() {
        _person = person;
        _help = help;
        _projects = projects;
      });
    }
  }

  Future<void> _give() async {
    final v = await showOrgForm(context, locale: widget.locale, title: t('help_new'), fields: [
      OrgField('what', t('help_what'), required: true),
      OrgField('quantity', t('help_quantity')),
      OrgField('amount_minor', t('help_cash'), type: OrgFieldType.money),
      OrgField('project_id', t('donation_project'), type: OrgFieldType.choice, options: _projects, initial: _person.text('project_id')),
      OrgField('on', t('date'), type: OrgFieldType.date, initial: DateTime.now().toIso8601String()),
    ]);
    if (v == null) return;
    final on = DateTime.tryParse(v['on'] ?? '');
    final now = DateTime.now();
    final record = OrgRecord(
      id: newLocalId('help'),
      kind: OrgKind.help,
      at: on == null ? now : DateTime(on.year, on.month, on.day, now.hour, now.minute),
      data: {
        'beneficiary_id': _person.id,
        'what': v['what'],
        'quantity': orNull(v['quantity']),
        'amount_minor': int.tryParse(v['amount_minor'] ?? '') ?? 0,
        'project_id': orNull(v['project_id']),
      },
    );
    await saveOrgRecord(widget.services, record, label: '${_person.text('name')}: ${record.text('what')}', fields: (r) => {
          'help_what': r.text('what'),
          'help_quantity': r.text('quantity'),
          'help_cash': formatMoney(r.spendingMinor, widget.locale),
        });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final help = _help;
    final text = Theme.of(context).textTheme;
    final cash = help?.fold<int>(0, (s, h) => s + h.spendingMinor) ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(_person.text('name')),
        actions: [
          if (widget.services.session.canEdit)
            IconButton(
              key: const Key('beneficiary_edit'),
              tooltip: t('edit_details'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                if (await editBeneficiary(context, widget.services, widget.locale, _person)) await _load();
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('help_add'),
        onPressed: _give,
        icon: const Icon(Icons.card_giftcard_outlined),
        label: Text(t('help_new')),
      ),
      body: help == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text([
                    if (_person.maybe('phone') != null) _person.text('phone'),
                    if (_person.maybe('address') != null) _person.text('address'),
                  ].join(' · ')),
                  subtitle: Text([
                    if (_person.data['household'] is int)
                      t('beneficiary_household_count').replaceFirst('{count}', formatCount(_person.whole('household'), widget.locale)),
                    if (_person.maybe('project_id') != null) _projects[_person.text('project_id')] ?? '',
                    if (_person.maybe('note') != null) _person.text('note'),
                  ].where((s) => s.isNotEmpty).join(' · ')),
                ),
                OrgTotals([
                  (Icons.card_giftcard_outlined, t('beneficiary_times'), formatCount(help.length, widget.locale)),
                  (Icons.payments_outlined, t('help_cash_total'), formatMoney(cash, widget.locale)),
                ]),
                ListTile(title: Text(t('beneficiary_history'), style: text.titleMedium)),
                if (help.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: Space.md), child: Text(t('beneficiary_no_help'))),
                for (final h in help)
                  ListTile(
                    leading: const Icon(Icons.card_giftcard_outlined),
                    title: Text([h.text('what'), if (h.maybe('quantity') != null) h.text('quantity')].join(' · ')),
                    subtitle: Text([
                      formatDate(h.at, widget.locale),
                      if (h.maybe('project_id') != null) _projects[h.text('project_id')] ?? '',
                    ].where((s) => s.isNotEmpty).join(' · ')),
                    trailing: h.spendingMinor > 0 ? Text(formatMoney(h.spendingMinor, widget.locale)) : null,
                  ),
              ],
            ),
    );
  }
}

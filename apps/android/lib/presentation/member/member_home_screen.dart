import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/member_pass.dart';
import '../../l10n/app_text.dart';
import '../academic/routine_screen.dart';
import '../common/ui_kit.dart';
import '../documents/receipt_documents.dart';
import '../personal/personal_home_screen.dart';
import '../settings/settings_screen.dart';

/// Picks a shared member file. A seam so widget tests need no file system.
class MemberPassFiles {
  const MemberPassFiles._();

  static Future<String?> Function() pick = _pick;

  static void resetForTests() => pick = _pick;

  static Future<String?> _pick() async {
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null) return null;
    return utf8.decode(await file.readAsBytes(), allowMalformed: true);
  }
}

/// Home for someone who receives services: the organizations they belong to
/// (school, coaching centre, clinic, association, shop) and their own money.
class MemberHomeScreen extends StatefulWidget {
  const MemberHomeScreen({super.key, required this.services, this.locale = AppLocale.bangla, this.onLocaleChanged, this.clock});

  final AppServices services;
  final AppLocale locale;
  final ValueChanged<AppLocale>? onLocaleChanged;
  final DateTime Function()? clock;

  @override
  State<MemberHomeScreen> createState() => _MemberHomeScreenState();
}

class _MemberHomeScreenState extends State<MemberHomeScreen> {
  MemberPassBook? _book;

  String t(String key) => AppText.get(widget.locale, key);
  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final book = MemberPassBook.decode(await widget.services.keyValues.read(MemberPass.storageKey));
    if (mounted) setState(() => _book = book);
  }

  Future<void> _addFile() async {
    final messenger = ScaffoldMessenger.of(context);
    final raw = await MemberPassFiles.pick();
    if (raw == null) return;
    final pass = MemberPass.decode(raw);
    if (pass == null) {
      messenger.showSnackBar(SnackBar(content: Text(t('member_pass_bad_file'))));
      return;
    }
    final book = (_book ?? const MemberPassBook()).add(pass);
    await widget.services.keyValues.write(MemberPass.storageKey, book.encode());
    if (!mounted) return;
    setState(() => _book = book);
    messenger.showSnackBar(SnackBar(content: Text(t('member_pass_added').replaceFirst('{org}', pass.orgName))));
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('member_home_title')),
        actions: [
          IconButton(
            tooltip: t('settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => SettingsScreen(services: widget.services, locale: widget.locale, onLocaleChanged: widget.onLocaleChanged),
            )),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('member_pass_add'),
        onPressed: _addFile,
        icon: const Icon(Icons.file_open_outlined),
        label: Text(t('member_pass_open_file')),
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
                children: [
                  Card(
                    child: ListTile(
                      key: const Key('member_open_wallet'),
                      leading: const CircleAvatar(child: Icon(Icons.account_balance_wallet_outlined)),
                      title: Text(t('personal_title')),
                      subtitle: Text(t('member_wallet_sub')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => PersonalHomeScreen(services: widget.services, locale: widget.locale, onLocaleChanged: widget.onLocaleChanged),
                      )),
                    ),
                  ),
                  SectionHeading(t('member_my_orgs')),
                  if (book.passes.isEmpty)
                    EmptyState(icon: Icons.school_outlined, title: t('member_no_orgs'), message: t('member_no_orgs_hint')),
                  for (final p in book.passes)
                    Card(
                      child: ListTile(
                        key: Key('member_pass_${p.personId}'),
                        leading: CircleAvatar(child: Icon(_orgIcon(p.orgType))),
                        title: Text(p.orgName),
                        subtitle: Text([
                          p.personName,
                          if (p.groupName != null) p.groupName!,
                          t('member_updated').replaceFirst('{date}', formatDate(p.issuedAt, widget.locale)),
                        ].join(' · ')),
                        trailing: p.dueMinor(_now) > 0
                            ? Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                                Text(t('member_due'), style: Theme.of(context).textTheme.bodySmall),
                                Text(formatMoney(p.dueMinor(_now), widget.locale),
                                    style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600)),
                              ])
                            : const Icon(Icons.chevron_right),
                        onTap: () async {
                          final removed = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
                            builder: (_) => MemberPassScreen(pass: p, locale: widget.locale, now: _now),
                          ));
                          if (removed == true) {
                            final next = book.remove(p.key);
                            await widget.services.keyValues.write(MemberPass.storageKey, next.encode());
                            if (mounted) setState(() => _book = next);
                          }
                        },
                      ),
                    ),
                  const SizedBox(height: Space.md),
                  Card(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Padding(
                      padding: const EdgeInsets.all(Space.md),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Icon(Icons.qr_code_2_outlined),
                          const SizedBox(width: Space.sm),
                          Expanded(child: Text(t('member_join_code'), style: Theme.of(context).textTheme.titleSmall)),
                        ]),
                        const SizedBox(height: Space.xs),
                        Text(t('member_join_code_later'), style: Theme.of(context).textTheme.bodySmall),
                      ]),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Text(t('member_how_to_get'), style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
    );
  }
}

IconData _orgIcon(String type) => switch (type) {
      'healthcareInstitution' => Icons.local_hospital_outlined,
      'association' || 'nonprofit' => Icons.groups_outlined,
      'school' || 'college' || 'coaching' || 'trainingCenter' || 'institute' || 'institution' => Icons.school_outlined,
      _ => Icons.storefront_outlined,
    };

/// One organization's shared record: dues and payments, results, routine,
/// notices and appointments.
class MemberPassScreen extends StatelessWidget {
  const MemberPassScreen({super.key, required this.pass, required this.locale, required this.now});

  final MemberPass pass;
  final AppLocale locale;
  final DateTime now;

  String t(String key) => AppText.get(locale, key);

  @override
  Widget build(BuildContext context) {
    final student = pass.personKind == 'student';
    final patient = pass.personKind == 'patient';
    final tabs = <(String, Widget)>[
      (t('member_tab_fees'), _fees(context)),
      if (student) (t('member_tab_results'), _results(context)),
      if (student) (t('member_tab_routine'), _routine(context)),
      if (patient) (t('member_tab_appointments'), _appointments(context)),
      (t('member_tab_notices'), _notices(context)),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(pass.orgName),
          actions: [
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v != 'remove') return;
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(t('member_remove_q')),
                    content: Text(t('member_remove_body')),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('lms_remove'))),
                    ],
                  ),
                );
                if (ok == true && context.mounted) Navigator.of(context).pop(true);
              },
              itemBuilder: (_) => [PopupMenuItem(value: 'remove', child: Text(t('member_remove')))],
            ),
          ],
          bottom: TabBar(isScrollable: tabs.length > 3, tabs: [for (final tab in tabs) Tab(text: tab.$1)]),
        ),
        body: SafeArea(child: TabBarView(children: [for (final tab in tabs) tab.$2])),
      ),
    );
  }

  Widget _header(BuildContext context) => Card(
        child: ListTile(
          leading: CircleAvatar(child: Text(pass.personName.characters.first)),
          title: Text(pass.personName),
          subtitle: Text([
            if (pass.groupName != null) pass.groupName!,
            if (pass.identifier != null) '${t('identifier_${pass.personKind}')}: ${pass.identifier}',
            if (pass.orgPhone != null) pass.orgPhone!,
          ].join(' · ')),
        ),
      );

  Widget _fees(BuildContext context) {
    final due = pass.dueMinor(now);
    final lines = [
      for (final c in pass.charges) (c, false),
      for (final p in pass.payments) (p, true),
    ]..sort((a, b) => b.$1.at.compareTo(a.$1.at));
    return ListView(padding: const EdgeInsets.all(Space.md), children: [
      _header(context),
      ResponsiveGrid(children: [
        StatTile(
          icon: Icons.pending_actions_outlined,
          label: t('member_due'),
          value: formatMoney(due < 0 ? 0 : due, locale),
          emphasis: due > 0,
          valueColor: due > 0 ? Theme.of(context).colorScheme.error : null,
        ),
        StatTile(icon: Icons.task_alt, label: t('member_paid_total'), value: formatMoney(pass.paidMinor, locale)),
      ]),
      SectionHeading(t('member_history')),
      if (lines.isEmpty) Text(t('member_no_history')),
      for (final (m, paid) in lines)
        Card(
          child: ListTile(
            leading: Icon(paid ? Icons.receipt_long_outlined : Icons.request_quote_outlined),
            title: Text(m.purpose.isEmpty ? t(paid ? 'member_payment' : 'member_charge') : m.purpose),
            subtitle: Text([
              formatDate(m.at, locale),
              if (paid && m.receiptNo != null) '${t('receipt_no')}: ${receiptNumberText(m.receiptNo!, locale)}',
              if (!paid && m.dueAt != null && m.dueAt!.isAfter(now)) t('member_due_on').replaceFirst('{date}', formatDate(m.dueAt!, locale)),
            ].join(' · ')),
            trailing: Text(
              '${paid ? '' : '+'}${formatMoney(m.amountMinor, locale)}',
              style: TextStyle(fontWeight: FontWeight.w600, color: paid ? Theme.of(context).colorScheme.primary : null),
            ),
          ),
        ),
    ]);
  }

  Widget _results(BuildContext context) => ListView(padding: const EdgeInsets.all(Space.md), children: [
        if (pass.results.isEmpty) EmptyState(icon: Icons.grading_outlined, title: t('member_no_results')),
        for (final r in pass.results)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Space.md),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.exam, style: Theme.of(context).textTheme.titleMedium),
                Text(formatDate(r.heldOn, locale), style: Theme.of(context).textTheme.bodySmall),
                const Divider(),
                for (final s in r.subjects)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: Text(s.$1)),
                      Text('${formatMark(s.$2, locale)} / ${formatCount(s.$3, locale)}'),
                      const SizedBox(width: Space.md),
                      SizedBox(
                        width: 36,
                        child: Text(s.$4,
                            textAlign: TextAlign.end,
                            style: TextStyle(
                                fontWeight: FontWeight.w700, color: s.$4 == 'F' ? Theme.of(context).colorScheme.error : null)),
                      ),
                    ]),
                  ),
              ]),
            ),
          ),
      ]);

  Widget _routine(BuildContext context) {
    final days = <int, List<PassPeriod>>{};
    for (final p in pass.routine) {
      days.putIfAbsent(p.weekday, () => []).add(p);
    }
    const order = [DateTime.saturday, DateTime.sunday, DateTime.monday, DateTime.tuesday, DateTime.wednesday, DateTime.thursday, DateTime.friday];
    return ListView(padding: const EdgeInsets.all(Space.md), children: [
      if (pass.routine.isEmpty) EmptyState(icon: Icons.schedule_outlined, title: t('member_no_routine')),
      for (final d in order)
        if (days[d] != null) ...[
          SectionHeading(t('weekday_$d')),
          for (final p in days[d]!..sort((a, b) => a.startMinute.compareTo(b.startMinute)))
            Card(
              child: ListTile(
                leading: const Icon(Icons.schedule),
                title: Text(p.subject),
                subtitle: p.teacher == null ? null : Text(p.teacher!),
                trailing: Text('${minuteLabel(p.startMinute, locale)} – ${minuteLabel(p.endMinute, locale)}'),
              ),
            ),
        ],
    ]);
  }

  Widget _appointments(BuildContext context) => ListView(padding: const EdgeInsets.all(Space.md), children: [
        if (pass.appointments.isEmpty) EmptyState(icon: Icons.event_available_outlined, title: t('member_no_appointments')),
        for (final a in pass.appointments..sort())
          Card(
            child: ListTile(
              leading: const Icon(Icons.event_outlined),
              title: Text(formatDate(a, locale)),
              trailing: Text(formatTime(a, locale)),
            ),
          ),
      ]);

  Widget _notices(BuildContext context) {
    final list = [...pass.notices]..sort((a, b) => b.at.compareTo(a.at));
    return ListView(padding: const EdgeInsets.all(Space.md), children: [
      if (list.isEmpty) EmptyState(icon: Icons.campaign_outlined, title: t('member_no_notices')),
      for (final n in list)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(n.title, style: Theme.of(context).textTheme.titleMedium)),
                if (n.offFrom != null) Chip(label: Text(t('member_day_off')), visualDensity: VisualDensity.compact),
              ]),
              Text('${formatDate(n.at, locale)} · ${formatTime(n.at, locale)}', style: Theme.of(context).textTheme.bodySmall),
              if (n.offFrom != null && n.offTo != null)
                Text(n.offFrom == n.offTo
                    ? formatDate(n.offFrom!, locale)
                    : '${formatDate(n.offFrom!, locale)} – ${formatDate(n.offTo!, locale)}'),
              if (n.body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: Space.xs), child: Text(n.body)),
            ]),
          ),
        ),
    ]);
  }
}

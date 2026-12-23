import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import '../lms/lesson_media.dart';
import 'person_detail_screen.dart';

/// Everyone who owes money now, largest first, with one tap to remind each
/// or all of them through the phone's messages app.
class DuesListScreen extends StatefulWidget {
  const DuesListScreen({super.key, required this.services, required this.workspace, this.locale = AppLocale.bangla, this.clock});

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;
  final DateTime Function()? clock;

  @override
  State<DuesListScreen> createState() => _DuesListScreenState();
}

class _DuesListScreenState extends State<DuesListScreen> {
  List<(Person, int)>? _rows;
  Map<String, String> _groups = const {};

  String t(String key) => AppText.get(widget.locale, key);
  PersonKind get _kind => widget.workspace.personKind ?? PersonKind.member;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = widget.services.institution;
    final now = (widget.clock ?? DateTime.now)();
    final people = await repo.getPeople();
    final groups = await repo.getGroups();
    final rows = <(Person, int)>[];
    for (final p in people) {
      final due = (await repo.getLedger(p.id)).dueNowMinor(now);
      if (due > 0) rows.add((p, due));
    }
    rows.sort((a, b) => b.$2.compareTo(a.$2));
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _groups = {for (final g in groups) g.id: g.name};
    });
  }

  String _phone(Person p) => toLatinDigits(p.phone ?? '').replaceAll(RegExp(r'[^0-9+]'), '');

  Future<void> _sms(List<Person> to, String body) async {
    final messenger = ScaffoldMessenger.of(context);
    final numbers = [for (final p in to) if (_phone(p).isNotEmpty) _phone(p)];
    if (numbers.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(t('dues_no_phone'))));
      return;
    }
    final opened = await LessonMedia.openLink(Uri.parse('sms:${numbers.join(',')}?body=${Uri.encodeComponent(body)}'));
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(t('page_link_failed'))));
  }

  Future<String> _org() async => (await widget.services.repository.getProfile())?.name ?? '';

  Future<void> _remindOne(Person p, int due) async {
    final body = t('dues_remind_text')
        .replaceFirst('{org}', await _org())
        .replaceFirst('{name}', p.name)
        .replaceFirst('{amount}', formatMoney(due, widget.locale));
    await _sms([p], body);
  }

  Future<void> _remindAll() async {
    final rows = _rows ?? const [];
    final withPhone = rows.where((r) => _phone(r.$1).isNotEmpty).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('dues_remind_all')),
        content: Text(t('dues_remind_all_hint')
            .replaceFirst('{count}', formatCount(withPhone.length, widget.locale))
            .replaceFirst('{missing}', formatCount(rows.length - withPhone.length, widget.locale))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(key: const Key('dues_remind_all_yes'), onPressed: () => Navigator.pop(ctx, true), child: Text(t('dues_open_messages'))),
        ],
      ),
    );
    if (ok != true) return;
    await _sms([for (final r in withPhone) r.$1], t('dues_remind_all_text').replaceFirst('{org}', await _org()));
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final total = rows?.fold<int>(0, (s, r) => s + r.$2) ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(t('outstanding_${_kind.name}'))),
      body: rows == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  ResponsiveGrid(minTileWidth: 140, children: [
                    StatTile(
                      icon: Icons.pending_actions_outlined,
                      label: t('dues_total'),
                      value: formatMoney(total, widget.locale),
                      valueColor: total > 0 ? Theme.of(context).colorScheme.error : null,
                    ),
                    StatTile(icon: Icons.people_alt_outlined, label: t('dues_people'), value: formatCount(rows.length, widget.locale)),
                  ]),
                  if (rows.isEmpty) EmptyState(icon: Icons.check_circle_outline, title: t('nothing_outstanding')),
                  if (rows.isNotEmpty) ...[
                    const SizedBox(height: Space.sm),
                    OutlinedButton.icon(
                      key: const Key('dues_remind_all'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                      onPressed: _remindAll,
                      icon: const Icon(Icons.sms_outlined),
                      label: Text(t('dues_remind_all')),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                  for (final (p, due) in rows)
                    Card(
                      child: ListTile(
                        key: Key('dues_${p.id}'),
                        title: Text(p.name),
                        subtitle: Text([
                          if (p.identifier != null) p.identifier!,
                          if (p.groupId != null && _groups[p.groupId] != null) _groups[p.groupId]!,
                          if (p.phone != null) p.phone!,
                        ].join(' · ')),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(formatMoney(due, widget.locale), style: Theme.of(context).textTheme.titleSmall),
                          if (p.phone != null)
                            IconButton(
                              tooltip: t('dues_remind'),
                              icon: const Icon(Icons.sms_outlined),
                              onPressed: () => _remindOne(p, due),
                            ),
                        ]),
                        onTap: () async {
                          await Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => PersonDetailScreen(
                              services: widget.services,
                              workspace: widget.workspace,
                              personId: p.id,
                              locale: widget.locale,
                            ),
                          ));
                          await _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/academic_records.dart';
import '../../domain/models/change_entry.dart';
import '../../domain/models/holidays.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/models/org_records.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// One month at a glance: days off, classes from the routine, notices,
/// appointments, meetings and events, as fits the organization.
class InstitutionCalendarScreen extends StatefulWidget {
  const InstitutionCalendarScreen({super.key, required this.services, required this.workspace, this.locale = AppLocale.bangla, this.clock});

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;
  final DateTime Function()? clock;

  @override
  State<InstitutionCalendarScreen> createState() => _InstitutionCalendarScreenState();
}

class _InstitutionCalendarScreenState extends State<InstitutionCalendarScreen> {
  late DateTime _month;
  late DateTime _selected;
  HolidayBook _holidays = const HolidayBook();
  List<Notice> _notices = const [];
  List<RoutineSlot> _routine = const [];
  List<Appointment> _appointments = const [];
  List<OrgRecord> _org = const [];
  Map<String, String> _groups = const {};
  Map<String, String> _people = const {};
  bool _loading = true;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    final now = (widget.clock ?? DateTime.now)();
    _month = DateTime(now.year, now.month);
    _selected = DateTime(now.year, now.month, now.day);
    _load();
  }

  Future<void> _load() async {
    final w = widget.workspace;
    final services = widget.services;
    final groups = await services.institution.getGroups();
    final holidays = await services.holidays();
    final notices = w.has(WorkspaceModule.notices) ? await services.academic.getNotices() : const <Notice>[];
    final routine = <RoutineSlot>[];
    if (w.has(WorkspaceModule.routine)) {
      for (final g in groups) {
        routine.addAll(await services.academic.getRoutine(g.id));
      }
    }
    final from = DateTime(_month.year, _month.month);
    final to = DateTime(_month.year, _month.month + 1);
    final appointments =
        w.has(WorkspaceModule.appointments) ? await services.institution.getAppointments(from: from, to: to) : const <Appointment>[];
    final org = (w.has(WorkspaceModule.meetings) || w.has(WorkspaceModule.events))
        ? (await services.org.all()).where((r) => r.kind == OrgKind.meeting || r.kind == OrgKind.event).toList()
        : const <OrgRecord>[];
    final people = await services.institution.getPeople(includeArchived: true);
    if (!mounted) return;
    setState(() {
      _groups = {for (final g in groups) g.id: g.name};
      _people = {for (final p in people) p.id: p.name};
      _holidays = holidays;
      _notices = notices;
      _routine = routine;
      _appointments = appointments;
      _org = org;
      _loading = false;
    });
  }

  bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  List<Notice> _noticesOn(DateTime d) => _notices.where((n) => _same(n.publishedAt, d)).toList();
  List<Appointment> _appointmentsOn(DateTime d) => _appointments.where((a) => _same(a.scheduledAt, d)).toList();
  List<OrgRecord> _orgOn(DateTime d) => _org.where((r) => _same(r.date('on') ?? r.at, d)).toList();
  List<RoutineSlot> _classesOn(DateTime d) =>
      _holidays.on(d).isNotEmpty ? const [] : (_routine.where((s) => s.weekday == d.weekday).toList()..sort((a, b) => a.startMinute.compareTo(b.startMinute)));

  void _shift(int months) {
    setState(() {
      _month = DateTime(_month.year, _month.month + months);
      _loading = true;
    });
    _load();
  }

  Future<void> _addHoliday() async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final title = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('calendar_add_day_off')),
        content: TextField(
          key: const Key('calendar_day_off_title'),
          controller: title,
          autofocus: true,
          decoration: InputDecoration(labelText: t('calendar_day_off_reason'), hintText: t('calendar_day_off_example')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('cancel'))),
          FilledButton(key: const Key('calendar_day_off_save'), onPressed: () => Navigator.pop(ctx, title.text.trim()), child: Text(t('save'))),
        ],
      ),
    );
    title.dispose();
    if (name == null || name.isEmpty) return;
    final book = await widget.services.holidays();
    final h = Holiday(id: 'hol-${DateTime.now().microsecondsSinceEpoch}', title: name, from: _selected, to: _selected);
    await widget.services.saveHolidays(book.withHoliday(h));
    await widget.services.changes.added('holiday', h.id, label: name, fields: {'calendar_day_off_reason': name});
    await _load();
  }

  Future<void> _removeHoliday(Holiday h) async {
    if (!widget.services.session.canEdit) return;
    await widget.services.saveHolidays((await widget.services.holidays()).without(h.id));
    await widget.services.changes.action('holiday', h.id, ChangeAction.removed, label: h.title);
    await _load();
  }

  String _minutes(int m) => formatTime(DateTime(2000, 1, 1, m ~/ 60, m % 60), widget.locale);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final first = DateTime(_month.year, _month.month);
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    // Week starts on Saturday, as in Bangladesh.
    final lead = (first.weekday - DateTime.saturday) % 7;
    final weekdayKeys = [6, 7, 1, 2, 3, 4, 5];
    final holidays = _holidays.on(_selected);
    final classes = _classesOn(_selected);
    final notices = _noticesOn(_selected);
    final appts = _appointmentsOn(_selected);
    final org = _orgOn(_selected);
    return Scaffold(
      appBar: AppBar(title: Text(t('calendar_title'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('calendar_add_day_off'),
        onPressed: _addHoliday,
        icon: const Icon(Icons.event_busy_outlined),
        label: Text(t('calendar_add_day_off')),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 96),
          children: [
            Row(children: [
              IconButton(key: const Key('calendar_prev'), onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left)),
              Expanded(
                child: Text('${t('month_${_month.month}')} ${formatCount(_month.year, widget.locale).replaceAll(',', '')}',
                    textAlign: TextAlign.center, style: text.titleMedium),
              ),
              IconButton(key: const Key('calendar_next'), onPressed: () => _shift(1), icon: const Icon(Icons.chevron_right)),
            ]),
            Row(children: [
              for (final w in weekdayKeys)
                Expanded(child: Center(child: Text(t('weekday_short_$w'), style: text.labelSmall))),
            ]),
            const SizedBox(height: Space.xs),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 0.9,
              children: [
                for (var i = 0; i < lead; i++) const SizedBox(),
                for (var d = 1; d <= days; d++)
                  Builder(builder: (context) {
                    final day = DateTime(_month.year, _month.month, d);
                    final off = _holidays.on(day).isNotEmpty || day.weekday == DateTime.friday;
                    final selected = _same(day, _selected);
                    final hasNotice = _noticesOn(day).isNotEmpty;
                    final hasEvent = _appointmentsOn(day).isNotEmpty || _orgOn(day).isNotEmpty;
                    return InkWell(
                      key: Key('calendar_day_$d'),
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() => _selected = day),
                      child: Container(
                        margin: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: selected ? colors.primary : (_holidays.on(day).isNotEmpty ? colors.errorContainer : null),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text(
                            formatCount(d, widget.locale),
                            style: text.bodyMedium?.copyWith(
                              color: selected ? colors.onPrimary : (off ? colors.error : null),
                              fontWeight: selected ? FontWeight.w700 : null,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            if (hasNotice) _dot(selected ? colors.onPrimary : colors.tertiary),
                            if (hasEvent) _dot(selected ? colors.onPrimary : colors.primary),
                          ]),
                        ]),
                      ),
                    );
                  }),
              ],
            ),
            const SizedBox(height: Space.xs),
            Wrap(spacing: Space.md, children: [
              _legend(colors.errorContainer, t('calendar_legend_off')),
              _legend(colors.tertiary, t('calendar_legend_notice')),
              _legend(colors.primary, t('calendar_legend_event')),
            ]),
            SectionHeading(formatDate(_selected, widget.locale)),
            if (_loading) const LinearProgressIndicator(),
            for (final h in holidays)
              Card(
                color: colors.errorContainer,
                child: ListTile(
                  leading: const Icon(Icons.event_busy_outlined),
                  title: Text(h.title),
                  subtitle: Text(t('calendar_no_classes')),
                  trailing: h.noticeId == null
                      ? IconButton(tooltip: t('lms_remove'), icon: const Icon(Icons.close), onPressed: () => _removeHoliday(h))
                      : null,
                ),
              ),
            if (holidays.isEmpty && _selected.weekday == DateTime.friday && classes.isEmpty)
              Card(child: ListTile(leading: const Icon(Icons.weekend_outlined), title: Text(t('calendar_weekly_off')))),
            for (final c in classes)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.schedule),
                  title: Text(c.subject),
                  subtitle: Text([
                    '${_minutes(c.startMinute)}–${_minutes(c.endMinute)}',
                    _groups[c.groupId] ?? '',
                    if (c.teacher != null) c.teacher!,
                    if (c.room != null) c.room!,
                  ].where((x) => x.isNotEmpty).join(' · ')),
                ),
              ),
            for (final n in notices)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.campaign_outlined),
                  title: Text(n.title),
                  subtitle: Text('${formatTime(n.publishedAt, widget.locale)} · ${n.groupId == null ? t('notice_for_everyone') : (_groups[n.groupId] ?? '')}'),
                ),
              ),
            for (final a in appts)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.event_available_outlined),
                  title: Text(_people[a.personId] ?? ''),
                  subtitle: Text('${formatTime(a.scheduledAt, widget.locale)}${a.note == null ? '' : ' · ${a.note}'}'),
                ),
              ),
            for (final r in org)
              Card(
                child: ListTile(
                  leading: Icon(r.kind == OrgKind.meeting ? Icons.groups_2_outlined : Icons.celebration_outlined),
                  title: Text(r.text('title')),
                  subtitle: Text([r.text('time'), r.text('place')].where((x) => x.isNotEmpty).join(' · ')),
                ),
              ),
            if (!_loading && holidays.isEmpty && classes.isEmpty && notices.isEmpty && appts.isEmpty && org.isEmpty && _selected.weekday != DateTime.friday)
              Padding(
                padding: const EdgeInsets.all(Space.md),
                child: Text(t('calendar_nothing'), textAlign: TextAlign.center, style: text.bodySmall),
              ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(width: 6, height: 6, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: BoxDecoration(color: c, shape: BoxShape.circle));

  Widget _legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ]);
}

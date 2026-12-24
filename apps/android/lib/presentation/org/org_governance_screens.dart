import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/document_style.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/models/org_records.dart';
import '../../l10n/app_text.dart';
import '../common/document_kit.dart';
import '../common/ui_kit.dart';
import 'org_form.dart';
import 'org_support.dart';

/// Meetings: the notice, who came, the minutes and what was decided.
class MeetingsScreen extends StatefulWidget {
  const MeetingsScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<MeetingsScreen> createState() => _MeetingsScreenState();
}

class _MeetingsScreenState extends State<MeetingsScreen> {
  List<OrgRecord>? _meetings;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await widget.services.org.all(kind: OrgKind.meeting);
    if (mounted) setState(() => _meetings = m);
  }

  @override
  Widget build(BuildContext context) {
    final list = _meetings;
    return Scaffold(
      appBar: AppBar(title: Text(t('module_meetings'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('meeting_add'),
        onPressed: () async {
          if (await editMeeting(context, widget.services, widget.locale, null)) await _load();
        },
        icon: const Icon(Icons.add),
        label: Text(t('meeting_new')),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                if (list.isEmpty) OrgEmpty(icon: Icons.groups_2_outlined, title: t('meeting_none'), hint: t('meeting_hint')),
                for (final m in list)
                  ListTile(
                    key: Key('meeting_${m.id}'),
                    leading: const Icon(Icons.groups_2_outlined),
                    title: Text(m.text('title')),
                    subtitle: Text([
                      formatDate(m.date('on') ?? m.at, widget.locale),
                      if (m.maybe('place') != null) m.text('place'),
                      t(m.maybe('minutes') == null ? 'meeting_minutes_missing' : 'meeting_minutes_done'),
                    ].join(' · ')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => MeetingDetailScreen(services: widget.services, locale: widget.locale, meeting: m),
                      ));
                      await _load();
                    },
                  ),
              ],
            ),
    );
  }
}

Future<bool> editMeeting(BuildContext context, AppServices services, AppLocale locale, OrgRecord? existing) async {
  String t(String key) => AppText.get(locale, key);
  if (existing != null && !services.session.canEdit) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
    return false;
  }
  final v = await showOrgForm(context, locale: locale, title: t(existing == null ? 'meeting_new' : 'meeting_edit'), fields: [
    OrgField('title', t('meeting_title'), required: true, initial: existing?.text('title')),
    OrgField('on', t('event_date'), type: OrgFieldType.date, required: true, initial: existing?.text('on')),
    OrgField('time', t('event_time'), initial: existing?.text('time')),
    OrgField('place', t('event_place'), initial: existing?.text('place')),
    OrgField('agenda', t('meeting_agenda'), type: OrgFieldType.multiline, initial: existing?.text('agenda')),
    OrgField('chair', t('meeting_chair'), initial: existing?.text('chair')),
  ]);
  if (v == null) return false;
  final record = OrgRecord(
    id: existing?.id ?? newLocalId('meeting'),
    kind: OrgKind.meeting,
    at: existing?.at ?? DateTime.now(),
    data: {
      ...?existing?.data,
      'title': v['title'],
      'on': v['on'],
      'time': orNull(v['time']),
      'place': orNull(v['place']),
      'agenda': orNull(v['agenda']),
      'chair': orNull(v['chair']),
    },
  );
  await saveOrgRecord(services, record, label: record.text('title'), before: existing, fields: (r) => _meetingFields(r, locale));
  return true;
}

Map<String, String> _meetingFields(OrgRecord r, AppLocale locale) => {
      'meeting_title': r.text('title'),
      'event_date': r.date('on') == null ? '' : formatDate(r.date('on')!, locale),
      'event_place': r.text('place'),
      'meeting_agenda': r.text('agenda'),
      'meeting_present': formatCount(r.ids('present').length, locale),
      'meeting_minutes': r.text('minutes'),
      'meeting_decisions': r.text('decisions'),
    };

class MeetingDetailScreen extends StatefulWidget {
  const MeetingDetailScreen({super.key, required this.services, required this.meeting, this.locale = AppLocale.bangla});

  final AppServices services;
  final OrgRecord meeting;
  final AppLocale locale;

  @override
  State<MeetingDetailScreen> createState() => _MeetingDetailScreenState();
}

class _MeetingDetailScreenState extends State<MeetingDetailScreen> {
  late OrgRecord _meeting = widget.meeting;
  List<Person>? _members;
  late Set<String> _present = _meeting.ids('present').toSet();
  late final _minutes = TextEditingController(text: _meeting.text('minutes'));
  late final _decisions = TextEditingController(text: _meeting.text('decisions'));

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    widget.services.institution.getPeople().then((p) {
      if (mounted) setState(() => _members = p);
    });
  }

  @override
  void dispose() {
    _minutes.dispose();
    _decisions.dispose();
    super.dispose();
  }

  bool get _hadMinutes => widget.meeting.maybe('minutes') != null;

  Future<void> _save() async {
    if (_hadMinutes && !widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final before = _meeting;
    final record = _meeting.copyWith(data: {
      ..._meeting.data,
      'present': _present.toList(),
      'minutes': orNull(_minutes.text),
      'decisions': orNull(_decisions.text),
    });
    final messenger = ScaffoldMessenger.of(context);
    await saveOrgRecord(widget.services, record,
        label: record.text('title'), before: before, fields: (r) => _meetingFields(r, widget.locale));
    if (!mounted) return;
    setState(() => _meeting = record);
    messenger.showSnackBar(SnackBar(content: Text(t('meeting_saved'))));
  }

  void _print({required bool minutes}) {
    final meeting = _meeting.copyWith(data: {
      ..._meeting.data,
      'present': _present.toList(),
      'minutes': orNull(_minutes.text),
      'decisions': orNull(_decisions.text),
    });
    final names = [for (final p in _members ?? const <Person>[]) if (_present.contains(p.id)) p.name];
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: widget.services,
        locale: widget.locale,
        title: t(minutes ? 'meeting_minutes' : 'meeting_notice'),
        filename: minutes ? 'minutes' : 'meeting_notice',
        build: (doc) => MeetingPage(doc: doc, meeting: meeting, minutes: minutes, present: names),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final members = _members;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_meeting.text('title')),
        actions: [
          IconButton(
            key: const Key('meeting_calendar'),
            tooltip: t('google_calendar_add'),
            icon: const Icon(Icons.edit_calendar_outlined),
            onPressed: () => openInGoogleCalendar(context, widget.locale,
                title: _meeting.text('title'),
                on: _meeting.date('on') ?? _meeting.at,
                details: [if (_meeting.maybe('time') != null) _meeting.text('time'), if (_meeting.maybe('agenda') != null) _meeting.text('agenda')].join('\n'),
                place: _meeting.maybe('place')),
          ),
          IconButton(
            key: const Key('meeting_notice'),
            tooltip: t('meeting_notice'),
            icon: const Icon(Icons.campaign_outlined),
            onPressed: () => _print(minutes: false),
          ),
          if (widget.services.session.canEdit)
            IconButton(
              key: const Key('meeting_edit'),
              tooltip: t('edit_details'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final saved = await editMeeting(context, widget.services, widget.locale, _meeting);
                if (!saved) return;
                final fresh = await widget.services.org.byId(_meeting.id);
                if (fresh != null && mounted) setState(() => _meeting = fresh);
              },
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            Text([
              formatDate(_meeting.date('on') ?? _meeting.at, widget.locale),
              if (_meeting.maybe('time') != null) _meeting.text('time'),
              if (_meeting.maybe('place') != null) _meeting.text('place'),
            ].join(' · ')),
            if (_meeting.maybe('agenda') != null) ...[
              const SizedBox(height: Space.sm),
              Text(t('meeting_agenda'), style: text.titleSmall),
              Text(_meeting.text('agenda')),
            ],
            const SizedBox(height: Space.md),
            Text(
              '${t('meeting_present')} (${formatCount(_present.length, widget.locale)}/${formatCount(members?.length ?? 0, widget.locale)})',
              style: text.titleMedium,
            ),
            if (members == null) const LinearProgressIndicator(),
            if (members != null && members.isEmpty) Text(t('meeting_no_members')),
            for (final p in members ?? const <Person>[])
              CheckboxListTile(
                key: Key('meeting_present_${p.id}'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(p.name),
                subtitle: p.identifier == null ? null : Text(p.identifier!),
                value: _present.contains(p.id),
                onChanged: (v) => setState(() {
                  _present = {..._present};
                  if (v == true) {
                    _present.add(p.id);
                  } else {
                    _present.remove(p.id);
                  }
                }),
              ),
            const SizedBox(height: Space.md),
            TextField(
              key: const Key('meeting_minutes'),
              controller: _minutes,
              minLines: 4,
              maxLines: 14,
              decoration: InputDecoration(labelText: t('meeting_minutes'), alignLabelWithHint: true),
            ),
            const SizedBox(height: Space.sm),
            TextField(
              key: const Key('meeting_decisions'),
              controller: _decisions,
              minLines: 3,
              maxLines: 10,
              decoration: InputDecoration(labelText: t('meeting_decisions'), helperText: t('meeting_decisions_hint'), alignLabelWithHint: true),
            ),
            const SizedBox(height: Space.lg),
            FilledButton(key: const Key('meeting_save'), onPressed: _save, child: Text(t('save'))),
            const SizedBox(height: Space.sm),
            OutlinedButton.icon(
              key: const Key('meeting_print_minutes'),
              onPressed: () => _print(minutes: true),
              icon: const Icon(Icons.description_outlined),
              label: Text(t('meeting_minutes_print')),
            ),
          ],
        ),
      ),
    );
  }
}

/// A meeting notice, or its minutes with who came and what was decided.
class MeetingPage extends StatelessWidget {
  const MeetingPage({super.key, required this.doc, required this.meeting, required this.minutes, this.present = const []});

  final DocumentContext doc;
  final OrgRecord meeting;
  final bool minutes;
  final List<String> present;

  @override
  Widget build(BuildContext context) {
    final on = meeting.date('on') ?? meeting.at;
    final decisions = meeting.text('decisions').split('\n').where((l) => l.trim().isNotEmpty).toList();
    return _framedPage(
      doc,
      [
          DocumentTitle(doc, doc.t(minutes ? 'meeting_minutes' : 'meeting_notice')),
          const SizedBox(height: 12),
          DocumentFacts([
            (doc.t('meeting_title'), meeting.text('title')),
            (doc.t('event_date'), formatDate(on, doc.locale)),
            if (meeting.maybe('time') != null) (doc.t('event_time'), meeting.text('time')),
            if (meeting.maybe('place') != null) (doc.t('event_place'), meeting.text('place')),
            if (meeting.maybe('chair') != null) (doc.t('meeting_chair'), meeting.text('chair')),
            if (minutes) (doc.t('meeting_present'), formatCount(present.length, doc.locale)),
          ]),
          const SizedBox(height: 12),
          if (meeting.maybe('agenda') != null) ...[
            Text(doc.t('meeting_agenda'), style: paperText(12, weight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(meeting.text('agenda'), style: paperText(11)),
            const SizedBox(height: 12),
          ],
          if (!minutes) Text(doc.t('meeting_notice_body'), style: paperText(11)),
          if (minutes) ...[
            if (meeting.maybe('minutes') != null) ...[
              Text(doc.t('meeting_minutes'), style: paperText(12, weight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(meeting.text('minutes'), style: paperText(11), textAlign: TextAlign.justify),
              const SizedBox(height: 12),
            ],
            if (decisions.isNotEmpty) ...[
              Text(doc.t('meeting_decisions'), style: paperText(12, weight: FontWeight.w700)),
              const SizedBox(height: 4),
              for (final (i, d) in decisions.indexed)
                Text('${formatCount(i + 1, doc.locale)}. ${d.trim()}', style: paperText(11)),
              const SizedBox(height: 12),
            ],
            if (present.isNotEmpty) ...[
              Text(doc.t('meeting_present'), style: paperText(12, weight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(present.join(', '), style: paperText(10.5)),
            ],
          ],
          const Spacer(),
          DocumentSignatures(doc, minutes ? [doc.t('meeting_chair'), doc.t('meeting_secretary')] : [doc.t('meeting_secretary')]),
          DocumentFooter(doc),
      ],
    );
  }
}

/// A framed printed page: the letterhead, then [body] with page margins.
Widget _framedPage(DocumentContext doc, List<Widget> body) {
  final modern = doc.style.template == DocumentTemplate.modern;
  return DocumentFrame(
    doc: doc,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: modern ? EdgeInsets.zero : const EdgeInsets.fromLTRB(32, 26, 32, 0),
          child: DocumentLetterhead(doc),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(36, 12, 36, 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
          ),
        ),
      ],
    ),
  );
}

/// Committee posts and who holds them, current and past.
class CommitteeScreen extends StatefulWidget {
  const CommitteeScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<CommitteeScreen> createState() => _CommitteeScreenState();
}

class _CommitteeScreenState extends State<CommitteeScreen> {
  List<OrgRecord>? _posts;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final posts = await widget.services.org.all(kind: OrgKind.committeePost);
    if (mounted) setState(() => _posts = posts);
  }

  Future<void> _edit([OrgRecord? existing]) async {
    if (existing != null && !widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final members = await memberOptions(widget.services, widget.locale, allowNone: false);
    if (!mounted) return;
    final v = await showOrgForm(context, locale: widget.locale, title: t(existing == null ? 'committee_new' : 'committee_edit'), fields: [
      OrgField('post', t('committee_post'), required: true, initial: existing?.text('post')),
      OrgField('person_id', t('committee_member'), type: OrgFieldType.choice, options: members, required: true, initial: existing?.text('person_id')),
      OrgField('from_on', t('committee_from'), type: OrgFieldType.date, required: true, initial: existing?.text('from_on') ?? DateTime.now().toIso8601String()),
      OrgField('to_on', t('committee_to'), type: OrgFieldType.date, initial: existing?.text('to_on')),
      OrgField('order', t('committee_order'), type: OrgFieldType.number, initial: existing?.data['order']?.toString()),
    ]);
    if (v == null) return;
    final record = OrgRecord(
      id: existing?.id ?? newLocalId('post'),
      kind: OrgKind.committeePost,
      at: existing?.at ?? DateTime.now(),
      data: {
        'post': v['post'],
        'person_id': v['person_id'],
        'name': members[v['person_id']]?.replaceAll(RegExp(r' \(.*\)$'), '') ?? '',
        'from_on': v['from_on'],
        'to_on': orNull(v['to_on']),
        'order': int.tryParse(v['order'] ?? ''),
      },
    );
    await saveOrgRecord(widget.services, record, label: '${record.text('post')}: ${record.text('name')}', before: existing, fields: (r) => {
          'committee_post': r.text('post'),
          'committee_member': r.text('name'),
          'committee_from': r.date('from_on') == null ? '' : formatDate(r.date('from_on')!, widget.locale),
          'committee_to': r.date('to_on') == null ? '' : formatDate(r.date('to_on')!, widget.locale),
        });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = _posts;
    final today = DateTime.now();
    final current = list == null ? <OrgRecord>[] : (currentCommittee(list, today).toList()..sort(_byOrder));
    final past = [for (final p in list ?? const <OrgRecord>[]) if (!current.contains(p)) p];
    Widget tile(OrgRecord p) => ListTile(
          key: Key('committee_${p.id}'),
          leading: const Icon(Icons.how_to_reg_outlined),
          title: Text(p.text('post')),
          subtitle: Text([
            p.text('name'),
            [
              if (p.date('from_on') != null) formatDate(p.date('from_on')!, widget.locale),
              p.date('to_on') == null ? t('committee_now') : formatDate(p.date('to_on')!, widget.locale),
            ].join(' – '),
          ].join(' · ')),
          onTap: () => _edit(p),
        );
    return Scaffold(
      appBar: AppBar(title: Text(t('module_committee'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('committee_add'),
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(t('committee_new')),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                if (list.isEmpty) OrgEmpty(icon: Icons.how_to_reg_outlined, title: t('committee_none'), hint: t('committee_hint')),
                if (current.isNotEmpty) ListTile(title: Text(t('committee_current'), style: Theme.of(context).textTheme.titleMedium)),
                for (final p in current) tile(p),
                if (past.isNotEmpty) ListTile(title: Text(t('committee_past'), style: Theme.of(context).textTheme.titleMedium)),
                for (final p in past) tile(p),
              ],
            ),
    );
  }

  static int _byOrder(OrgRecord a, OrgRecord b) {
    final x = a.data['order'] is int ? a.data['order'] as int : 999;
    final y = b.data['order'] is int ? b.data['order'] as int : 999;
    return x.compareTo(y);
  }
}

/// Elections: posts, candidates, recorded votes and results.
class ElectionsScreen extends StatefulWidget {
  const ElectionsScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<ElectionsScreen> createState() => _ElectionsScreenState();
}

class _ElectionsScreenState extends State<ElectionsScreen> {
  List<OrgRecord>? _elections;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final e = await widget.services.org.all(kind: OrgKind.election);
    if (mounted) setState(() => _elections = e);
  }

  Future<void> _add() async {
    final v = await showOrgForm(context, locale: widget.locale, title: t('election_new'), fields: [
      OrgField('title', t('election_title'), required: true),
      OrgField('on', t('event_date'), type: OrgFieldType.date, required: true),
      OrgField('posts', t('election_posts'), type: OrgFieldType.multiline, required: true),
      OrgField('term_to', t('election_term_to'), type: OrgFieldType.date),
    ]);
    if (v == null) return;
    final posts = [
      for (final line in v['posts']!.split('\n'))
        if (line.trim().isNotEmpty) ElectionPost(post: line.trim()).toJson(),
    ];
    final record = OrgRecord(
      id: newLocalId('election'),
      kind: OrgKind.election,
      at: DateTime.now(),
      data: {'title': v['title'], 'on': v['on'], 'term_to': orNull(v['term_to']), 'posts': posts, 'published': false},
    );
    await saveOrgRecord(widget.services, record, label: record.text('title'), fields: (r) => {
          'election_title': r.text('title'),
          'election_posts': electionPosts(r).map((p) => p.post).join(', '),
        });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = _elections;
    return Scaffold(
      appBar: AppBar(title: Text(t('module_elections'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('election_add'),
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(t('election_new')),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                if (list.isEmpty) OrgEmpty(icon: Icons.how_to_vote_outlined, title: t('election_none'), hint: t('election_hint')),
                for (final e in list)
                  ListTile(
                    key: Key('election_${e.id}'),
                    leading: const Icon(Icons.how_to_vote_outlined),
                    title: Text(e.text('title')),
                    subtitle: Text([
                      formatDate(e.date('on') ?? e.at, widget.locale),
                      t(e.data['published'] == true ? 'election_published' : 'election_open'),
                    ].join(' · ')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => ElectionDetailScreen(services: widget.services, locale: widget.locale, election: e),
                      ));
                      await _load();
                    },
                  ),
              ],
            ),
    );
  }
}

class ElectionDetailScreen extends StatefulWidget {
  const ElectionDetailScreen({super.key, required this.services, required this.election, this.locale = AppLocale.bangla});

  final AppServices services;
  final OrgRecord election;
  final AppLocale locale;

  @override
  State<ElectionDetailScreen> createState() => _ElectionDetailScreenState();
}

class _ElectionDetailScreenState extends State<ElectionDetailScreen> {
  late OrgRecord _election = widget.election;

  String t(String key) => AppText.get(widget.locale, key);
  bool get _published => _election.data['published'] == true;

  Future<void> _store(List<ElectionPost> posts, {bool? published}) async {
    final before = _election;
    final record = _election.copyWith(data: {
      ..._election.data,
      'posts': [for (final p in posts) p.toJson()],
      'published': published ?? _published,
    });
    await saveOrgRecord(widget.services, record, label: record.text('title'), before: before, fields: (r) => {
          for (final p in electionPosts(r))
            p.post: p.candidates.map((c) => '${c.name} ${formatCount(c.votes, widget.locale)}').join(', '),
          'election_status': t(r.data['published'] == true ? 'election_published' : 'election_open'),
        });
    if (mounted) setState(() => _election = record);
  }

  Future<void> _addCandidate(int index) async {
    final members = await memberOptions(widget.services, widget.locale);
    if (!mounted) return;
    final v = await showOrgForm(context, locale: widget.locale, title: t('election_candidate_new'), fields: [
      OrgField('person_id', t('donation_member'), type: OrgFieldType.choice, options: members),
      OrgField('name', t('election_candidate_name')),
    ]);
    if (v == null) return;
    final name = orNull(v['name']) ?? (v['person_id']!.isEmpty ? null : members[v['person_id']]!.replaceAll(RegExp(r' \(.*\)$'), ''));
    if (name == null) return;
    final posts = electionPosts(_election);
    posts[index] = ElectionPost(
      post: posts[index].post,
      candidates: [...posts[index].candidates, Candidate(name: name, personId: orNull(v['person_id']))],
    );
    await _store(posts);
  }

  Future<void> _votes(int postIndex, int candidateIndex) async {
    final posts = electionPosts(_election);
    final c = posts[postIndex].candidates[candidateIndex];
    final v = await showOrgForm(context, locale: widget.locale, title: c.name, fields: [
      OrgField('votes', t('election_votes'), type: OrgFieldType.number, required: false, initial: '${c.votes}'),
    ]);
    if (v == null) return;
    final candidates = [...posts[postIndex].candidates];
    candidates[candidateIndex] = Candidate(name: c.name, personId: c.personId, votes: int.tryParse(v['votes'] ?? '') ?? 0);
    posts[postIndex] = ElectionPost(post: posts[postIndex].post, candidates: candidates);
    await _store(posts);
  }

  Future<void> _publish() async {
    final posts = electionPosts(_election);
    final undecided = posts.where((p) => p.winner == null).map((p) => p.post).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('election_publish')),
        content: Text(undecided.isEmpty
            ? t('election_publish_confirm')
            : t('election_publish_undecided').replaceFirst('{posts}', undecided.join(', '))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(key: const Key('election_publish_yes'), onPressed: () => Navigator.pop(ctx, true), child: Text(t('election_publish'))),
        ],
      ),
    );
    if (ok != true) return;
    await _store(posts, published: true);
    // Winners become the committee for the new term.
    final from = _election.date('on') ?? DateTime.now();
    for (final (i, p) in posts.indexed) {
      final w = p.winner;
      if (w == null) continue;
      final post = OrgRecord(
        id: '${_election.id}:post:$i',
        kind: OrgKind.committeePost,
        at: DateTime.now(),
        data: {
          'post': p.post,
          'person_id': w.personId,
          'name': w.name,
          'from_on': DateTime(from.year, from.month, from.day).toIso8601String(),
          'to_on': _election.maybe('term_to'),
          'order': i + 1,
          'election_id': _election.id,
        },
      );
      await saveOrgRecord(widget.services, post, label: '${p.post}: ${w.name}', fields: (r) => {
            'committee_post': r.text('post'),
            'committee_member': r.text('name'),
          });
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('election_published_done'))));
  }

  void _print() => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PrintableScreen(
          services: widget.services,
          locale: widget.locale,
          title: t('election_result'),
          filename: 'election_result',
          build: (doc) => ElectionResultPage(doc: doc, election: _election),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final posts = electionPosts(_election);
    final text = Theme.of(context).textTheme;
    final canChange = !_published && widget.services.session.canEdit;
    return Scaffold(
      appBar: AppBar(
        title: Text(_election.text('title')),
        actions: [
          IconButton(key: const Key('election_print'), tooltip: t('election_result'), icon: const Icon(Icons.description_outlined), onPressed: _print),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            Text(formatDate(_election.date('on') ?? _election.at, widget.locale)),
            if (_published) Text(t('election_locked'), style: text.bodySmall),
            for (final (pi, p) in posts.indexed)
              Card(
                margin: const EdgeInsets.only(top: Space.md),
                child: Padding(
                  padding: const EdgeInsets.all(Space.sm),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(child: Text(p.post, style: text.titleMedium)),
                      if (canChange)
                        TextButton.icon(
                          key: Key('election_add_candidate_$pi'),
                          onPressed: () => _addCandidate(pi),
                          icon: const Icon(Icons.person_add_alt),
                          label: Text(t('election_candidate_new')),
                        ),
                    ]),
                    if (p.candidates.isEmpty) Text(t('election_no_candidates'), style: text.bodySmall),
                    for (final (ci, c) in p.candidates.indexed)
                      ListTile(
                        key: Key('election_candidate_${pi}_$ci'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(p.winner == c ? Icons.emoji_events : Icons.person_outline,
                            color: p.winner == c ? Theme.of(context).colorScheme.primary : null),
                        title: Text(c.name),
                        trailing: Text(t('election_vote_count').replaceFirst('{count}', formatCount(c.votes, widget.locale))),
                        onTap: canChange ? () => _votes(pi, ci) : null,
                      ),
                  ]),
                ),
              ),
            const SizedBox(height: Space.lg),
            if (canChange)
              FilledButton.icon(
                key: const Key('election_publish'),
                onPressed: posts.any((p) => p.candidates.isNotEmpty) ? _publish : null,
                icon: const Icon(Icons.verified_outlined),
                label: Text(t('election_publish')),
              ),
          ],
        ),
      ),
    );
  }
}

/// The printed result of an election.
class ElectionResultPage extends StatelessWidget {
  const ElectionResultPage({super.key, required this.doc, required this.election});

  final DocumentContext doc;
  final OrgRecord election;

  @override
  Widget build(BuildContext context) {
    final posts = electionPosts(election);
    return _framedPage(doc, [
        DocumentTitle(doc, doc.t('election_result')),
        const SizedBox(height: 12),
        DocumentFacts([
          (doc.t('election_title'), election.text('title')),
          (doc.t('event_date'), formatDate(election.date('on') ?? election.at, doc.locale)),
        ]),
        const SizedBox(height: 12),
        DocumentTable(
          doc: doc,
          headers: [doc.t('committee_post'), doc.t('election_candidate_name'), doc.t('election_votes'), doc.t('election_winner')],
          flex: const [4, 5, 2, 3],
          numeric: const {2},
          rows: [
            for (final p in posts)
              for (final c in p.candidates)
                [p.post, c.name, formatCount(c.votes, doc.locale), p.winner == c ? doc.t('election_elected') : ''],
          ],
        ),
        const Spacer(),
        DocumentSignatures(doc, [doc.t('election_officer'), doc.t('meeting_secretary')]),
        DocumentFooter(doc),
      ]);
  }
}

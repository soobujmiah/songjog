import 'package:flutter/material.dart';

import '../../domain/models/change_entry.dart';

import '../../app/app_services.dart';
import '../../domain/models/academic_records.dart';
import '../../domain/models/institution_records.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// Notices for everyone or for one class. Pinned notices stay on top.
class NoticeBoardScreen extends StatefulWidget {
  const NoticeBoardScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<NoticeBoardScreen> createState() => _NoticeBoardScreenState();
}

class _NoticeBoardScreenState extends State<NoticeBoardScreen> {
  List<Notice> _notices = const [];
  Map<String, String> _groupNames = const {};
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
      final notices = await widget.services.academic.getNotices();
      final groups = await widget.services.institution.getGroups();
      if (!mounted) return;
      setState(() {
        _notices = notices;
        _groupNames = {for (final g in groups) g.id: g.name};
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

  Future<void> _edit([Notice? existing]) async {
    if (existing != null && !widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppText.get(widget.locale, 'staff_cannot_edit'))));
      return;
    }
    final groups = await widget.services.institution.getGroups();
    if (!mounted) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => NoticeFormScreen(
          services: widget.services,
          locale: widget.locale,
          groups: groups,
          existing: existing,
        ),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _remove(Notice notice) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('notice_remove_title')),
        content: Text(notice.title),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(t('notice_remove'))),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.services.academic.removeNotice(notice.id);
    await widget.services.changes.action('notice', notice.id, ChangeAction.removed,
        label: notice.title, fields: snapshot({'notice_title': notice.title, 'notice_body': notice.body}));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_failed) {
      body = LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load);
    } else if (_notices.isEmpty) {
      body = EmptyState(icon: Icons.campaign_outlined, title: t('notices_empty'), message: t('notices_empty_hint'));
    } else {
      body = ListView.separated(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
        itemCount: _notices.length,
        separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
        itemBuilder: (context, index) {
          final notice = _notices[index];
          final audience = notice.groupId == null
              ? t('notice_for_everyone')
              : (_groupNames[notice.groupId] ?? t('notice_for_everyone'));
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (notice.pinned) ...[
                        Icon(Icons.push_pin, size: 18, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: Space.xs),
                      ],
                      Expanded(child: Text(notice.title, style: text.titleMedium)),
                      PopupMenuButton<String>(
                        tooltip: t('more_actions'),
                        onSelected: (value) => value == 'edit' ? _edit(notice) : _remove(notice),
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'edit', child: Text(t('edit'))),
                          PopupMenuItem(value: 'remove', child: Text(t('notice_remove'))),
                        ],
                      ),
                    ],
                  ),
                  Text('${formatDate(notice.publishedAt, widget.locale)} · $audience', style: text.bodySmall),
                  const SizedBox(height: Space.sm),
                  Text(notice.body),
                ],
              ),
            ),
          );
        },
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('notices'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(t('notice_new')),
      ),
      body: SafeArea(child: body),
    );
  }
}

class NoticeFormScreen extends StatefulWidget {
  const NoticeFormScreen({
    super.key,
    required this.services,
    required this.groups,
    this.existing,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final List<PersonGroup> groups;
  final Notice? existing;
  final AppLocale locale;

  @override
  State<NoticeFormScreen> createState() => _NoticeFormScreenState();
}

class _NoticeFormScreenState extends State<NoticeFormScreen> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _body = TextEditingController(text: widget.existing?.body ?? '');
  late String? _groupId = widget.existing?.groupId;
  late bool _pinned = widget.existing?.pinned ?? false;
  bool _saving = false;

  String t(String key) => AppText.get(widget.locale, key);
  bool get _valid => _title.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
    _body.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_valid || _saving) return;
    setState(() => _saving = true);
    try {
      final notice = Notice(
        id: widget.existing?.id ?? newLocalId('notice'),
        title: _title.text.trim(),
        body: _body.text.trim(),
        publishedAt: widget.existing?.publishedAt ?? DateTime.now(),
        groupId: _groupId,
        pinned: _pinned,
      );
      await widget.services.academic.saveNotice(notice);
      Map<String, String> fields(Notice n) => snapshot({'notice_title': n.title, 'notice_body': n.body});
      final old = widget.existing;
      if (old == null) {
        await widget.services.changes.added('notice', notice.id, label: notice.title, fields: fields(notice));
      } else {
        await widget.services.changes.edited('notice', notice.id, label: notice.title, before: fields(old), after: fields(notice));
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final groupKnown = _groupId == null || widget.groups.any((g) => g.id == _groupId);
    return Scaffold(
      appBar: AppBar(title: Text(t(widget.existing == null ? 'notice_new' : 'notice_edit'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            TextField(
              controller: _title,
              decoration: InputDecoration(labelText: t('notice_title'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _body,
              minLines: 4,
              maxLines: 10,
              decoration: InputDecoration(labelText: t('notice_body'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            DropdownButtonFormField<String?>(
              initialValue: groupKnown ? _groupId : null,
              decoration: InputDecoration(labelText: t('notice_audience'), border: const OutlineInputBorder()),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(t('notice_for_everyone'))),
                for (final g in widget.groups) DropdownMenuItem<String?>(value: g.id, child: Text(g.name)),
              ],
              onChanged: (value) => setState(() => _groupId = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('notice_pin')),
              value: _pinned,
              onChanged: (value) => setState(() => _pinned = value),
            ),
            const SizedBox(height: Space.md),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _valid && !_saving ? _save : null,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

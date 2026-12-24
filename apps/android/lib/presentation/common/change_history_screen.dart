import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/change_entry.dart';
import '../../l10n/app_text.dart';
import 'ui_kit.dart';

/// The change log: every addition, edit, archive and removal, newest first.
/// With [entity] and [entityId], one record's history.
class ChangeHistoryScreen extends StatefulWidget {
  const ChangeHistoryScreen({
    super.key,
    required this.services,
    this.entity,
    this.entityId,
    this.title,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final String? entity;
  final String? entityId;
  final String? title;
  final AppLocale locale;

  @override
  State<ChangeHistoryScreen> createState() => _ChangeHistoryScreenState();
}

class _ChangeHistoryScreenState extends State<ChangeHistoryScreen> {
  late final Future<List<ChangeEntry>> _entries =
      widget.services.changeLog.entries(entity: widget.entity, entityId: widget.entityId);

  String t(String key) => AppText.get(widget.locale, key);
  String _label(String key) => AppText.values[widget.locale]!.containsKey(key) ? t(key) : key;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? t('change_history'))),
      body: SafeArea(
        child: FutureBuilder<List<ChangeEntry>>(
          future: _entries,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) return Center(child: Text(t('list_load_failed')));
            final entries = snapshot.data!;
            if (entries.isEmpty) {
              return EmptyState(icon: Icons.history, title: t('change_history_empty'), message: t('change_history_hint'));
            }
            return ListView.separated(
              padding: const EdgeInsets.all(Space.md),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const Divider(height: Space.lg),
              itemBuilder: (context, i) {
                final e = entries[i];
                final heading = [
                  t('change_${e.action.name}'),
                  if (widget.entityId == null) _label('entity_${e.entity}'),
                  if (widget.entityId == null && e.label != null) e.label!,
                ].join(' · ');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(heading, style: text.titleSmall),
                    Text('${formatDate(e.at, widget.locale)} ${formatTime(e.at, widget.locale)}', style: text.bodySmall),
                    if (e.action == ChangeAction.edited)
                      for (final (field, from, to) in e.changes)
                        Padding(
                          padding: const EdgeInsets.only(top: Space.xs),
                          child: Text('${_label(field)}: ${from ?? '—'} → ${to ?? '—'}'),
                        ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

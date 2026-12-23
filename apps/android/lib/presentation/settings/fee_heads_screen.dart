import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// The heads money is taken or charged under (admission, exam fee and so
/// on), in the organization's own words.
class FeeHeadsScreen extends StatefulWidget {
  const FeeHeadsScreen({super.key, required this.services, required this.kind, this.locale = AppLocale.bangla});

  final AppServices services;
  final PersonKind kind;
  final AppLocale locale;

  @override
  State<FeeHeadsScreen> createState() => _FeeHeadsScreenState();
}

class _FeeHeadsScreenState extends State<FeeHeadsScreen> {
  List<String>? _heads;
  final _new = TextEditingController();

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    widget.services.feeHeads(widget.kind, widget.locale).then((h) {
      if (mounted) setState(() => _heads = [...h]);
    });
  }

  @override
  void dispose() {
    _new.dispose();
    super.dispose();
  }

  Future<void> _save(List<String>? heads) async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final before = (await widget.services.feeHeads(widget.kind, widget.locale)).join(', ');
    await widget.services.saveFeeHeads(heads);
    final after = await widget.services.feeHeads(widget.kind, widget.locale);
    await widget.services.changes.edited('fee_heads', 'fee_heads', label: t('fee_heads_title'), before: {'fee_heads_title': before}, after: {'fee_heads_title': after.join(', ')});
    if (mounted) setState(() => _heads = [...after]);
  }

  void _add() {
    final name = _new.text.trim();
    if (name.isEmpty || _heads!.contains(name)) return;
    _new.clear();
    _save([..._heads!, name]);
  }

  @override
  Widget build(BuildContext context) {
    final heads = _heads;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('fee_heads_title')),
        actions: [
          TextButton(onPressed: () => _save(null), child: Text(t('fee_heads_reset'))),
        ],
      ),
      body: heads == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  Text(t('fee_heads_hint')),
                  const SizedBox(height: Space.md),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        key: const Key('fee_head_new'),
                        controller: _new,
                        onSubmitted: (_) => _add(),
                        decoration: InputDecoration(labelText: t('fee_heads_new'), border: const OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    FilledButton(key: const Key('fee_head_add'), onPressed: _add, child: Text(t('add'))),
                  ]),
                  const SizedBox(height: Space.md),
                  ReorderableListView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    onReorderItem: (from, to) {
                      final list = [...heads];
                      list.insert(to, list.removeAt(from));
                      _save(list);
                    },
                    children: [
                      for (final h in heads)
                        Card(
                          key: ValueKey(h),
                          child: ListTile(
                            title: Text(h),
                            trailing: IconButton(
                              tooltip: t('lms_remove'),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: heads.length <= 1 ? null : () => _save(heads.where((x) => x != h).toList()),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}

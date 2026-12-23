import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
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
  Map<String, int> _prices = const {};
  final _new = TextEditingController();

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    () async {
      final h = await widget.services.feeHeads(widget.kind, widget.locale);
      final p = await widget.services.feePrices();
      if (mounted) {
        setState(() {
          _heads = [...h];
          _prices = p;
        });
      }
    }();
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

  Future<void> _price(String head) async {
    final box = TextEditingController(text: _prices[head] == null ? '' : minorToTaka(_prices[head]!));
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(head),
        content: TextField(
          key: const Key('fee_head_price'),
          controller: box,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: t('fee_heads_price'), helperText: t('fee_heads_price_hint')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('cancel'))),
          FilledButton(key: const Key('fee_head_price_save'), onPressed: () => Navigator.pop(ctx, box.text.trim()), child: Text(t('save'))),
        ],
      ),
    );
    box.dispose();
    if (value == null || !mounted) return;
    int? amount;
    if (value.isNotEmpty) {
      try {
        amount = takaToMinor(value);
      } on FormatException {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('amount_invalid'))));
        return;
      }
    }
    final prices = {..._prices}..remove(head);
    if (amount != null && amount > 0) prices[head] = amount;
    await widget.services.saveFeePrices(prices);
    await widget.services.changes.edited('fee_heads', 'fee_prices', label: head,
        before: {'fee_heads_price': _prices[head] == null ? '' : formatMoney(_prices[head]!, widget.locale)},
        after: {'fee_heads_price': prices[head] == null ? '' : formatMoney(prices[head]!, widget.locale)});
    if (mounted) setState(() => _prices = prices);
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
                            subtitle: Text(_prices[h] == null ? t('fee_heads_no_price') : formatMoney(_prices[h]!, widget.locale)),
                            onTap: () => _price(h),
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

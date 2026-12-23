import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/cash/cash_close_service.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/cash_close.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// End of the day: what should be in the drawer, what is, and the gap.
/// Each count is kept; a recount adds a new one and the newest counts.
class CashCloseScreen extends StatefulWidget {
  const CashCloseScreen({super.key, required this.services, this.locale = AppLocale.bangla, this.today});

  final AppServices services;
  final AppLocale locale;

  /// For tests; defaults to now.
  final DateTime? today;

  @override
  State<CashCloseScreen> createState() => _CashCloseScreenState();
}

class _CashCloseScreenState extends State<CashCloseScreen> {
  final _opening = TextEditingController();
  final _counted = TextEditingController();
  final _note = TextEditingController();
  late DateTime _day = widget.today ?? DateTime.now();
  CashDay? _summary;
  List<CashClose> _history = const [];
  bool _saving = false;

  String t(String key) => AppText.get(widget.locale, key);
  String money(int minor) => formatMoney(minor, widget.locale);
  CashCloseService get _service => widget.services.cashClose;

  @override
  void initState() {
    super.initState();
    _opening.addListener(_refresh);
    _counted.addListener(_refresh);
    _load();
  }

  @override
  void dispose() {
    _opening.dispose();
    _counted.dispose();
    _note.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  Future<void> _load() async {
    final summary = await _service.dayFor(_day);
    final history = await _service.history();
    if (!mounted) return;
    _opening.text = minorToTaka(summary.suggestedOpeningMinor);
    _counted.text = summary.lastClose == null ? '' : minorToTaka(summary.lastClose!.countedMinor);
    _note.text = summary.lastClose?.note ?? '';
    setState(() {
      _summary = summary;
      _history = history;
    });
  }

  int? _amount(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    try {
      final value = takaToMinor(text);
      return value < 0 ? null : value;
    } on FormatException {
      return null;
    }
  }

  void _shift(int days) {
    final next = _day.add(Duration(days: days));
    final today = widget.today ?? DateTime.now();
    if (next.isAfter(today)) return;
    setState(() => _day = next);
    _load();
  }

  Future<void> _save() async {
    final opening = _amount(_opening);
    final counted = _amount(_counted);
    if (opening == null || counted == null || _saving) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('cash_enter_amounts'))));
      return;
    }
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final close = await _service.close(day: _day, openingMinor: opening, countedMinor: counted, note: _note.text);
    if (!mounted) return;
    setState(() => _saving = false);
    messenger.showSnackBar(SnackBar(content: Text(_differenceText(close.differenceMinor))));
    await _load();
  }

  String _differenceText(int difference) {
    if (difference == 0) return t('cash_matches');
    final key = difference > 0 ? 'cash_over' : 'cash_short';
    return t(key).replaceFirst('{amount}', money(difference.abs()));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final summary = _summary;
    final today = widget.today ?? DateTime.now();
    final isToday = sameDay(_day, today);
    return Scaffold(
      appBar: AppBar(title: Text(t('cash_close_title'))),
      body: SafeArea(
        child: summary == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: t('day_previous'),
                        onPressed: () => _shift(-1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Text(
                          isToday ? t('cash_today') : formatDate(_day, widget.locale),
                          textAlign: TextAlign.center,
                          style: text.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: t('day_next'),
                        onPressed: isToday ? null : () => _shift(1),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    key: const Key('cash_opening'),
                    controller: _opening,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: t('cash_opening'),
                      helperText: t('cash_opening_hint'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  _line(t('cash_in'), summary.cashInMinor, Icons.south_west, scheme.primary),
                  _line(t('cash_out'), summary.cashOutMinor, Icons.north_east, scheme.error),
                  const Divider(),
                  Builder(builder: (context) {
                    final opening = _amount(_opening) ?? 0;
                    final expected = opening + summary.cashInMinor - summary.cashOutMinor;
                    return _line(t('cash_expected'), expected, Icons.account_balance_wallet_outlined, null,
                        key: const Key('cash_expected_value'), strong: true);
                  }),
                  const SizedBox(height: Space.md),
                  TextField(
                    key: const Key('cash_counted'),
                    controller: _counted,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: t('cash_counted'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  Builder(builder: (context) {
                    final counted = _amount(_counted);
                    if (counted == null) return const SizedBox(height: Space.sm);
                    final expected = (_amount(_opening) ?? 0) + summary.cashInMinor - summary.cashOutMinor;
                    final difference = counted - expected;
                    final color = difference == 0 ? scheme.primary : (difference > 0 ? scheme.tertiary : scheme.error);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.sm),
                      child: Text(
                        _differenceText(difference),
                        key: const Key('cash_difference'),
                        style: text.titleSmall?.copyWith(color: color),
                      ),
                    );
                  }),
                  TextField(
                    key: const Key('cash_note'),
                    controller: _note,
                    maxLength: 200,
                    decoration: InputDecoration(
                      labelText: t('cash_note'),
                      helperText: t('cash_note_hint'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  FilledButton.icon(
                    key: const Key('cash_save'),
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.lock_clock_outlined),
                    label: Text(summary.lastClose == null ? t('cash_close_button') : t('cash_recount_button')),
                  ),
                  if (summary.lastClose != null) ...[
                    const SizedBox(height: Space.xs),
                    Text(
                      t('cash_last_count')
                          .replaceFirst('{time}', formatTime(summary.lastClose!.closedAt, widget.locale)),
                      style: text.bodySmall,
                    ),
                  ],
                  if (_history.isNotEmpty) ...[
                    const SizedBox(height: Space.lg),
                    Text(t('cash_history'), style: text.titleMedium),
                    const SizedBox(height: Space.sm),
                    for (final close in _history.take(30))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(formatDate(close.day, widget.locale)),
                        subtitle: Text('${t('cash_counted')}: ${money(close.countedMinor)}'),
                        trailing: Text(
                          close.differenceMinor == 0
                              ? t('cash_matches_short')
                              : '${close.differenceMinor > 0 ? '+' : '−'}${money(close.differenceMinor.abs())}',
                          style: TextStyle(
                            color: close.differenceMinor < 0 ? scheme.error : null,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _line(String label, int minor, IconData icon, Color? color, {Key? key, bool strong = false}) {
    final style = strong ? Theme.of(context).textTheme.titleMedium : Theme.of(context).textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(label, style: style)),
          Text(money(minor), key: key, style: style),
        ],
      ),
    );
  }
}

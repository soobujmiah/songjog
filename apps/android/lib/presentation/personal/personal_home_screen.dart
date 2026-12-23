import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/app_theme.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/change_entry.dart';
import '../../domain/models/personal_book.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import '../settings/settings_screen.dart';

String _newId(String p) => '$p-${DateTime.now().microsecondsSinceEpoch}';

IconData accountIcon(String icon) => switch (icon) {
      'mobile' => Icons.phone_android,
      'bank' => Icons.account_balance_outlined,
      'card' => Icons.credit_card,
      _ => Icons.payments_outlined,
    };

/// The personal money book: what is in each account, this month's income and
/// spending, budgets, money lent and borrowed, and savings goals. It only
/// keeps records; no money moves.
class PersonalHomeScreen extends StatefulWidget {
  const PersonalHomeScreen({super.key, required this.services, this.locale = AppLocale.bangla, this.onLocaleChanged, this.clock});

  final AppServices services;
  final AppLocale locale;
  final ValueChanged<AppLocale>? onLocaleChanged;
  final DateTime Function()? clock;

  @override
  State<PersonalHomeScreen> createState() => _PersonalHomeScreenState();
}

class _PersonalHomeScreenState extends State<PersonalHomeScreen> {
  PersonalBook? _book;
  int _tab = 0;
  late DateTime _month;
  late AppLocale _locale = widget.locale;

  String t(String key) => AppText.get(_locale, key);
  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    final now = _now();
    _month = DateTime(now.year, now.month);
    widget.services.localeChanges.addListener(_onLocale);
    _load();
  }

  @override
  void dispose() {
    widget.services.localeChanges.removeListener(_onLocale);
    super.dispose();
  }

  void _onLocale() {
    if (mounted) setState(() => _locale = widget.services.currentLocale);
  }

  Future<void> _load() async {
    var book = await widget.services.personalBook();
    if (book.accounts.isEmpty) {
      book = book.copyWith(accounts: [
        MoneyAccount(id: 'cash', name: t('pacc_cash')),
        MoneyAccount(id: 'mobile', name: t('pacc_mobile'), icon: 'mobile'),
        MoneyAccount(id: 'bank', name: t('pacc_bank'), icon: 'bank'),
      ]);
      await widget.services.savePersonalBook(book);
    }
    final applied = book.applyRecurring(_now());
    if (!identical(applied, book)) {
      await widget.services.savePersonalBook(applied);
      book = applied;
    }
    if (mounted) setState(() => _book = book);
  }

  Future<void> _save(PersonalBook book) async {
    await widget.services.savePersonalBook(book);
    if (mounted) setState(() => _book = book);
  }

  List<String> get _expenseCats => _book?.expenseCategories ?? [for (final k in defaultExpenseCategoryKeys) t(k)];
  List<String> get _incomeCats => _book?.incomeCategories ?? [for (final k in defaultIncomeCategoryKeys) t(k)];

  Future<void> _entry({MoneyKind kind = MoneyKind.expense, MoneyEntry? existing}) async {
    final book = _book!;
    final saved = await Navigator.of(context).push<MoneyEntry>(MaterialPageRoute<MoneyEntry>(
      builder: (_) => MoneyEntryForm(
        locale: _locale,
        accounts: book.accounts.where((a) => !a.archived).toList(),
        expenseCategories: _expenseCats,
        incomeCategories: _incomeCats,
        kind: existing?.kind ?? kind,
        existing: existing,
        now: _now(),
      ),
    ));
    if (saved == null) return;
    final entries = [...book.entries.where((e) => e.id != saved.id), saved];
    await _save(book.copyWith(entries: entries));
    await widget.services.changes.added('money_entry', saved.id,
        label: saved.category.isEmpty ? t('pkind_${saved.kind.name}') : saved.category,
        fields: {'amount': formatMoney(saved.amountMinor, _locale)});
  }

  Future<void> _removeEntry(MoneyEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('pentry_remove')),
        content: Text('${e.category} · ${formatMoney(e.amountMinor, _locale)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('lms_remove'))),
        ],
      ),
    );
    if (ok != true) return;
    await _save(_book!.copyWith(entries: _book!.entries.where((x) => x.id != e.id).toList()));
    await widget.services.changes
        .action('money_entry', e.id, ChangeAction.removed, label: e.category, fields: {'amount': formatMoney(e.amountMinor, _locale)});
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('personal_title')),
        actions: [
          IconButton(
            key: const Key('personal_settings'),
            tooltip: t('settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => SettingsScreen(services: widget.services, locale: _locale, onLocaleChanged: widget.onLocaleChanged),
              ));
              await _load();
            },
          ),
        ],
      ),
      floatingActionButton: book == null || _tab > 1
          ? null
          : FloatingActionButton.extended(
              key: const Key('personal_add'),
              onPressed: () => _entry(),
              icon: const Icon(Icons.add),
              label: Text(t('pentry_new')),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.account_balance_wallet_outlined), label: t('ptab_home')),
          NavigationDestination(icon: const Icon(Icons.receipt_long_outlined), label: t('ptab_entries')),
          NavigationDestination(icon: const Icon(Icons.pie_chart_outline), label: t('ptab_budget')),
          NavigationDestination(icon: const Icon(Icons.handshake_outlined), label: t('ptab_debts')),
          NavigationDestination(icon: const Icon(Icons.savings_outlined), label: t('ptab_goals')),
        ],
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: switch (_tab) {
                0 => _home(book),
                1 => _entries(book),
                2 => _budgets(book),
                3 => _debts(book),
                _ => _goals(book),
              },
            ),
    );
  }

  String _year(int year) => _locale == AppLocale.bangla ? toBanglaDigits('$year') : '$year';

  Widget _monthBar() => Row(children: [
        IconButton(
          key: const Key('pmonth_prev'),
          onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text('${t('month_${_month.month}')} ${_year(_month.year)}',
              textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        ),
        IconButton(
          key: const Key('pmonth_next'),
          onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
          icon: const Icon(Icons.chevron_right),
        ),
      ]);

  Widget _home(PersonalBook book) {
    final income = book.incomeIn(_month);
    final expense = book.expenseIn(_month);
    final colors = Theme.of(context).colorScheme;
    final byCat = book.expenseByCategory(_month);
    final owedToMe = book.debts.where((d) => d.lent && !d.settled).fold(0, (s, d) => s + d.leftMinor);
    final iOwe = book.debts.where((d) => !d.lent && !d.settled).fold(0, (s, d) => s + d.leftMinor);
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 96),
      children: [
        ResponsiveGrid(children: [
          StatTile(
            icon: Icons.account_balance_wallet_outlined,
            label: t('ptotal_balance'),
            value: formatMoney(book.totalBalance, _locale),
            emphasis: true,
          ),
          StatTile(icon: Icons.south_west, label: t('pincome_month'), value: formatMoney(income, _locale)),
          StatTile(icon: Icons.north_east, label: t('pexpense_month'), value: formatMoney(expense, _locale)),
          StatTile(
            icon: Icons.balance,
            label: t('pleft_month'),
            value: formatMoney(income - expense, _locale),
            valueColor: income - expense < 0 ? colors.error : null,
          ),
          StatTile(
            icon: Icons.call_received,
            label: t('powed_to_me'),
            value: formatMoney(owedToMe, _locale),
            onTap: () => setState(() => _tab = 3),
          ),
          StatTile(
            icon: Icons.call_made,
            label: t('pi_owe'),
            value: formatMoney(iOwe, _locale),
            onTap: () => setState(() => _tab = 3),
          ),
        ]),
        SectionHeading(
          t('paccounts'),
          action: TextButton.icon(
            key: const Key('paccount_add'),
            onPressed: () => _account(book),
            icon: const Icon(Icons.add),
            label: Text(t('add')),
          ),
        ),
        for (final a in book.accounts.where((a) => !a.archived))
          Card(
            child: ListTile(
              key: Key('paccount_${a.id}'),
              leading: CircleAvatar(child: Icon(accountIcon(a.icon))),
              title: Text(a.name),
              trailing: Text(formatMoney(book.balanceOf(a.id), _locale), style: Theme.of(context).textTheme.titleSmall),
              onTap: () => _account(book, a),
            ),
          ),
        const SizedBox(height: Space.sm),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('ptransfer'),
              onPressed: () => _entry(kind: MoneyKind.transfer),
              icon: const Icon(Icons.swap_horiz),
              label: Text(t('pkind_transfer')),
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('pincome_add'),
              onPressed: () => _entry(kind: MoneyKind.income),
              icon: const Icon(Icons.south_west),
              label: Text(t('pkind_income')),
            ),
          ),
        ]),
        SectionHeading(t('pspending_where')),
        _monthBar(),
        if (byCat.isEmpty) Padding(padding: const EdgeInsets.all(Space.md), child: Text(t('pno_spending'), textAlign: TextAlign.center)),
        for (final e in byCat.entries) _shareRow(e.key, e.value, expense, book.budgets[e.key]),
        SectionHeading(
          t('precurring'),
          action: TextButton.icon(
            key: const Key('precurring_add'),
            onPressed: () => _recurring(book),
            icon: const Icon(Icons.add),
            label: Text(t('add')),
          ),
        ),
        if (book.recurring.isEmpty) Text(t('precurring_hint'), style: Theme.of(context).textTheme.bodySmall),
        for (final r in book.recurring)
          Card(
            child: ListTile(
              leading: Icon(r.kind == MoneyKind.income ? Icons.south_west : Icons.event_repeat),
              title: Text(r.category),
              subtitle: Text(t('precurring_every').replaceFirst('{day}', _year(r.day))),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(formatMoney(r.amountMinor, _locale)),
                IconButton(
                  tooltip: t('lms_remove'),
                  icon: const Icon(Icons.close),
                  onPressed: () => _save(book.copyWith(recurring: book.recurring.where((x) => x.id != r.id).toList())),
                ),
              ]),
            ),
          ),
      ],
    );
  }

  Widget _shareRow(String label, int amount, int total, int? budget) {
    final over = budget != null && amount > budget;
    final error = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label)),
          Text(formatMoney(amount, _locale), style: TextStyle(color: over ? error : null, fontWeight: FontWeight.w600)),
          if (budget != null) Text(' / ${formatMoney(budget, _locale)}', style: Theme.of(context).textTheme.bodySmall),
        ]),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: budget != null ? (amount / budget).clamp(0, 1).toDouble() : (total == 0 ? 0 : amount / total),
          color: over ? error : null,
        ),
        if (over)
          Text(t('pbudget_over').replaceFirst('{amount}', formatMoney(amount - budget, _locale)),
              style: TextStyle(color: error, fontSize: 12)),
      ]),
    );
  }

  Widget _entries(PersonalBook book) {
    final list = book.inMonth(_month).toList()..sort((a, b) => b.at.compareTo(a.at));
    String accountName(String? id) => book.accounts.where((a) => a.id == id).firstOrNull?.name ?? '';
    final positive = StatusColors.of(context).positive;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 96),
      children: [
        _monthBar(),
        if (list.isEmpty) EmptyState(icon: Icons.receipt_long_outlined, title: t('pno_entries'), message: t('pno_entries_hint')),
        for (final e in list)
          Card(
            child: ListTile(
              key: Key('pentry_${e.id}'),
              leading: CircleAvatar(
                child: Icon(switch (e.kind) {
                  MoneyKind.income => Icons.south_west,
                  MoneyKind.expense => Icons.north_east,
                  MoneyKind.transfer => Icons.swap_horiz,
                }),
              ),
              title: Text(e.kind == MoneyKind.transfer
                  ? t('ptransfer_between').replaceFirst('{from}', accountName(e.accountId)).replaceFirst('{to}', accountName(e.toAccountId))
                  : e.category),
              subtitle: Text([
                formatDate(e.at, _locale),
                if (e.kind != MoneyKind.transfer) accountName(e.accountId),
                if (e.note != null) e.note!,
              ].join(' · ')),
              trailing: Text(
                '${e.kind == MoneyKind.income ? '+' : e.kind == MoneyKind.expense ? '-' : ''}${formatMoney(e.amountMinor, _locale)}',
                style: TextStyle(fontWeight: FontWeight.w600, color: e.kind == MoneyKind.income ? positive : null),
              ),
              onTap: () => _entry(existing: e),
              onLongPress: () => _removeEntry(e),
            ),
          ),
        if (list.isNotEmpty)
          Padding(padding: const EdgeInsets.all(Space.sm), child: Text(t('pentry_hold_hint'), style: Theme.of(context).textTheme.bodySmall)),
      ],
    );
  }

  Widget _budgets(PersonalBook book) {
    final spent = book.expenseByCategory(_month);
    return ListView(
      padding: const EdgeInsets.all(Space.md),
      children: [
        Text(t('pbudget_hint'), style: Theme.of(context).textTheme.bodySmall),
        _monthBar(),
        for (final c in _expenseCats)
          Card(
            child: InkWell(
              key: Key('pbudget_$c'),
              onTap: () => _setBudget(book, c),
              child: Padding(
                padding: const EdgeInsets.all(Space.md),
                child: book.budgets[c] == null
                    ? Row(children: [
                        Expanded(child: Text(c)),
                        if ((spent[c] ?? 0) > 0) Text(formatMoney(spent[c]!, _locale)),
                        const SizedBox(width: Space.sm),
                        Text(t('pbudget_set'), style: Theme.of(context).textTheme.bodySmall),
                      ])
                    : _shareRow(c, spent[c] ?? 0, 0, book.budgets[c]),
              ),
            ),
          ),
      ],
    );
  }

  Widget _debts(PersonalBook book) {
    final open = book.debts.where((d) => !d.settled).toList();
    final done = book.debts.where((d) => d.settled).toList();
    Widget tile(Debt d) => Card(
          child: ListTile(
            key: Key('pdebt_${d.id}'),
            leading: CircleAvatar(child: Icon(d.lent ? Icons.call_made : Icons.call_received)),
            title: Text(d.person),
            subtitle: Text([
              d.lent ? t('pdebt_lent') : t('pdebt_borrowed'),
              formatDate(d.at, _locale),
              if (d.dueOn != null) t('pdebt_due').replaceFirst('{date}', formatDate(d.dueOn!, _locale)),
              if (d.note != null) d.note!,
            ].join(' · ')),
            trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(formatMoney(d.settled ? d.amountMinor : d.leftMinor, _locale), style: const TextStyle(fontWeight: FontWeight.w600)),
              if (d.paidMinor > 0 && !d.settled)
                Text(t('pdebt_of').replaceFirst('{total}', formatMoney(d.amountMinor, _locale)), style: Theme.of(context).textTheme.bodySmall),
            ]),
            onTap: d.settled ? null : () => _repay(book, d),
          ),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
      children: [
        Row(children: [
          Expanded(
            child: FilledButton.tonalIcon(
              key: const Key('pdebt_lend'),
              onPressed: () => _debt(book, true),
              icon: const Icon(Icons.call_made),
              label: Text(t('pdebt_new_lent')),
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: FilledButton.tonalIcon(
              key: const Key('pdebt_borrow'),
              onPressed: () => _debt(book, false),
              icon: const Icon(Icons.call_received),
              label: Text(t('pdebt_new_borrowed')),
            ),
          ),
        ]),
        const SizedBox(height: Space.sm),
        if (open.isEmpty) EmptyState(icon: Icons.handshake_outlined, title: t('pdebt_none')),
        for (final d in open) tile(d),
        if (open.isNotEmpty)
          Padding(padding: const EdgeInsets.all(Space.sm), child: Text(t('pdebt_tap_hint'), style: Theme.of(context).textTheme.bodySmall)),
        if (done.isNotEmpty) ...[SectionHeading(t('pdebt_settled')), for (final d in done) tile(d)],
      ],
    );
  }

  Widget _goals(PersonalBook book) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
      children: [
        FilledButton.tonalIcon(
          key: const Key('pgoal_add'),
          onPressed: () => _goal(book),
          icon: const Icon(Icons.flag_outlined),
          label: Text(t('pgoal_new')),
        ),
        const SizedBox(height: Space.sm),
        if (book.goals.isEmpty) EmptyState(icon: Icons.savings_outlined, title: t('pgoal_none'), message: t('pgoal_hint')),
        for (final g in book.goals)
          Card(
            child: InkWell(
              key: Key('pgoal_${g.id}'),
              onTap: () => _saveToGoal(book, g),
              child: Padding(
                padding: const EdgeInsets.all(Space.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(g.name, style: Theme.of(context).textTheme.titleMedium)),
                    Text('${formatMoney(g.savedMinor, _locale)} / ${formatMoney(g.targetMinor, _locale)}'),
                  ]),
                  const SizedBox(height: Space.xs),
                  LinearProgressIndicator(value: g.targetMinor == 0 ? 0 : (g.savedMinor / g.targetMinor).clamp(0, 1).toDouble()),
                  if (g.by != null)
                    Text(t('pgoal_by').replaceFirst('{date}', formatDate(g.by!, _locale)), style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
            ),
          ),
      ],
    );
  }

  Future<int?> _askAmount(String title, {String? initial, String? hint}) async {
    final box = TextEditingController(text: initial ?? '');
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          key: const Key('pamount_box'),
          controller: box,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(prefixText: _locale == AppLocale.bangla ? '৳ ' : 'BDT ', helperText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('cancel'))),
          FilledButton(key: const Key('pamount_save'), onPressed: () => Navigator.pop(ctx, box.text.trim()), child: Text(t('save'))),
        ],
      ),
    );
    box.dispose();
    if (v == null) return null;
    if (v.isEmpty) return 0;
    try {
      return takaToMinor(v);
    } on FormatException {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('amount_invalid'))));
      return null;
    }
  }

  Future<void> _setBudget(PersonalBook book, String category) async {
    final v = await _askAmount(category,
        initial: book.budgets[category] == null ? null : minorToTaka(book.budgets[category]!), hint: t('pbudget_box_hint'));
    if (v == null) return;
    final budgets = {...book.budgets}..remove(category);
    if (v > 0) budgets[category] = v;
    await _save(book.copyWith(budgets: budgets));
  }

  Future<void> _account(PersonalBook book, [MoneyAccount? existing]) async {
    final result = await showDialog<MoneyAccount>(context: context, builder: (_) => _AccountDialog(locale: _locale, existing: existing));
    if (result == null) return;
    final list = [...book.accounts.where((a) => a.id != result.id), result];
    await _save(book.copyWith(accounts: list));
  }

  Future<void> _recurring(PersonalBook book) async {
    final r = await Navigator.of(context).push<RecurringMoney>(MaterialPageRoute<RecurringMoney>(
      builder: (_) => _RecurringForm(
        locale: _locale,
        accounts: book.accounts.where((a) => !a.archived).toList(),
        expenseCategories: _expenseCats,
        incomeCategories: _incomeCats,
      ),
    ));
    if (r == null) return;
    await _save(book.copyWith(recurring: [...book.recurring, r]).applyRecurring(_now()));
  }

  Future<void> _debt(PersonalBook book, bool lent) async {
    final d = await showDialog<Debt>(context: context, builder: (_) => _DebtDialog(locale: _locale, lent: lent, now: _now()));
    if (d == null) return;
    await _save(book.copyWith(debts: [...book.debts, d]));
  }

  Future<void> _repay(PersonalBook book, Debt d) async {
    final v = await _askAmount(t(d.lent ? 'pdebt_got_back' : 'pdebt_paid_back'), initial: minorToTaka(d.leftMinor));
    if (v == null || v <= 0) return;
    final updated = d.withPaid((d.paidMinor + v).clamp(0, d.amountMinor));
    await _save(book.copyWith(debts: [for (final x in book.debts) x.id == d.id ? updated : x]));
  }

  Future<void> _goal(PersonalBook book) async {
    final g = await showDialog<SavingsGoal>(context: context, builder: (_) => _GoalDialog(locale: _locale));
    if (g == null) return;
    await _save(book.copyWith(goals: [...book.goals, g]));
  }

  Future<void> _saveToGoal(PersonalBook book, SavingsGoal g) async {
    final v = await _askAmount(t('pgoal_add_money').replaceFirst('{name}', g.name));
    if (v == null || v <= 0) return;
    await _save(book.copyWith(goals: [for (final x in book.goals) x.id == g.id ? x.withSaved(x.savedMinor + v) : x]));
  }
}

/// Adds or changes one income, expense or transfer.
class MoneyEntryForm extends StatefulWidget {
  const MoneyEntryForm({
    super.key,
    required this.locale,
    required this.accounts,
    required this.expenseCategories,
    required this.incomeCategories,
    required this.kind,
    required this.now,
    this.existing,
  });

  final AppLocale locale;
  final List<MoneyAccount> accounts;
  final List<String> expenseCategories;
  final List<String> incomeCategories;
  final MoneyKind kind;
  final DateTime now;
  final MoneyEntry? existing;

  @override
  State<MoneyEntryForm> createState() => _MoneyEntryFormState();
}

class _MoneyEntryFormState extends State<MoneyEntryForm> {
  late MoneyKind _kind = widget.kind;
  late final _amount = TextEditingController(text: widget.existing == null ? '' : minorToTaka(widget.existing!.amountMinor));
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  late String _category = widget.existing?.category ?? '';
  late String _account = widget.existing?.accountId ?? widget.accounts.first.id;
  late String? _to = widget.existing?.toAccountId ?? (widget.accounts.length > 1 ? widget.accounts[1].id : null);
  late DateTime _at = widget.existing?.at ?? widget.now;
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  List<String> get _cats => _kind == MoneyKind.income ? widget.incomeCategories : widget.expenseCategories;

  void _save() {
    int? amount;
    try {
      amount = takaToMinor(_amount.text.trim());
    } on FormatException {
      amount = null;
    }
    if (amount == null || amount <= 0) {
      setState(() => _error = t('amount_invalid'));
      return;
    }
    if (_kind != MoneyKind.transfer && _category.isEmpty) {
      setState(() => _error = t('pentry_pick_category'));
      return;
    }
    if (_kind == MoneyKind.transfer && (_to == null || _to == _account)) {
      setState(() => _error = t('pentry_pick_two_accounts'));
      return;
    }
    Navigator.pop(
      context,
      MoneyEntry(
        id: widget.existing?.id ?? _newId('m'),
        kind: _kind,
        amountMinor: amount,
        accountId: _account,
        toAccountId: _kind == MoneyKind.transfer ? _to : null,
        category: _kind == MoneyKind.transfer ? '' : _category,
        at: _at,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      ),
    );
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _at, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d != null) setState(() => _at = DateTime(d.year, d.month, d.day, _at.hour, _at.minute));
  }

  @override
  Widget build(BuildContext context) {
    final accountItems = [for (final a in widget.accounts) DropdownMenuItem(value: a.id, child: Text(a.name))];
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? t('pentry_new') : t('edit_details'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            SegmentedButton<MoneyKind>(
              segments: [for (final k in MoneyKind.values) ButtonSegment(value: k, label: Text(t('pkind_${k.name}')))],
              selected: {_kind},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() {
                _kind = s.first;
                if (!_cats.contains(_category)) _category = '';
              }),
            ),
            const SizedBox(height: Space.md),
            TextField(
              key: const Key('pentry_amount'),
              controller: _amount,
              autofocus: widget.existing == null,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: Theme.of(context).textTheme.headlineSmall,
              decoration: InputDecoration(
                labelText: t('amount'),
                prefixText: widget.locale == AppLocale.bangla ? '৳ ' : 'BDT ',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Space.md),
            if (_kind != MoneyKind.transfer) ...[
              Text(t('pentry_category'), style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: Space.xs),
              Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
                for (final c in _cats)
                  ChoiceChip(key: Key('pcat_$c'), label: Text(c), selected: _category == c, onSelected: (_) => setState(() => _category = c)),
              ]),
              const SizedBox(height: Space.md),
            ],
            DropdownButtonFormField<String>(
              initialValue: _account,
              decoration: InputDecoration(
                labelText: _kind == MoneyKind.transfer ? t('pentry_from') : t('pentry_account'),
                border: const OutlineInputBorder(),
              ),
              items: accountItems,
              onChanged: (v) => setState(() => _account = v ?? _account),
            ),
            if (_kind == MoneyKind.transfer) ...[
              const SizedBox(height: Space.md),
              DropdownButtonFormField<String>(
                initialValue: _to,
                decoration: InputDecoration(labelText: t('pentry_to'), border: const OutlineInputBorder()),
                items: accountItems,
                onChanged: (v) => setState(() => _to = v),
              ),
            ],
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(formatDate(_at, widget.locale)),
              trailing: TextButton(onPressed: _pickDate, child: Text(t('bulk_charge_pick_date'))),
            ),
            TextField(controller: _note, decoration: InputDecoration(labelText: t('note'), border: const OutlineInputBorder())),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: Space.sm),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: Space.lg),
            FilledButton(
              key: const Key('pentry_save'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _save,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountDialog extends StatefulWidget {
  const _AccountDialog({required this.locale, this.existing});

  final AppLocale locale;
  final MoneyAccount? existing;

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _opening = TextEditingController(text: widget.existing == null ? '' : minorToTaka(widget.existing!.openingMinor.abs()));
  late String _icon = widget.existing?.icon ?? 'cash';
  late bool _archived = widget.existing?.archived ?? false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty) return;
    int opening = 0;
    try {
      opening = _opening.text.trim().isEmpty ? 0 : takaToMinor(_opening.text.trim());
    } on FormatException {
      return;
    }
    Navigator.pop(
      context,
      widget.existing == null
          ? MoneyAccount(id: _newId('acc'), name: _name.text.trim(), openingMinor: opening, icon: _icon)
          : widget.existing!.copyWith(name: _name.text.trim(), openingMinor: opening, icon: _icon, archived: _archived),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.existing == null ? t('paccount_new') : t('edit_details')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              key: const Key('paccount_name'),
              controller: _name,
              decoration: InputDecoration(labelText: t('paccount_name'), hintText: t('paccount_name_hint')),
            ),
            TextField(
              key: const Key('paccount_opening'),
              controller: _opening,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: t('paccount_opening'), helperText: t('paccount_opening_hint')),
            ),
            const SizedBox(height: Space.sm),
            Wrap(spacing: Space.xs, children: [
              for (final i in const ['cash', 'mobile', 'bank', 'card'])
                ChoiceChip(
                  avatar: Icon(accountIcon(i), size: 18),
                  label: Text(t('pacc_kind_$i')),
                  selected: _icon == i,
                  onSelected: (_) => setState(() => _icon = i),
                ),
            ]),
            if (widget.existing != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: !_archived,
                title: Text(t('paccount_in_use')),
                onChanged: (v) => setState(() => _archived = !v),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(key: const Key('paccount_save'), onPressed: _save, child: Text(t('save'))),
        ],
      );
}

class _DebtDialog extends StatefulWidget {
  const _DebtDialog({required this.locale, required this.lent, required this.now});

  final AppLocale locale;
  final bool lent;
  final DateTime now;

  @override
  State<_DebtDialog> createState() => _DebtDialogState();
}

class _DebtDialogState extends State<_DebtDialog> {
  final _person = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime? _due;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _person.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    int? amount;
    try {
      amount = takaToMinor(_amount.text.trim());
    } on FormatException {
      amount = null;
    }
    if (_person.text.trim().isEmpty || amount == null || amount <= 0) return;
    Navigator.pop(
      context,
      Debt(
        id: _newId('debt'),
        person: _person.text.trim(),
        amountMinor: amount,
        lent: widget.lent,
        at: widget.now,
        dueOn: _due,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      ),
    );
  }

  Future<void> _pickDue() async {
    final d = await showDatePicker(context: context, initialDate: widget.now, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d != null) setState(() => _due = d);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.lent ? t('pdebt_new_lent') : t('pdebt_new_borrowed')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(key: const Key('pdebt_person'), controller: _person, decoration: InputDecoration(labelText: t('pdebt_person'))),
            TextField(
              key: const Key('pdebt_amount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: t('amount')),
            ),
            TextField(controller: _note, decoration: InputDecoration(labelText: t('note'))),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_due == null ? t('pdebt_no_due') : t('pdebt_due').replaceFirst('{date}', formatDate(_due!, widget.locale))),
              trailing: TextButton(onPressed: _pickDue, child: Text(t('bulk_charge_pick_date'))),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(key: const Key('pdebt_save'), onPressed: _save, child: Text(t('save'))),
        ],
      );
}

class _GoalDialog extends StatefulWidget {
  const _GoalDialog({required this.locale});

  final AppLocale locale;

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  final _name = TextEditingController();
  final _target = TextEditingController();
  DateTime? _by;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  void _save() {
    int? target;
    try {
      target = takaToMinor(_target.text.trim());
    } on FormatException {
      target = null;
    }
    if (_name.text.trim().isEmpty || target == null || target <= 0) return;
    Navigator.pop(context, SavingsGoal(id: _newId('goal'), name: _name.text.trim(), targetMinor: target, by: _by));
  }

  Future<void> _pickBy() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: now, firstDate: now, lastDate: DateTime(now.year + 30));
    if (d != null) setState(() => _by = d);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(t('pgoal_new')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              key: const Key('pgoal_name'),
              controller: _name,
              decoration: InputDecoration(labelText: t('pgoal_name'), hintText: t('pgoal_name_hint')),
            ),
            TextField(
              key: const Key('pgoal_target'),
              controller: _target,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: t('pgoal_target')),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_by == null ? t('pgoal_no_date') : t('pgoal_by').replaceFirst('{date}', formatDate(_by!, widget.locale))),
              trailing: TextButton(onPressed: _pickBy, child: Text(t('bulk_charge_pick_date'))),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(key: const Key('pgoal_save'), onPressed: _save, child: Text(t('save'))),
        ],
      );
}

class _RecurringForm extends StatefulWidget {
  const _RecurringForm({required this.locale, required this.accounts, required this.expenseCategories, required this.incomeCategories});

  final AppLocale locale;
  final List<MoneyAccount> accounts;
  final List<String> expenseCategories;
  final List<String> incomeCategories;

  @override
  State<_RecurringForm> createState() => _RecurringFormState();
}

class _RecurringFormState extends State<_RecurringForm> {
  MoneyKind _kind = MoneyKind.expense;
  final _amount = TextEditingController();
  final _day = TextEditingController(text: '1');
  String _category = '';
  late String _account = widget.accounts.first.id;
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _amount.dispose();
    _day.dispose();
    super.dispose();
  }

  void _save() {
    int? amount;
    try {
      amount = takaToMinor(_amount.text.trim());
    } on FormatException {
      amount = null;
    }
    final day = int.tryParse(toLatinDigits(_day.text.trim()));
    if (amount == null || amount <= 0 || _category.isEmpty || day == null || day < 1 || day > 28) {
      setState(() => _error = t('precurring_invalid'));
      return;
    }
    Navigator.pop(context, RecurringMoney(id: _newId('rec'), kind: _kind, amountMinor: amount, accountId: _account, category: _category, day: day));
  }

  @override
  Widget build(BuildContext context) {
    final cats = _kind == MoneyKind.income ? widget.incomeCategories : widget.expenseCategories;
    return Scaffold(
      appBar: AppBar(title: Text(t('precurring_new'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            SegmentedButton<MoneyKind>(
              segments: [
                ButtonSegment(value: MoneyKind.expense, label: Text(t('pkind_expense'))),
                ButtonSegment(value: MoneyKind.income, label: Text(t('pkind_income'))),
              ],
              selected: {_kind},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() {
                _kind = s.first;
                _category = '';
              }),
            ),
            const SizedBox(height: Space.md),
            TextField(
              key: const Key('precurring_amount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: t('amount'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
              for (final c in cats) ChoiceChip(label: Text(c), selected: _category == c, onSelected: (_) => setState(() => _category = c)),
            ]),
            const SizedBox(height: Space.md),
            DropdownButtonFormField<String>(
              initialValue: _account,
              decoration: InputDecoration(labelText: t('pentry_account'), border: const OutlineInputBorder()),
              items: [for (final a in widget.accounts) DropdownMenuItem(value: a.id, child: Text(a.name))],
              onChanged: (v) => setState(() => _account = v ?? _account),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _day,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: t('precurring_day'), helperText: t('precurring_day_hint'), border: const OutlineInputBorder()),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: Space.lg),
            FilledButton(key: const Key('precurring_save'), onPressed: _save, child: Text(t('save'))),
          ],
        ),
      ),
    );
  }
}

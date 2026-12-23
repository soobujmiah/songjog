import 'dart:convert';

enum MoneyKind { income, expense, transfer }

/// A place money is kept: cash, a mobile wallet, a bank account or a card.
class MoneyAccount {
  const MoneyAccount({required this.id, required this.name, this.openingMinor = 0, this.icon = 'cash', this.archived = false});

  final String id;
  final String name;
  final int openingMinor;

  /// cash, mobile, bank or card.
  final String icon;
  final bool archived;

  MoneyAccount copyWith({String? name, int? openingMinor, String? icon, bool? archived}) =>
      MoneyAccount(id: id, name: name ?? this.name, openingMinor: openingMinor ?? this.openingMinor, icon: icon ?? this.icon, archived: archived ?? this.archived);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'opening': openingMinor, 'icon': icon, 'archived': archived};

  static MoneyAccount? fromJson(Object? r) {
    if (r is! Map || r['id'] is! String || r['name'] is! String) return null;
    return MoneyAccount(
      id: r['id'] as String,
      name: r['name'] as String,
      openingMinor: r['opening'] is int ? r['opening'] as int : 0,
      icon: r['icon'] is String ? r['icon'] as String : 'cash',
      archived: r['archived'] == true,
    );
  }
}

/// One money movement. A transfer moves [amountMinor] from [accountId] to
/// [toAccountId] and is neither income nor expense.
class MoneyEntry {
  const MoneyEntry({
    required this.id,
    required this.kind,
    required this.amountMinor,
    required this.accountId,
    required this.at,
    this.category = '',
    this.toAccountId,
    this.note,
  });

  final String id;
  final MoneyKind kind;
  final int amountMinor;
  final String accountId;
  final String? toAccountId;
  final String category;
  final DateTime at;
  final String? note;

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        'amount': amountMinor,
        'account': accountId,
        'to': toAccountId,
        'category': category,
        'at': at.toIso8601String(),
        'note': note,
      };

  static MoneyEntry? fromJson(Object? r) {
    if (r is! Map || r['id'] is! String || r['amount'] is! int || r['account'] is! String) return null;
    final at = DateTime.tryParse('${r['at']}');
    final kind = MoneyKind.values.where((k) => k.name == r['kind']).firstOrNull;
    if (at == null || kind == null || (r['amount'] as int) <= 0) return null;
    return MoneyEntry(
      id: r['id'] as String,
      kind: kind,
      amountMinor: r['amount'] as int,
      accountId: r['account'] as String,
      toAccountId: r['to'] is String ? r['to'] as String : null,
      category: r['category'] is String ? r['category'] as String : '',
      at: at,
      note: r['note'] is String && (r['note'] as String).isNotEmpty ? r['note'] as String : null,
    );
  }
}

/// Money lent to or borrowed from someone, until it is settled.
class Debt {
  const Debt({required this.id, required this.person, required this.amountMinor, required this.lent, required this.at, this.dueOn, this.paidMinor = 0, this.note});

  final String id;
  final String person;
  final int amountMinor;

  /// True when you lent the money; false when you borrowed it.
  final bool lent;
  final DateTime at;
  final DateTime? dueOn;
  final int paidMinor;
  final String? note;

  int get leftMinor => amountMinor - paidMinor;
  bool get settled => leftMinor <= 0;

  Debt withPaid(int paid) => Debt(id: id, person: person, amountMinor: amountMinor, lent: lent, at: at, dueOn: dueOn, paidMinor: paid, note: note);

  Map<String, Object?> toJson() => {
        'id': id,
        'person': person,
        'amount': amountMinor,
        'lent': lent,
        'at': at.toIso8601String(),
        'due': dueOn?.toIso8601String(),
        'paid': paidMinor,
        'note': note,
      };

  static Debt? fromJson(Object? r) {
    if (r is! Map || r['id'] is! String || r['person'] is! String || r['amount'] is! int) return null;
    final at = DateTime.tryParse('${r['at']}');
    if (at == null) return null;
    return Debt(
      id: r['id'] as String,
      person: r['person'] as String,
      amountMinor: r['amount'] as int,
      lent: r['lent'] == true,
      at: at,
      dueOn: r['due'] is String ? DateTime.tryParse(r['due'] as String) : null,
      paidMinor: r['paid'] is int ? r['paid'] as int : 0,
      note: r['note'] is String ? r['note'] as String : null,
    );
  }
}

/// Money put aside toward something.
class SavingsGoal {
  const SavingsGoal({required this.id, required this.name, required this.targetMinor, this.savedMinor = 0, this.by});

  final String id;
  final String name;
  final int targetMinor;
  final int savedMinor;
  final DateTime? by;

  SavingsGoal withSaved(int v) => SavingsGoal(id: id, name: name, targetMinor: targetMinor, savedMinor: v, by: by);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'target': targetMinor, 'saved': savedMinor, 'by': by?.toIso8601String()};

  static SavingsGoal? fromJson(Object? r) {
    if (r is! Map || r['id'] is! String || r['name'] is! String || r['target'] is! int) return null;
    return SavingsGoal(
      id: r['id'] as String,
      name: r['name'] as String,
      targetMinor: r['target'] as int,
      savedMinor: r['saved'] is int ? r['saved'] as int : 0,
      by: r['by'] is String ? DateTime.tryParse(r['by'] as String) : null,
    );
  }
}

/// A bill or income that repeats every month on [day], such as rent or salary.
class RecurringMoney {
  const RecurringMoney({required this.id, required this.kind, required this.amountMinor, required this.accountId, required this.category, required this.day, this.lastAdded});

  final String id;
  final MoneyKind kind;
  final int amountMinor;
  final String accountId;
  final String category;
  final int day;

  /// The month (first day) it was last added for.
  final DateTime? lastAdded;

  RecurringMoney withLast(DateTime month) =>
      RecurringMoney(id: id, kind: kind, amountMinor: amountMinor, accountId: accountId, category: category, day: day, lastAdded: month);

  Map<String, Object?> toJson() =>
      {'id': id, 'kind': kind.name, 'amount': amountMinor, 'account': accountId, 'category': category, 'day': day, 'last': lastAdded?.toIso8601String()};

  static RecurringMoney? fromJson(Object? r) {
    if (r is! Map || r['id'] is! String || r['amount'] is! int || r['account'] is! String || r['day'] is! int) return null;
    final kind = MoneyKind.values.where((k) => k.name == r['kind']).firstOrNull;
    if (kind == null || kind == MoneyKind.transfer) return null;
    return RecurringMoney(
      id: r['id'] as String,
      kind: kind,
      amountMinor: r['amount'] as int,
      accountId: r['account'] as String,
      category: r['category'] is String ? r['category'] as String : '',
      day: (r['day'] as int).clamp(1, 28),
      lastAdded: r['last'] is String ? DateTime.tryParse(r['last'] as String) : null,
    );
  }
}

/// Everything in the personal money book.
class PersonalBook {
  const PersonalBook({
    this.accounts = const [],
    this.entries = const [],
    this.budgets = const {},
    this.debts = const [],
    this.goals = const [],
    this.recurring = const [],
    this.expenseCategories,
    this.incomeCategories,
  });

  static const storageKey = 'personal_book';

  final List<MoneyAccount> accounts;
  final List<MoneyEntry> entries;

  /// Monthly limit by expense category.
  final Map<String, int> budgets;
  final List<Debt> debts;
  final List<SavingsGoal> goals;
  final List<RecurringMoney> recurring;

  /// Null means the standard list in the person's language.
  final List<String>? expenseCategories;
  final List<String>? incomeCategories;

  int balanceOf(String accountId) {
    final a = accounts.where((x) => x.id == accountId).firstOrNull;
    var b = a?.openingMinor ?? 0;
    for (final e in entries) {
      if (e.kind == MoneyKind.income && e.accountId == accountId) b += e.amountMinor;
      if (e.kind == MoneyKind.expense && e.accountId == accountId) b -= e.amountMinor;
      if (e.kind == MoneyKind.transfer) {
        if (e.accountId == accountId) b -= e.amountMinor;
        if (e.toAccountId == accountId) b += e.amountMinor;
      }
    }
    return b;
  }

  int get totalBalance => accounts.where((a) => !a.archived).fold(0, (s, a) => s + balanceOf(a.id));

  Iterable<MoneyEntry> inMonth(DateTime month) => entries.where((e) => e.at.year == month.year && e.at.month == month.month);

  int incomeIn(DateTime month) => inMonth(month).where((e) => e.kind == MoneyKind.income).fold(0, (s, e) => s + e.amountMinor);
  int expenseIn(DateTime month) => inMonth(month).where((e) => e.kind == MoneyKind.expense).fold(0, (s, e) => s + e.amountMinor);

  Map<String, int> expenseByCategory(DateTime month) {
    final m = <String, int>{};
    for (final e in inMonth(month).where((e) => e.kind == MoneyKind.expense)) {
      m[e.category] = (m[e.category] ?? 0) + e.amountMinor;
    }
    final sorted = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return {for (final e in sorted) e.key: e.value};
  }

  PersonalBook copyWith({
    List<MoneyAccount>? accounts,
    List<MoneyEntry>? entries,
    Map<String, int>? budgets,
    List<Debt>? debts,
    List<SavingsGoal>? goals,
    List<RecurringMoney>? recurring,
    List<String>? Function()? expenseCategories,
    List<String>? Function()? incomeCategories,
  }) =>
      PersonalBook(
        accounts: accounts ?? this.accounts,
        entries: entries ?? this.entries,
        budgets: budgets ?? this.budgets,
        debts: debts ?? this.debts,
        goals: goals ?? this.goals,
        recurring: recurring ?? this.recurring,
        expenseCategories: expenseCategories == null ? this.expenseCategories : expenseCategories(),
        incomeCategories: incomeCategories == null ? this.incomeCategories : incomeCategories(),
      );

  /// Adds every repeating entry due by [now] that was not yet added this
  /// month, and marks it added.
  PersonalBook applyRecurring(DateTime now) {
    final month = DateTime(now.year, now.month);
    final added = <MoneyEntry>[];
    final updated = <RecurringMoney>[];
    for (final r in recurring) {
      final due = now.day >= r.day && (r.lastAdded == null || r.lastAdded!.isBefore(month));
      if (due) {
        added.add(MoneyEntry(
          id: 'rec-${r.id}-${month.year}-${month.month}',
          kind: r.kind,
          amountMinor: r.amountMinor,
          accountId: r.accountId,
          category: r.category,
          at: DateTime(now.year, now.month, r.day, 9),
        ));
        updated.add(r.withLast(month));
      } else {
        updated.add(r);
      }
    }
    if (added.isEmpty) return this;
    return copyWith(entries: [...entries, ...added], recurring: updated);
  }

  String encode() => jsonEncode({
        'accounts': [for (final a in accounts) a.toJson()],
        'entries': [for (final e in entries) e.toJson()],
        'budgets': budgets,
        'debts': [for (final d in debts) d.toJson()],
        'goals': [for (final g in goals) g.toJson()],
        'recurring': [for (final r in recurring) r.toJson()],
        'expense_categories': expenseCategories,
        'income_categories': incomeCategories,
      });

  static PersonalBook decode(String? raw) {
    if (raw == null || raw.isEmpty) return const PersonalBook();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const PersonalBook();
      List<T> list<T>(Object? v, T? Function(Object?) f) => [if (v is List) for (final x in v) ?f(x)];
      List<String>? names(Object? v) => v is List ? [for (final x in v) if (x is String && x.trim().isNotEmpty) x] : null;
      final b = m['budgets'];
      return PersonalBook(
        accounts: list(m['accounts'], MoneyAccount.fromJson),
        entries: list(m['entries'], MoneyEntry.fromJson),
        budgets: {if (b is Map) for (final e in b.entries) if (e.key is String && e.value is int && (e.value as int) > 0) e.key as String: e.value as int},
        debts: list(m['debts'], Debt.fromJson),
        goals: list(m['goals'], SavingsGoal.fromJson),
        recurring: list(m['recurring'], RecurringMoney.fromJson),
        expenseCategories: names(m['expense_categories']),
        incomeCategories: names(m['income_categories']),
      );
    } on FormatException {
      return const PersonalBook();
    }
  }
}

const defaultExpenseCategoryKeys = [
  'pcat_food', 'pcat_bazar', 'pcat_transport', 'pcat_rent', 'pcat_utilities', 'pcat_mobile', 'pcat_education',
  'pcat_health', 'pcat_shopping', 'pcat_family', 'pcat_entertainment', 'pcat_charity', 'pcat_other',
];

const defaultIncomeCategoryKeys = ['pcat_salary', 'pcat_business', 'pcat_freelance', 'pcat_gift', 'pcat_other_income'];

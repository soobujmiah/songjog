import '../models/org_records.dart';
import '../models/institution_records.dart';
import '../models/transaction.dart';

/// Built-in expense heads. Stored as these keys; a head the owner types
/// themselves is stored with the [custom] prefix.
class ExpenseHeads {
  const ExpenseHeads._();

  static const rent = 'rent';
  static const utilities = 'utilities';
  static const internetPhone = 'internet_phone';
  static const salary = 'salary';
  static const transport = 'transport';
  static const repair = 'repair';
  static const supplies = 'supplies';
  static const marketing = 'marketing';
  static const feesTax = 'fees_tax';
  static const daily = 'daily';
  static const other = 'other';

  /// Organization heads, recorded from projects and beneficiary help.
  static const projectSpending = 'project_spending';
  static const beneficiaryHelp = 'beneficiary_help';

  static const all = [
    rent,
    utilities,
    internetPhone,
    salary,
    transport,
    repair,
    supplies,
    marketing,
    feesTax,
    daily,
    other,
  ];

  static const customPrefix = 'custom:';

  static String custom(String name) => '$customPrefix${name.trim()}';

  static bool isCustom(String head) => head.startsWith(customPrefix);

  static String customName(String head) => head.substring(customPrefix.length);

  /// The head an expense reports under; older expenses had none.
  static String of(TransactionRecord record) {
    final head = record.category?.trim();
    if (head == null || head.isEmpty) return other;
    if (isCustom(head)) return customName(head).trim().isEmpty ? other : head;
    return all.contains(head) ? head : other;
  }
}

/// Where money came in from, for the income breakdown.
enum IncomeSource { sales, serviceSales, collections, donations, eventFees }

/// How long a report covers. Half years run January to June and July to
/// December; the fiscal year is Bangladesh's, July to June.
enum ReportPeriod { month, quarter, halfYear, year, fiscalYear }

/// A half-open span of local time: [start] inclusive, [end] exclusive.
class PeriodRange {
  const PeriodRange(this.period, this.start, this.end);

  final ReportPeriod period;
  final DateTime start;
  final DateTime end;

  bool contains(DateTime at) => !at.isBefore(start) && at.isBefore(end);

  /// The period [steps] before (negative) or after (positive) this one.
  PeriodRange shift(int steps) {
    final months = _months(period) * steps;
    return periodContaining(period, DateTime(start.year, start.month + months, 1));
  }

  @override
  bool operator ==(Object other) =>
      other is PeriodRange && other.period == period && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(period, start, end);
}

int _months(ReportPeriod period) => switch (period) {
      ReportPeriod.month => 1,
      ReportPeriod.quarter => 3,
      ReportPeriod.halfYear => 6,
      ReportPeriod.year => 12,
      ReportPeriod.fiscalYear => 12,
    };

/// The [period] that contains [at].
PeriodRange periodContaining(ReportPeriod period, DateTime at) {
  final DateTime start;
  switch (period) {
    case ReportPeriod.month:
      start = DateTime(at.year, at.month, 1);
    case ReportPeriod.quarter:
      start = DateTime(at.year, ((at.month - 1) ~/ 3) * 3 + 1, 1);
    case ReportPeriod.halfYear:
      start = DateTime(at.year, at.month <= 6 ? 1 : 7, 1);
    case ReportPeriod.year:
      start = DateTime(at.year, 1, 1);
    case ReportPeriod.fiscalYear:
      start = DateTime(at.month >= 7 ? at.year : at.year - 1, 7, 1);
  }
  return PeriodRange(period, start, DateTime(start.year, start.month + _months(period), 1));
}

/// One money movement the report counts. Every kind of workspace feeds the
/// same entries, so shops, schools, clinics and pharmacies share one set of
/// totals and one set of rules.
class LedgerEntry {
  const LedgerEntry.income(this.at, this.amountMinor, IncomeSource this.source, {this.label})
      : kind = LedgerKind.income,
        head = null;

  const LedgerEntry.expense(this.at, this.amountMinor, String this.head)
      : kind = LedgerKind.expense,
        source = null,
        label = null;

  const LedgerEntry.purchase(this.at, this.amountMinor)
      : kind = LedgerKind.purchase,
        source = null,
        head = null,
        label = null;

  final DateTime at;
  final int amountMinor;
  final LedgerKind kind;
  final IncomeSource? source;
  final String? head;

  /// For money an institution took: the head it was taken under, such as
  /// admission fee or tuition.
  final String? label;
}

enum LedgerKind { income, expense, purchase }

/// Business transactions as ledger entries. Sales count at their full value
/// when made (what is still owed shows separately as dues); expenses under
/// their head; stock purchases on their own line.
Iterable<LedgerEntry> entriesFromTransactions(Iterable<TransactionRecord> records) sync* {
  for (final record in records) {
    switch (record.type) {
      case TransactionType.sale:
        yield LedgerEntry.income(record.createdAt, record.totalMinor, IncomeSource.sales);
      case TransactionType.serviceSale:
        yield LedgerEntry.income(record.createdAt, record.totalMinor, IncomeSource.serviceSales);
      case TransactionType.returnTransaction:
        // A return takes its value back off sales income.
        yield LedgerEntry.income(record.createdAt, -record.totalMinor, IncomeSource.sales);
      case TransactionType.expense:
        yield LedgerEntry.expense(record.createdAt, record.totalMinor, ExpenseHeads.of(record));
      case TransactionType.purchase:
        yield LedgerEntry.purchase(record.createdAt, record.totalMinor);
      default:
        break;
    }
  }
}

/// Money an institution received (fees, bills paid). Refunds are negative
/// collections and reduce income.
Iterable<LedgerEntry> entriesFromCollections(Iterable<Collection> collections) sync* {
  for (final collection in collections) {
    yield LedgerEntry.income(collection.createdAt, collection.amountMinor, IncomeSource.collections, label: collection.purpose);
  }
}

/// Donations and event fees in; project spending and cash help out, under
/// their own heads.
Iterable<LedgerEntry> entriesFromOrgRecords(Iterable<OrgRecord> records) sync* {
  for (final r in records) {
    switch (r.kind) {
      case OrgKind.donation:
        yield LedgerEntry.income(r.at, r.incomeMinor, IncomeSource.donations);
      case OrgKind.registration:
        yield LedgerEntry.income(r.at, r.incomeMinor, IncomeSource.eventFees);
      case OrgKind.projectSpend:
        yield LedgerEntry.expense(r.at, r.spendingMinor, ExpenseHeads.projectSpending);
      case OrgKind.help:
        if (r.spendingMinor > 0) yield LedgerEntry.expense(r.at, r.spendingMinor, ExpenseHeads.beneficiaryHelp);
      default:
        break;
    }
  }
}

/// Totals for one period.
class AccountsReport {
  const AccountsReport({
    required this.range,
    required this.incomeMinor,
    required this.expensesMinor,
    required this.purchasesMinor,
    required this.incomeBySource,
    required this.expensesByHead,
    this.collectionsByHead = const {},
  });

  final PeriodRange range;
  final int incomeMinor;
  final int expensesMinor;
  final int purchasesMinor;
  final Map<IncomeSource, int> incomeBySource;

  /// Largest first.
  final Map<String, int> expensesByHead;

  /// Money taken by an institution, by head; largest first.
  final Map<String, int> collectionsByHead;

  /// Income less expenses and stock purchases: positive is profit, negative
  /// is loss. Stock still on the shelf is not valued here.
  int get netMinor => incomeMinor - expensesMinor - purchasesMinor;

  bool get isEmpty => incomeMinor == 0 && expensesMinor == 0 && purchasesMinor == 0;
}

AccountsReport buildAccountsReport(Iterable<LedgerEntry> entries, PeriodRange range) {
  var income = 0;
  var expenses = 0;
  var purchases = 0;
  final bySource = <IncomeSource, int>{};
  final byHead = <String, int>{};
  final byLabel = <String, int>{};
  for (final entry in entries) {
    if (!range.contains(entry.at)) continue;
    switch (entry.kind) {
      case LedgerKind.income:
        income += entry.amountMinor;
        bySource[entry.source!] = (bySource[entry.source!] ?? 0) + entry.amountMinor;
        if (entry.label != null) byLabel[entry.label!] = (byLabel[entry.label!] ?? 0) + entry.amountMinor;
      case LedgerKind.expense:
        expenses += entry.amountMinor;
        byHead[entry.head!] = (byHead[entry.head!] ?? 0) + entry.amountMinor;
      case LedgerKind.purchase:
        purchases += entry.amountMinor;
    }
  }
  final sortedHeads = byHead.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final sortedLabels = byLabel.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return AccountsReport(
    range: range,
    incomeMinor: income,
    expensesMinor: expenses,
    purchasesMinor: purchases,
    incomeBySource: bySource,
    expensesByHead: {for (final e in sortedHeads) e.key: e.value},
    collectionsByHead: {for (final e in sortedLabels) e.key: e.value},
  );
}

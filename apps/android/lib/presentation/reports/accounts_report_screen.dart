import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/services/accounts_report.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// Income, expenses and profit or loss for a month, quarter, half year,
/// year or Bangladesh fiscal year. Every kind of workspace opens this same
/// screen over the same accounts engine.
class AccountsReportScreen extends StatefulWidget {
  const AccountsReportScreen({
    super.key,
    required this.services,
    this.locale = AppLocale.bangla,
    this.now,
  });

  final AppServices services;
  final AppLocale locale;

  /// Fixed "today" for tests.
  final DateTime? now;

  @override
  State<AccountsReportScreen> createState() => _AccountsReportScreenState();
}

class _AccountsReportScreenState extends State<AccountsReportScreen> {
  late PeriodRange _range = periodContaining(ReportPeriod.month, widget.now ?? DateTime.now());
  late Future<List<LedgerEntry>> _entries = widget.services.accounts.entries();

  String t(String key) => AppText.get(widget.locale, key);

  String _digits(String text) => widget.locale == AppLocale.bangla ? toBanglaDigits(text) : text;

  String _label(PeriodRange range) {
    final start = range.start;
    final last = DateTime(range.end.year, range.end.month - 1, 1);
    String month(DateTime d) => t('month_${d.month}');
    switch (range.period) {
      case ReportPeriod.month:
        return '${month(start)} ${_digits('${start.year}')}';
      case ReportPeriod.quarter:
      case ReportPeriod.halfYear:
        return '${month(start)}–${month(last)} ${_digits('${start.year}')}';
      case ReportPeriod.year:
        return _digits('${start.year}');
      case ReportPeriod.fiscalYear:
        final end = (start.year + 1) % 100;
        return '${t('fiscal_year_short')} ${_digits('${start.year}-${end.toString().padLeft(2, '0')}')}';
    }
  }

  void _setPeriod(ReportPeriod period) {
    setState(() {
      _range = periodContaining(period, _range.start);
    });
  }

  void _shift(int steps) {
    setState(() {
      _range = _range.shift(steps);
    });
  }

  Future<void> _refresh() async {
    setState(() {
      _entries = widget.services.accounts.entries();
    });
    await _entries;
  }

  @override
  Widget build(BuildContext context) {
    final current = periodContaining(_range.period, widget.now ?? DateTime.now());
    return Scaffold(
      appBar: AppBar(title: Text(t('accounts_report'))),
      body: SafeArea(
        child: FutureBuilder<List<LedgerEntry>>(
          future: _entries,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return EmptyState(icon: Icons.error_outline, title: t('report_failed'));
            }
            final report = buildAccountsReport(snapshot.data!, _range);
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SegmentedButton<ReportPeriod>(
                      showSelectedIcon: false,
                      segments: [
                        for (final period in ReportPeriod.values)
                          ButtonSegment(value: period, label: Text(t('report_period_${period.name}'))),
                      ],
                      selected: {_range.period},
                      onSelectionChanged: (value) => _setPeriod(value.first),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Row(
                    children: [
                      IconButton(
                        tooltip: t('report_previous'),
                        onPressed: () => _shift(-1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Text(
                          _label(_range),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: t('report_next'),
                        onPressed: _range == current || _range.start.isAfter(current.start) ? null : () => _shift(1),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  _NetCard(report: report, locale: widget.locale),
                  const SizedBox(height: Space.md),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          icon: Icons.trending_up,
                          label: t('report_income'),
                          value: formatMoney(report.incomeMinor, widget.locale),
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: StatTile(
                          icon: Icons.trending_down,
                          label: t('report_expenses'),
                          value: formatMoney(report.expensesMinor, widget.locale),
                        ),
                      ),
                    ],
                  ),
                  if (report.purchasesMinor != 0) ...[
                    const SizedBox(height: Space.sm),
                    StatTile(
                      icon: Icons.inventory_2_outlined,
                      label: t('report_purchases'),
                      value: formatMoney(report.purchasesMinor, widget.locale),
                    ),
                  ],
                  const SizedBox(height: Space.lg),
                  if (report.isEmpty)
                    EmptyState(icon: Icons.receipt_long_outlined, title: t('report_empty'))
                  else ...[
                    if (report.incomeBySource.isNotEmpty) ...[
                      Text(t('report_income_breakdown'), style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: Space.sm),
                      for (final source in IncomeSource.values)
                        if ((report.incomeBySource[source] ?? 0) != 0)
                          _ShareRow(
                            label: t('income_source_${_sourceKey(source)}'),
                            amountMinor: report.incomeBySource[source]!,
                            totalMinor: report.incomeMinor,
                            locale: widget.locale,
                          ),
                      const SizedBox(height: Space.lg),
                    ],
                    if (report.collectionsByHead.length > 1) ...[
                      Text(t('report_collections_by_head'), style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: Space.sm),
                      for (final entry in report.collectionsByHead.entries)
                        _ShareRow(
                          label: entry.key,
                          amountMinor: entry.value,
                          totalMinor: report.incomeBySource[IncomeSource.collections] ?? report.incomeMinor,
                          locale: widget.locale,
                        ),
                      const SizedBox(height: Space.lg),
                    ],
                    if (report.expensesByHead.isNotEmpty) ...[
                      Text(t('report_expense_breakdown'), style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: Space.sm),
                      for (final entry in report.expensesByHead.entries)
                        _ShareRow(
                          label: ExpenseHeads.isCustom(entry.key)
                              ? ExpenseHeads.customName(entry.key)
                              : t('expense_head_${entry.key}'),
                          amountMinor: entry.value,
                          totalMinor: report.expensesMinor,
                          locale: widget.locale,
                        ),
                    ],
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  static String _sourceKey(IncomeSource source) => switch (source) {
        IncomeSource.sales => 'sales',
        IncomeSource.serviceSales => 'service_sales',
        IncomeSource.collections => 'collections',
        IncomeSource.donations => 'donations',
        IncomeSource.eventFees => 'event_fees',
      };
}

class _NetCard extends StatelessWidget {
  const _NetCard({required this.report, required this.locale});

  final AccountsReport report;
  final AppLocale locale;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final net = report.netMinor;
    final loss = net < 0;
    return Card(
      color: loss ? scheme.errorContainer : scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppText.get(locale, loss ? 'report_loss' : 'report_profit'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: loss ? scheme.onErrorContainer : scheme.onPrimaryContainer,
                  ),
            ),
            const SizedBox(height: Space.xs),
            Text(
              formatMoney(net.abs(), locale),
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: loss ? scheme.onErrorContainer : scheme.onPrimaryContainer,
                  ),
            ),
            const SizedBox(height: Space.xs),
            Text(
              AppText.get(locale, 'report_net_note'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: loss ? scheme.onErrorContainer : scheme.onPrimaryContainer,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShareRow extends StatelessWidget {
  const _ShareRow({
    required this.label,
    required this.amountMinor,
    required this.totalMinor,
    required this.locale,
  });

  final String label;
  final int amountMinor;
  final int totalMinor;
  final AppLocale locale;

  @override
  Widget build(BuildContext context) {
    final share = totalMinor <= 0 ? 0.0 : (amountMinor / totalMinor).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(formatMoney(amountMinor, locale), style: Theme.of(context).textTheme.labelLarge),
            ],
          ),
          const SizedBox(height: Space.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(Space.xs),
            child: LinearProgressIndicator(value: share, minHeight: 6),
          ),
        ],
      ),
    );
  }
}

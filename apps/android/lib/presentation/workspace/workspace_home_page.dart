import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../../application/security/staff_session.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../common/ui_kit.dart';
import '../staff/staff_access_screen.dart';

import '../pos/inventory_screen.dart';
import '../reports/accounts_report_screen.dart';
import '../cash/cash_close_screen.dart';
import '../staff/staff_screens.dart';
import '../pos/pos_screen.dart';
import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/business_profile.dart';
import '../../domain/models/transaction.dart';
import '../../l10n/app_text.dart';
import '../auth/account_screen.dart';
import '../customer/customer_list_screen.dart';
import '../expense/expense_entry_screen.dart';
import '../product/product_list_screen.dart';
import '../sale/sale_entry_screen.dart';
import '../settings/settings_screen.dart';
import '../transaction/transaction_details_page.dart';

/// Owner workspace home: financial dashboard, action bar, and recent transactions.
class WorkspaceHomePage extends StatefulWidget {
  const WorkspaceHomePage({
    super.key,
    required this.services,
    this.locale = AppLocale.bangla,
    this.onLocaleChanged,
  });

  final AppServices services;
  final AppLocale locale;
  final ValueChanged<AppLocale>? onLocaleChanged;

  @override
  State<WorkspaceHomePage> createState() => _WorkspaceHomePageState();
}

class _WorkspaceHomePageState extends State<WorkspaceHomePage> {
  BusinessProfile? _profile;
  List<TransactionRecord> _transactions = const [];
  Map<String, dynamic> _summary = {};
  bool _loading = true;
  bool _loadFailed = false;
  late AppLocale _locale = widget.locale;

  String t(String key) => AppText.get(_locale, key);

  String money(int minor) {
    final taka = minorToTaka(minor);
    final display = _locale == AppLocale.bangla ? toBanglaDigits(taka) : taka;
    return _locale == AppLocale.bangla ? '৳$display' : 'BDT $display';
  }

  @override
  void initState() {
    super.initState();
    widget.services.localeChanges.addListener(_onLocaleChanged);
    _load();
  }

  void _onLocaleChanged() {
    if (mounted) setState(() => _locale = widget.services.currentLocale);
  }

  @override
  void didUpdateWidget(covariant WorkspaceHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.services != widget.services) {
      oldWidget.services.localeChanges.removeListener(_onLocaleChanged);
      widget.services.localeChanges.addListener(_onLocaleChanged);
    }
    if (oldWidget.locale != widget.locale) _locale = widget.locale;
  }

  @override
  void dispose() {
    widget.services.localeChanges.removeListener(_onLocaleChanged);
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _loadFailed = false; });
    try {
      final profile = await widget.services.repository.getProfile();
      final transactions = await widget.services.repository.getTransactions();
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final summary = await widget.services.repository.getFinancialSummary(from: todayStart);
      final allTimeSummary = await widget.services.repository.getFinancialSummary();
      final monthSummary = await widget.services.repository.getFinancialSummary(from: DateTime(now.year, now.month));
      summary['monthSales'] = monthSummary['sales'];
      summary['outstandingDues'] = allTimeSummary['outstandingDues'];
      summary['payables'] = allTimeSummary['payables'];
      if (mounted) {
        setState(() {
          _profile = profile;
          _transactions = transactions;
          _summary = summary;
          _loading = false;
        });
      }
    } catch (_) {
      widget.services.diagnostics.record(
        level: 'error', category: 'database', operation: 'workspace_load',
        message: 'Workspace data unavailable',
      );
      if (mounted) setState(() { _loading = false; _loadFailed = true; });
    }
  }

  Future<void> _newSale() async {
    final record = await Navigator.of(context).push<TransactionRecord>(
      MaterialPageRoute<TransactionRecord>(
        builder: (_) => SaleEntryScreen(
          service: SaleEntryService(widget.services.repository, widget.services.diagnostics),
          locale: _locale,
        ),
      ),
    );
    if (record != null && mounted) {
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('sale_saved'))));
      }
    }
  }

  StaffSession get _session => widget.services.session;

  Future<void> _openPos() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => PosScreen(services: widget.services, locale: _locale)),
    );
    if (mounted) await _load();
  }

  Future<void> _openReport() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => AccountsReportScreen(services: widget.services, locale: _locale)),
    );
  }

  Future<void> _openStaff() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => StaffListScreen(services: widget.services, locale: _locale)),
    );
    if (mounted) await _load();
  }

  Future<void> _openCashClose() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => CashCloseScreen(services: widget.services, locale: _locale)),
    );
  }

  Future<void> _openInventory() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => InventoryScreen(services: widget.services, locale: _locale)),
    );
  }

  Future<void> _newExpense() async {
    final record = await Navigator.of(context).push<TransactionRecord>(
      MaterialPageRoute<TransactionRecord>(
        builder: (_) => ExpenseEntryScreen(
          service: SaleEntryService(widget.services.repository, widget.services.diagnostics),
          locale: _locale,
        ),
      ),
    );
    if (record != null && mounted) {
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('expense_saved'))));
      }
    }
  }

  Future<void> _newPurchase() async {
    final record = await Navigator.of(context).push<TransactionRecord>(
      MaterialPageRoute<TransactionRecord>(
        builder: (_) => ExpenseEntryScreen(
          service: SaleEntryService(widget.services.repository, widget.services.diagnostics),
          locale: _locale,
          defaultType: TransactionType.purchase,
        ),
      ),
    );
    if (record != null && mounted) {
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('purchase_saved'))));
      }
    }
  }

  void _openCustomers() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CustomerListScreen(services: widget.services, locale: _locale),
      ),
    ).then((_) => _load());
  }

  void _openProducts() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductListScreen(services: widget.services, locale: _locale),
      ),
    ).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_profile?.name ?? t('app_name')),
        actions: [
          if (widget.services.session.isOwner) IconButton(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: t('account'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AccountScreen(services: widget.services, locale: _locale),
              ),
            ),
          ),
          ...sessionActions(
            context: context,
            services: widget.services,
            locale: _locale,
            openSettings: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SettingsScreen(
                  services: widget.services,
                  locale: _locale,
                  onLocaleChanged: widget.onLocaleChanged,
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: !_session.allows(WorkspaceModule.sales) ? null : FloatingActionButton.extended(
        onPressed: _loading || _loadFailed ? null : _newSale,
        icon: const Icon(Icons.add_shopping_cart_outlined),
        label: Text(t('new_sale')),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _loadFailed
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(t('dashboard_load_failed'), textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          FilledButton(onPressed: _load, child: Text(t('retry'))),
                        ],
                      ),
                    ),
                  )
            : CustomScrollView(
                slivers: [
                  if (_session.canSeeTotals) SliverToBoxAdapter(child: _buildDashboard()),
                  SliverToBoxAdapter(child: _buildActionBar()),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                    sliver: _transactions.isEmpty
                        ? SliverToBoxAdapter(child: _buildEmptyState())
                        : SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) => _buildTransactionCard(_transactions[index]),
                              childCount: _transactions.length,
                            ),
                          ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildDashboard() {
    final sales = _summary['sales'] ?? 0;
    final expenses = _summary['expenses'] ?? 0;
    final int? profit = _summary['grossProfit'] as int?;
    final dues = _summary['outstandingDues'] ?? 0;
    final payables = (_summary['payables'] as int?) ?? 0;
    final now = DateTime.now();
    final salesToday = _transactions
        .where((r) =>
            r.type == TransactionType.sale &&
            r.createdAt.year == now.year &&
            r.createdAt.month == now.month &&
            r.createdAt.day == now.day)
        .length;

    final status = StatusColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: ResponsiveGrid(
        children: [
          StatTile(
            icon: Icons.point_of_sale_outlined,
            label: t('dashboard_sales_today'),
            value: money(sales),
            caption: t('dashboard_sales_count').replaceFirst('{count}', formatCount(salesToday, _locale)),
            emphasis: true,
          ),
          StatTile(
            icon: Icons.trending_up,
            label: t('dashboard_profit'),
            value: profit == null ? '—' : money(profit),
            caption: profit == null ? t('profit_cost_missing') : null,
            valueColor: profit == null || profit == 0 ? null : profit > 0 ? status.positive : status.negative,
          ),
          StatTile(
            icon: Icons.receipt_long_outlined,
            label: t('dashboard_expenses_today'),
            value: money(expenses),
            valueColor: expenses > 0 ? status.negative : null,
          ),
          StatTile(
            icon: Icons.pending_actions_outlined,
            label: t('dashboard_outstanding_dues'),
            value: money(dues),
            caption: dues > 0 ? t('dashboard_dues_hint') : null,
            valueColor: dues > 0 ? status.attention : null,
            onTap: _session.allows(WorkspaceModule.customers) ? _openCustomers : null,
          ),
          StatTile(
            icon: Icons.local_shipping_outlined,
            label: t('dashboard_payables'),
            value: money(payables),
          ),
          StatTile(
            icon: Icons.calendar_month_outlined,
            label: t('dashboard_sales_month'),
            value: money((_summary['monthSales'] as int?) ?? 0),
            caption: _session.canSeeReports ? t('dashboard_report_hint') : null,
            onTap: _session.canSeeReports ? _openReport : null,
          ),
        ],
      ),
    );
  }

  Widget _buildActionBar() {
    final s = _session;
    final actions = [
      if (s.allows(WorkspaceModule.sales)) ActionTile(icon: Icons.point_of_sale, label: t('pos'), onTap: _openPos),
      if (s.allows(WorkspaceModule.sales)) ActionTile(icon: Icons.sell_outlined, label: t('new_sale'), onTap: _newSale),
      if (s.allows(WorkspaceModule.expenses)) ActionTile(icon: Icons.receipt_long_outlined, label: t('new_expense'), onTap: _newExpense),
      if (s.allows(WorkspaceModule.purchases))
        ActionTile(icon: Icons.shopping_bag_outlined, label: t('new_purchase'), onTap: _newPurchase),
      if (s.allows(WorkspaceModule.customers)) ActionTile(icon: Icons.people_outline, label: t('customers'), onTap: _openCustomers),
      if (s.allows(WorkspaceModule.products)) ActionTile(icon: Icons.inventory_2_outlined, label: t('products'), onTap: _openProducts),
      if (s.allows(WorkspaceModule.products)) ActionTile(icon: Icons.warehouse_outlined, label: t('inventory'), onTap: _openInventory),
      if (s.isOwner) ActionTile(icon: Icons.engineering_outlined, label: t('staff'), onTap: _openStaff),
      if (s.allows(WorkspaceModule.sales)) ActionTile(icon: Icons.lock_clock_outlined, label: t('cash_close_title'), onTap: _openCashClose),
      if (s.canSeeReports) ActionTile(icon: Icons.insights_outlined, label: t('accounts_report'), onTap: _openReport),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(t('dashboard_actions')),
          ResponsiveGrid(minTileWidth: 104, children: actions),
          SectionHeading(t('dashboard_recent')),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_outlined, size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text(t('no_transactions'), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(t('no_transactions_hint'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionCard(TransactionRecord transaction) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final status = StatusColors.of(context);
    final (IconData icon, String kind, Color tone) = switch (transaction.type) {
      TransactionType.sale || TransactionType.serviceSale => (Icons.point_of_sale_outlined, t('kind_sale'), status.positive),
      TransactionType.paymentReceived => (Icons.payments_outlined, t('dues_payment_purpose'), status.positive),
      TransactionType.returnTransaction => (Icons.assignment_return_outlined, t('return_done'), status.negative),
      TransactionType.expense => (Icons.receipt_long_outlined, t('kind_expense'), status.negative),
      TransactionType.purchase => (Icons.shopping_bag_outlined, t('kind_purchase'), status.attention),
      _ => (Icons.swap_horiz, t('kind_other'), scheme.onSurfaceVariant),
    };
    final amount = transaction.type == TransactionType.paymentReceived ? transaction.paidMinor : transaction.totalMinor;
    final owing = transaction.dueMinor > 0 &&
        (transaction.paymentStatus == PaymentStatus.unpaid || transaction.paymentStatus == PaymentStatus.partial);
    final statusLabel = switch (transaction.type) {
      TransactionType.returnTransaction || TransactionType.paymentReceived => null,
      _ => t(transaction.paymentStatus == PaymentStatus.paid
          ? 'paid_status'
          : transaction.paymentStatus == PaymentStatus.partial
              ? 'partial_status'
              : 'unpaid_status'),
    };
    return Card(
      margin: const EdgeInsets.only(bottom: Space.sm),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: scheme.outlineVariant)),
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TransactionDetailsPage(transaction: transaction, locale: _locale, services: widget.services),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, size: 20, color: tone),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                          transaction.lines.first.description,
                          style: text.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      Text(money(amount), style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 2),
                    Row(children: [
                      Expanded(
                        child: Text(
                          [
                            kind,
                            '${formatDate(transaction.createdAt, _locale)} ${formatTime(transaction.createdAt, _locale)}',
                            if (transaction.lines.length > 1)
                              t('more_lines').replaceFirst('{count}', formatCount(transaction.lines.length - 1, _locale)),
                          ].join(' · '),
                          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (statusLabel != null) ...[
                        const SizedBox(width: Space.sm),
                        Text(statusLabel, style: text.labelMedium?.copyWith(color: owing ? status.attention : scheme.onSurfaceVariant)),
                      ],
                    ]),
                    if (owing)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '${t('due')}: ${money(transaction.dueMinor)}',
                          style: text.bodySmall?.copyWith(color: status.attention, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

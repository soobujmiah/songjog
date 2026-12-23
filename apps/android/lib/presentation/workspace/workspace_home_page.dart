import 'package:flutter/material.dart';

import '../../app/app_theme.dart';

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
          IconButton(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: t('account'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AccountScreen(services: widget.services, locale: _locale),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: t('settings'),
            onPressed: () => Navigator.of(context).push(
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
      floatingActionButton: FloatingActionButton.extended(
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
                  SliverToBoxAdapter(child: _buildDashboard()),
                  SliverToBoxAdapter(child: _buildActionBar()),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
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

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('dashboard_sales_today'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(money(sales), style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: StatusColors.of(context).positive)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('dashboard_expenses_today'), style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 4),
                    Text(money(expenses), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: StatusColors.of(context).negative)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('dashboard_profit'), style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 4),
                    Text(
                      profit == null
                          ? t('profit_cost_missing')
                          : sales == 0 ? t('no_financial_data') : money(profit),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: profit == null ? null : profit > 0 ? StatusColors.of(context).positive : profit < 0 ? StatusColors.of(context).negative : null,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('dashboard_outstanding_dues'), style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 4),
                    Text(
                      dues > 0 ? money(dues) : t('no_financial_data'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: dues > 0 ? StatusColors.of(context).attention : null),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('dashboard_payables'), style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 4),
                    Text(
                      payables > 0 ? money(payables) : t('no_financial_data'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final columns = constraints.maxWidth >= 600 && scale < 1.4
              ? 5
              : constraints.maxWidth >= 360 && scale < 1.4
                  ? 3
                  : 2;
          const spacing = 8.0;
          final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
          final actions = [
            _actionButton(Icons.sell_outlined, t('new_sale'), _newSale),
            _actionButton(Icons.emoji_objects, t('new_expense'), _newExpense),
            _actionButton(Icons.shopping_bag_outlined, t('new_purchase'), _newPurchase),
            _actionButton(Icons.people_outline, t('customers'), _openCustomers),
            _actionButton(Icons.inventory_2_outlined, t('products'), _openProducts),
            _actionButton(Icons.point_of_sale, t('pos'), _openPos),
            _actionButton(Icons.warehouse_outlined, t('inventory'), _openInventory),
            _actionButton(Icons.engineering_outlined, t('staff'), _openStaff),
            _actionButton(Icons.insights_outlined, t('accounts_report'), _openReport),
            _actionButton(Icons.lock_clock_outlined, t('cash_close_title'), _openCashClose),
          ];
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [for (final action in actions) SizedBox(width: width, child: action)],
          );
        },
      ),
    );
  }

  Widget _actionButton(IconData icon, String label, VoidCallback onTap) {
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                    child: Icon(icon, color: Theme.of(context).colorScheme.onPrimaryContainer),
                  ),
                  const SizedBox(height: 4),
                  Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
            ),
          ),
        ),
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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TransactionDetailsPage(transaction: transaction, locale: _locale, services: widget.services),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      transaction.lines.first.description,
                      style: Theme.of(context).textTheme.titleSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (transaction.lines.length > 1)
                    Text(
                      t('more_lines').replaceFirst('{count}', '${transaction.lines.length - 1}'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(money(transaction.totalMinor), style: Theme.of(context).textTheme.titleSmall),
                  Text(
                    t(transaction.paymentStatus.name == 'paid'
                        ? 'paid_status'
                        : transaction.paymentStatus.name == 'partial'
                            ? 'partial_status'
                            : 'unpaid_status'),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ],
              ),
              if (transaction.dueMinor > 0 &&
                  (transaction.paymentStatus == PaymentStatus.unpaid ||
                      transaction.paymentStatus == PaymentStatus.partial))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${t('due')}: ${money(transaction.dueMinor)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

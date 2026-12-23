import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../data/remote/api_client.dart';
import '../../data/remote/order_api.dart';
import '../../l10n/app_text.dart';
import '../auth/sign_in_screen.dart';
import '../common/ui_kit.dart';
import '../lms/lesson_media.dart';

/// "620.00" taka from the server to poisha.
int takaTextToMinor(String text) {
  final value = double.tryParse(text.trim());
  return value == null ? 0 : (value * 100).round();
}

/// The open part of an order's life; delivered and cancelled are finished.
bool isOpenOrder(String status) => status != 'delivered' && status != 'cancelled';

/// One order: when, what, how much, where it stands and what may happen next.
class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.order, required this.locale, required this.onMove, this.busy = false});

  final OrderSummary order;
  final AppLocale locale;
  final bool busy;
  final void Function(String to) onMove;

  String t(String key) => AppText.get(locale, key);

  String _title(OrderLine line) {
    final bn = line.titleBn;
    final en = line.titleEn;
    if (locale == AppLocale.english && en != null && en.isNotEmpty) return en;
    return bn ?? en ?? t('order_item_unnamed');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final open = isOpenOrder(order.status);
    final statusColor = order.status == 'cancelled'
        ? scheme.error
        : (order.status == 'delivered' ? scheme.primary : scheme.tertiary);
    return Card(
      key: Key('order_${order.orderId}'),
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${formatDate(order.createdAt, locale)} · ${formatTime(order.createdAt, locale)}',
                    style: text.labelLarge,
                  ),
                ),
                Chip(
                  label: Text(t('order_status_${order.status}')),
                  side: BorderSide(color: statusColor),
                  labelStyle: TextStyle(color: statusColor),
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            for (final line in order.items)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.xs),
                child: Row(
                  children: [
                    Expanded(child: Text('${_title(line)} × ${formatCount(line.quantity, locale)}')),
                    Text(formatMoney(takaTextToMinor(line.unitPrice) * line.quantity, locale)),
                  ],
                ),
              ),
            const Divider(),
            Row(
              children: [
                Expanded(child: Text(t('order_payment_${order.paymentMethod}'), style: text.bodySmall)),
                Text(
                  formatMoney(takaTextToMinor(order.total), locale),
                  style: text.titleMedium,
                ),
              ],
            ),
            if (open && order.deliveryDeadlineAt != null) ...[
              const SizedBox(height: Space.xs),
              Text(
                t('order_deliver_by')
                    .replaceFirst('{date}', formatDate(order.deliveryDeadlineAt!, locale))
                    .replaceFirst('{time}', formatTime(order.deliveryDeadlineAt!, locale)),
                style: text.bodySmall,
              ),
            ],
            if (order.nextStatuses.isNotEmpty) ...[
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final to in order.nextStatuses)
                    to == 'cancelled'
                        ? OutlinedButton(
                            key: Key('move_${order.orderId}_$to'),
                            onPressed: busy ? null : () => onMove(to),
                            style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
                            child: Text(t('order_action_cancelled')),
                          )
                        : FilledButton(
                            key: Key('move_${order.orderId}_$to'),
                            onPressed: busy ? null : () => onMove(to),
                            child: Text(t('order_action_$to')),
                          ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shared list behaviour for a customer's and a seller's orders.
abstract class _OrdersState<T extends StatefulWidget> extends State<T> {
  late final OrderApi api = OrderApi(services.auth);
  Future<List<OrderSummary>>? orders;
  String? busyOrderId;

  AppServices get services;
  AppLocale get locale;
  Future<List<OrderSummary>> load();

  String t(String key) => AppText.get(locale, key);

  void reload() {
    final next = load();
    setState(() {
      orders = next;
    });
  }

  Future<void> move(OrderSummary order, String to) async {
    if (busyOrderId != null) return;
    if (to == 'cancelled') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('order_cancel_title')),
          content: Text(t('order_cancel_message')),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(t('order_keep'))),
            FilledButton(
              key: const Key('confirm_cancel_order'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(t('order_action_cancelled')),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => busyOrderId = order.orderId);
    try {
      await api.changeStatus(order.orderId, to);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(t('order_moved').replaceFirst('{status}', t('order_status_$to')))));
      reload();
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(apiFailureText(error, locale))));
    } finally {
      if (mounted) setState(() => busyOrderId = null);
    }
  }

  Widget list({required IconData emptyIcon, required String emptyTitle, String? emptyMessage}) {
    return FutureBuilder<List<OrderSummary>>(
      future: orders,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final error = snapshot.error;
        if (error is ApiException && error.kind == ApiFailureKind.notConfigured) {
          return EmptyState(
            icon: Icons.cloud_off_outlined,
            title: t('online_not_configured_title'),
            message: t('online_not_configured_message'),
          );
        }
        if (error != null) {
          return LoadFailure(message: apiFailureText(error, locale), retryLabel: t('retry'), onRetry: reload);
        }
        final all = snapshot.data!;
        if (all.isEmpty) return EmptyState(icon: emptyIcon, title: emptyTitle, message: emptyMessage);
        final open = all.where((o) => isOpenOrder(o.status)).toList();
        final done = all.where((o) => !isOpenOrder(o.status)).toList();
        Widget card(OrderSummary order) => OrderCard(
              order: order,
              locale: locale,
              busy: busyOrderId == order.orderId,
              onMove: (to) => move(order, to),
            );
        return RefreshIndicator(
          onRefresh: () async => reload(),
          child: ListView(
            padding: const EdgeInsets.all(Space.md),
            children: [
              if (open.isNotEmpty) ...[
                Text('${t('orders_open')} (${formatCount(open.length, locale)})',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: Space.sm),
                for (final order in open) card(order),
                const SizedBox(height: Space.md),
              ],
              if (done.isNotEmpty) ...[
                Text('${t('orders_done')} (${formatCount(done.length, locale)})',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: Space.sm),
                for (final order in done) card(order),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Orders this account placed.
class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends _OrdersState<MyOrdersScreen> {
  @override
  AppServices get services => widget.services;
  @override
  AppLocale get locale => widget.locale;
  @override
  Future<List<OrderSummary>> load() => api.mine();

  @override
  void initState() {
    super.initState();
    orders = load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('my_orders'))),
      body: SafeArea(
        child: list(emptyIcon: Icons.receipt_long_outlined, emptyTitle: t('my_orders_empty')),
      ),
    );
  }
}

/// Orders placed with this account's seller role. Picks the seller role for
/// the session first; the server checks it belongs to this account.
class SellerOrdersScreen extends StatefulWidget {
  const SellerOrdersScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<SellerOrdersScreen> createState() => _SellerOrdersScreenState();
}

enum _SellerState { ready, noSellerRole }

class _SellerOrdersScreenState extends _OrdersState<SellerOrdersScreen> {
  _SellerState _state = _SellerState.ready;

  @override
  AppServices get services => widget.services;
  @override
  AppLocale get locale => widget.locale;

  @override
  Future<List<OrderSummary>> load() async {
    final auth = services.auth;
    final roles = await auth.roles();
    final sellers = roles.where((r) => r.type == 'merchant').toList();
    if (sellers.isEmpty) {
      if (mounted) setState(() => _state = _SellerState.noSellerRole);
      return const [];
    }
    final active = auth.session.value?.activeRoleId;
    if (!sellers.any((r) => r.id == active)) {
      await auth.switchRole(sellers.first.id);
    }
    return api.forMerchant();
  }

  @override
  void initState() {
    super.initState();
    orders = load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('seller_orders'))),
      body: SafeArea(
        child: _state == _SellerState.noSellerRole
            ? EmptyState(
                icon: Icons.storefront_outlined,
                title: t('seller_orders_no_role'),
                message: t('seller_orders_no_role_message'),
              )
            : list(
                emptyIcon: Icons.inbox_outlined,
                emptyTitle: t('seller_orders_empty'),
                emptyMessage: t('seller_orders_empty_message'),
              ),
      ),
    );
  }
}

/// For platform admins: sellers' NID submissions to check by hand.
class KycReviewScreen extends StatefulWidget {
  const KycReviewScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<KycReviewScreen> createState() => _KycReviewScreenState();
}

class _KycReviewScreenState extends State<KycReviewScreen> {
  late final KycReviewApi _api = KycReviewApi(widget.services.auth);
  late Future<List<PendingKyc>> _queue = _api.pending();
  String? _busy;

  String t(String key) => AppText.get(widget.locale, key);

  void _reload() {
    final next = _api.pending();
    setState(() {
      _queue = next;
    });
  }

  Future<void> _decide(PendingKyc item, bool verified) async {
    String? reason;
    if (verified) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('kyc_approve_title')),
          content: Text(t('kyc_approve_message').replaceFirst('{name}', item.businessName ?? item.phone)),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(t('cancel'))),
            FilledButton(
              key: const Key('confirm_kyc_approve'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(t('kyc_approve')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    } else {
      reason = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(t('kyc_reject_title')),
          children: [
            for (final key in kycRejectReasons)
              SimpleDialogOption(
                key: Key('reason_$key'),
                onPressed: () => Navigator.of(context).pop(key),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.xs),
                  child: Text(t(key.replaceAll('.', '_'))),
                ),
              ),
          ],
        ),
      );
      if (reason == null) return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = item.roleId);
    try {
      await _api.decide(item.roleId, verified: verified, reasonKey: reason);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(t(verified ? 'kyc_approved' : 'kyc_rejected'))));
      _reload();
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(apiFailureText(error, widget.locale))));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('kyc_review_title'))),
      body: SafeArea(
        child: FutureBuilder<List<PendingKyc>>(
          future: _queue,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final error = snapshot.error;
            if (error is ApiException && error.kind == ApiFailureKind.notFound) {
              return EmptyState(icon: Icons.lock_outline, title: t('kyc_admins_only'));
            }
            if (error != null) {
              return LoadFailure(message: apiFailureText(error, widget.locale), retryLabel: t('retry'), onRetry: _reload);
            }
            final items = snapshot.data!;
            if (items.isEmpty) {
              return EmptyState(icon: Icons.verified_user_outlined, title: t('kyc_queue_empty'));
            }
            return ListView(
              padding: const EdgeInsets.all(Space.md),
              children: [
                for (final item in items)
                  Card(
                    key: Key('kyc_${item.roleId}'),
                    child: Padding(
                      padding: const EdgeInsets.all(Space.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.businessName ?? t('kyc_unnamed_seller'), style: text.titleMedium),
                          const SizedBox(height: Space.xs),
                          Text('${t('kyc_phone')}: ${item.phone}'),
                          Text('${t('kyc_nid')}: ${item.nidNumber ?? '—'}'),
                          if (item.submittedAt != null)
                            Text('${t('kyc_submitted')}: ${formatDate(item.submittedAt!, widget.locale)}',
                                style: text.bodySmall),
                          const SizedBox(height: Space.sm),
                          Wrap(
                            spacing: Space.sm,
                            children: [
                              for (var i = 0; i < item.documentUrls.length; i++)
                                ActionChip(
                                  avatar: const Icon(Icons.description_outlined, size: 18),
                                  label: Text(t('kyc_document').replaceFirst('{n}', formatCount(i + 1, widget.locale))),
                                  onPressed: () => LessonMedia.openLink(Uri.parse(item.documentUrls[i])),
                                ),
                            ],
                          ),
                          const SizedBox(height: Space.sm),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  key: Key('kyc_reject_${item.roleId}'),
                                  onPressed: _busy == null ? () => _decide(item, false) : null,
                                  child: Text(t('kyc_reject')),
                                ),
                              ),
                              const SizedBox(width: Space.sm),
                              Expanded(
                                child: FilledButton(
                                  key: Key('kyc_approve_${item.roleId}'),
                                  onPressed: _busy == null ? () => _decide(item, true) : null,
                                  child: Text(t('kyc_approve')),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

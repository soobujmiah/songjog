import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/auth/auth_service.dart';
import '../../data/remote/order_api.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import '../lms/course_catalog_screen.dart';
import '../lms/my_learning_screen.dart';
import '../lms/teaching_screen.dart';
import '../orders/order_screens.dart';
import '../organization/organization_page_screens.dart';
import '../organization/organizations_screen.dart';
import 'sign_in_screen.dart';

/// The optional online account: sign in, see roles, open online learning,
/// sign out. Local workspace data is unaffected by any of this.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  Future<List<AccountRole>>? _roles;
  Future<bool>? _isAdmin;

  String t(String key) => AppText.get(widget.locale, key);
  AuthService get _auth => widget.services.auth;

  @override
  void initState() {
    super.initState();
    _auth.session.addListener(_onSession);
    _loadRoles();
  }

  @override
  void dispose() {
    _auth.session.removeListener(_onSession);
    super.dispose();
  }

  void _onSession() {
    if (!mounted) return;
    setState(_loadRoles);
  }

  void _loadRoles() {
    _roles = _auth.isSignedIn ? _auth.roles() : null;
    // Only platform admins get the review queue; anyone else gets "not found".
    _isAdmin = _auth.isSignedIn
        ? KycReviewApi(_auth).pending().then((_) => true, onError: (Object _) => false)
        : null;
  }

  Future<void> _signIn() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => SignInScreen(services: widget.services, locale: widget.locale),
      ),
    );
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('sign_out_confirm_title')),
        content: Text(t('sign_out_confirm_message')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('sign_out'))),
        ],
      ),
    );
    if (confirmed == true) await _auth.signOut();
  }

  void _push(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final session = _auth.current;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('account'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(Space.md),
                child: session == null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t('signed_out_title'), style: text.titleMedium),
                          const SizedBox(height: Space.sm),
                          Text(t('signed_out_message')),
                          const SizedBox(height: Space.md),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                            onPressed: _signIn,
                            icon: const Icon(Icons.login),
                            label: Text(t('sign_in')),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t('signed_in_as'), style: text.labelLarge),
                          const SizedBox(height: Space.xs),
                          Text(session.label, style: text.titleLarge),
                          const SizedBox(height: Space.md),
                          FutureBuilder<List<AccountRole>>(
                            future: _roles,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState != ConnectionState.done) {
                                return const LinearProgressIndicator();
                              }
                              if (snapshot.hasError) {
                                return Text(apiFailureText(snapshot.error!, widget.locale));
                              }
                              final roles = snapshot.data ?? const [];
                              if (roles.isEmpty) return Text(t('no_roles_yet'));
                              return Wrap(
                                spacing: Space.sm,
                                children: [
                                  for (final role in roles)
                                    Chip(label: Text(_roleLabel(role.type))),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: Space.md),
            ListTile(
              leading: const Icon(Icons.apartment_outlined),
              title: Text(t('my_organizations')),
              subtitle: Text(t('my_organizations_hint')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _push(OrganizationsScreen(services: widget.services, locale: widget.locale)),
            ),
            ListTile(
              key: const Key('open_page_search'),
              leading: const Icon(Icons.storefront_outlined),
              title: Text(t('page_search_title')),
              subtitle: Text(t('page_search_entry_hint')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _push(PageSearchScreen(services: widget.services, locale: widget.locale)),
            ),
            ListTile(
              key: const Key('open_my_orders'),
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(t('my_orders')),
              trailing: const Icon(Icons.chevron_right),
              enabled: session != null,
              onTap: () => _push(MyOrdersScreen(services: widget.services, locale: widget.locale)),
            ),
            ListTile(
              key: const Key('open_seller_orders'),
              leading: const Icon(Icons.inbox_outlined),
              title: Text(t('seller_orders')),
              trailing: const Icon(Icons.chevron_right),
              enabled: session != null,
              onTap: () => _push(SellerOrdersScreen(services: widget.services, locale: widget.locale)),
            ),
            FutureBuilder<bool>(
              future: _isAdmin,
              builder: (context, snapshot) => snapshot.data == true
                  ? ListTile(
                      key: const Key('open_kyc_review'),
                      leading: const Icon(Icons.verified_user_outlined),
                      title: Text(t('kyc_review_title')),
                      subtitle: Text(t('kyc_review_hint')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _push(KycReviewScreen(services: widget.services, locale: widget.locale)),
                    )
                  : const SizedBox.shrink(),
            ),
            const SizedBox(height: Space.md),
            Text(t('online_learning'), style: text.titleMedium),
            const SizedBox(height: Space.sm),
            ListTile(
              leading: const Icon(Icons.school_outlined),
              title: Text(t('browse_courses')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _push(CourseCatalogScreen(services: widget.services, locale: widget.locale)),
            ),
            ListTile(
              leading: const Icon(Icons.play_lesson_outlined),
              title: Text(t('my_learning')),
              trailing: const Icon(Icons.chevron_right),
              enabled: session != null,
              onTap: () => _push(MyLearningScreen(services: widget.services, locale: widget.locale)),
            ),
            ListTile(
              leading: const Icon(Icons.cast_for_education_outlined),
              title: Text(t('teaching')),
              trailing: const Icon(Icons.chevron_right),
              enabled: session != null,
              onTap: () => _push(TeachingScreen(services: widget.services, locale: widget.locale)),
            ),
            if (session != null) ...[
              const Divider(height: Space.xl),
              ListTile(
                leading: const Icon(Icons.logout),
                title: Text(t('sign_out')),
                onTap: _signOut,
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _roleLabel(String type) {
    const known = {'customer', 'merchant', 'rider', 'professional'};
    return known.contains(type) ? t('role_$type') : type;
  }
}

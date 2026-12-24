import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/business_profile.dart';
import '../../l10n/app_text.dart';
import '../auth/sign_in_screen.dart';
import '../onboarding/onboarding_screen.dart';
import 'intro_tour_screen.dart';
import '../settings/settings_screen.dart';
import '../workspace/workspace_shell.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({
    super.key,
    required this.services,
    this.locale = AppLocale.bangla,
    this.onLocaleChanged,
  });

  final AppServices services;
  final AppLocale locale;
  final ValueChanged<AppLocale>? onLocaleChanged;

  String t(String key) => AppText.get(locale, key);

  Future<void> _startOnboarding(BuildContext context) async {
    final completed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => OnboardingScreen(
          service: services.onboarding,
          locale: locale,
          diagnostics: services.diagnostics,
        ),
      ),
    );
    if (completed == true && context.mounted) {
      // A completed onboarding replaces the welcome page: the workspace
      // home is where the owner works from here on.
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => WorkspaceShell(
            services: services,
            locale: locale,
            onLocaleChanged: onLocaleChanged,
          ),
        ),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('workspace_saved'))),
      );
    }
  }

  /// Opens a ready workspace for someone who only keeps their own money or
  /// receives services, with no business details to fill in.
  Future<void> _startSimple(BuildContext context, BusinessType type) async {
    final name = await _askName(context, type);
    if (name == null || !context.mounted) return;
    await services.onboarding.createOwnerWorkspace(name: name, workspaceKind: WorkspaceKind.business, businessType: type);
    if (!context.mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => WorkspaceShell(services: services, locale: locale, onLocaleChanged: onLocaleChanged),
    ));
  }

  Future<String?> _askName(BuildContext context, BusinessType type) async {
    final box = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('welcome_your_name')),
        content: TextField(
          key: const Key('welcome_name'),
          controller: box,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(helperText: t(type == BusinessType.member ? 'welcome_name_hint_member' : 'welcome_name_hint_personal')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('cancel'))),
          FilledButton(
            key: const Key('welcome_name_go'),
            onPressed: () {
              if (box.text.trim().isNotEmpty) Navigator.pop(ctx, box.text.trim());
            },
            child: Text(t('continue')),
          ),
        ],
      ),
    );
    // The dialog's closing animation still shows the box, so it is left
    // for the garbage collector rather than disposed here.
    return name;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget choice({required Key key, required IconData icon, required String title, required String body, required VoidCallback onTap}) => Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                CircleAvatar(radius: 24, child: Icon(icon)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(body, style: text.bodyMedium),
                  ]),
                ),
                const Icon(Icons.chevron_right),
              ]),
            ),
          ),
        );
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: t('settings'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SettingsScreen(
                  services: services,
                  locale: locale,
                  onLocaleChanged: onLocaleChanged,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Row(children: [
              Image.asset('assets/brand/logo.png', width: 56, height: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('app_name'), style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  Text(t('tagline'), style: text.bodyMedium),
                ]),
              ),
            ]),
            const SizedBox(height: 28),
            Text(t('welcome_who'), style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(t('welcome_who_hint'), style: text.bodyMedium),
            const SizedBox(height: 16),
            choice(
              key: const Key('welcome_provider'),
              icon: Icons.storefront_outlined,
              title: t('welcome_provider'),
              body: t('welcome_provider_body'),
              onTap: () => _startOnboarding(context),
            ),
            choice(
              key: const Key('welcome_member'),
              icon: Icons.school_outlined,
              title: t('welcome_member'),
              body: t('welcome_member_body'),
              onTap: () => _startSimple(context, BusinessType.member),
            ),
            choice(
              key: const Key('welcome_personal'),
              icon: Icons.account_balance_wallet_outlined,
              title: t('welcome_personal'),
              body: t('welcome_personal_body'),
              onTap: () => _startSimple(context, BusinessType.personal),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const Key('welcome_login'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => SignInScreen(services: services, locale: locale),
              )),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(t('login')),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('welcome_tour'),
              onPressed: () async {
                final start = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
                  builder: (_) => IntroTourScreen(locale: locale),
                ));
                if (start == true && context.mounted) await _startOnboarding(context);
              },
              child: Text(t('take_tour')),
            ),
          ],
        ),
      ),
    );
  }
}

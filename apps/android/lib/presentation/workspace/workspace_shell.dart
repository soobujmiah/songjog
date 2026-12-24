import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/business_profile.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import '../institution/institution_dashboard_page.dart';
import '../member/member_home_screen.dart';
import '../personal/personal_home_screen.dart';
import 'module_picker_screen.dart';
import 'workspace_home_page.dart';

/// Picks the dashboard that fits the saved organization type: the sales-first
/// owner dashboard for shops and service businesses, the institution
/// dashboard (students, patients or members) for everything else.
class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    super.key,
    required this.services,
    this.locale = AppLocale.bangla,
    this.onLocaleChanged,
  });

  final AppServices services;
  final AppLocale locale;
  final ValueChanged<AppLocale>? onLocaleChanged;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  late Future<(BusinessProfile?, List<WorkspaceModule>?)> _data = _fetch();

  Future<(BusinessProfile?, List<WorkspaceModule>?)> _fetch() async {
    final profile = await widget.services.repository.getProfile();
    final modules = await widget.services.settings.customModules();
    return (profile, modules);
  }

  void _reload() => setState(() {
        _data = _fetch();
      });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: widget.services.session.current,
      builder: (context, staff, _) => KeyedSubtree(key: ValueKey(staff?.staffId ?? 'owner'), child: _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    return FutureBuilder<(BusinessProfile?, List<WorkspaceModule>?)>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final profile = snapshot.data?.$1;
        final modules = snapshot.data?.$2;
        if (snapshot.hasError || profile == null) {
          return Scaffold(
            body: SafeArea(
              child: LoadFailure(
                message: AppText.get(widget.locale, 'dashboard_load_failed'),
                retryLabel: AppText.get(widget.locale, 'retry'),
                onRetry: _reload,
              ),
            ),
          );
        }
        if (profile.businessType == BusinessType.member) {
          return MemberHomeScreen(services: widget.services, locale: widget.locale, onLocaleChanged: widget.onLocaleChanged);
        }
        if (profile.businessType == BusinessType.personal) {
          return PersonalHomeScreen(services: widget.services, locale: widget.locale, onLocaleChanged: widget.onLocaleChanged);
        }
        if (profile.businessType == BusinessType.other && modules == null) {
          return ModulePickerScreen(
            services: widget.services,
            locale: widget.locale,
            initial: WorkspaceProfileRegistry.suggestedFor(profile.workspaceKind),
            firstTime: true,
            onSaved: _reload,
          );
        }
        final workspace = widget.services.session.limit(WorkspaceProfileRegistry.forProfile(profile, customModules: modules));
        if (workspace.isInstitution) {
          return InstitutionDashboardPage(
            services: widget.services,
            profile: profile,
            workspace: workspace,
            locale: widget.locale,
            onLocaleChanged: widget.onLocaleChanged,
            onModulesChanged: _reload,
          );
        }
        return WorkspaceHomePage(
          services: widget.services,
          locale: widget.locale,
          onLocaleChanged: widget.onLocaleChanged,
        );
      },
    );
  }
}

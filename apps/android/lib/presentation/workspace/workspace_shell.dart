import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/business_profile.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import '../institution/institution_dashboard_page.dart';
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
  late Future<BusinessProfile?> _profile = widget.services.repository.getProfile();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<BusinessProfile?>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final profile = snapshot.data;
        if (snapshot.hasError || profile == null) {
          return Scaffold(
            body: SafeArea(
              child: LoadFailure(
                message: AppText.get(widget.locale, 'dashboard_load_failed'),
                retryLabel: AppText.get(widget.locale, 'retry'),
                onRetry: () => setState(() {
                  _profile = widget.services.repository.getProfile();
                }),
              ),
            ),
          );
        }
        final workspace = WorkspaceProfileRegistry.forProfile(profile);
        if (workspace.isInstitution) {
          return InstitutionDashboardPage(
            services: widget.services,
            profile: profile,
            workspace: workspace,
            locale: widget.locale,
            onLocaleChanged: widget.onLocaleChanged,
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

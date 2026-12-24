import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

IconData moduleIcon(WorkspaceModule module) => switch (module) {
      WorkspaceModule.sales => Icons.point_of_sale,
      WorkspaceModule.serviceSales => Icons.handyman_outlined,
      WorkspaceModule.products => Icons.inventory_2_outlined,
      WorkspaceModule.purchases => Icons.shopping_bag_outlined,
      WorkspaceModule.customers => Icons.people_outline,
      WorkspaceModule.expenses => Icons.receipt_long_outlined,
      WorkspaceModule.people => Icons.badge_outlined,
      WorkspaceModule.groups => Icons.groups_outlined,
      WorkspaceModule.attendance => Icons.fact_check_outlined,
      WorkspaceModule.collections => Icons.payments_outlined,
      WorkspaceModule.programs => Icons.menu_book_outlined,
      WorkspaceModule.appointments => Icons.event_note_outlined,
      WorkspaceModule.notices => Icons.campaign_outlined,
      WorkspaceModule.routine => Icons.schedule_outlined,
      WorkspaceModule.exams => Icons.assignment_outlined,
      WorkspaceModule.certificates => Icons.workspace_premium_outlined,
      WorkspaceModule.prescriptions => Icons.receipt_long_outlined,
      WorkspaceModule.medicineStore => Icons.medication_outlined,
      WorkspaceModule.onlineCourses => Icons.cast_for_education_outlined,
      WorkspaceModule.staff => Icons.engineering_outlined,
      WorkspaceModule.donations => Icons.volunteer_activism_outlined,
      WorkspaceModule.projects => Icons.account_tree_outlined,
      WorkspaceModule.beneficiaries => Icons.diversity_1_outlined,
      WorkspaceModule.meetings => Icons.groups_2_outlined,
      WorkspaceModule.committee => Icons.how_to_reg_outlined,
      WorkspaceModule.elections => Icons.how_to_vote_outlined,
      WorkspaceModule.events => Icons.event_available_outlined,
      WorkspaceModule.beds => Icons.bed_outlined,
      WorkspaceModule.ambulance => Icons.airport_shuttle_outlined,
    };

/// Lets an "other" organization build its own dashboard by switching
/// modules on and off. Nothing is deleted when a module is switched off;
/// its records stay and come back when it is switched on again.
class ModulePickerScreen extends StatefulWidget {
  const ModulePickerScreen({
    super.key,
    required this.services,
    required this.initial,
    this.locale = AppLocale.bangla,
    this.firstTime = false,
    this.onSaved,
  });

  final AppServices services;
  final List<WorkspaceModule> initial;
  final AppLocale locale;

  /// Shown before the first dashboard, with a welcome line and no back.
  final bool firstTime;

  /// Called after saving instead of closing the screen (first time, when
  /// the picker is the whole page).
  final VoidCallback? onSaved;

  @override
  State<ModulePickerScreen> createState() => _ModulePickerScreenState();
}

class _ModulePickerScreenState extends State<ModulePickerScreen> {
  late final Set<WorkspaceModule> _chosen = {...widget.initial};
  bool _saving = false;

  String t(String key) => AppText.get(widget.locale, key);

  Future<void> _save() async {
    if (_chosen.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.services.settings.saveCustomModules([
        for (final m in WorkspaceProfileRegistry.customizable)
          if (_chosen.contains(m)) m,
      ]);
      if (!mounted) return;
      if (widget.onSaved != null) {
        widget.onSaved!();
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.firstTime,
        title: Text(t('modules_title')),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.xl),
          children: [
            Text(t(widget.firstTime ? 'modules_first_time' : 'modules_explainer')),
            const SizedBox(height: Space.md),
            for (final m in WorkspaceProfileRegistry.customizable)
              CheckboxListTile(
                key: ValueKey('module_${m.name}'),
                secondary: Icon(moduleIcon(m)),
                title: Text(t('module_${m.name}')),
                subtitle: Text(t('module_${m.name}_hint'), style: text.bodySmall),
                value: _chosen.contains(m),
                onChanged: (on) => setState(() {
                  if (on == true) {
                    _chosen.add(m);
                  } else {
                    _chosen.remove(m);
                  }
                }),
              ),
            if (_chosen.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Space.sm),
                child: Text(t('modules_pick_one'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: Space.md),
            FilledButton(
              key: const Key('modules_save'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _chosen.isEmpty || _saving ? null : _save,
              child: Text(t('modules_save')),
            ),
          ],
        ),
      ),
    );
  }
}

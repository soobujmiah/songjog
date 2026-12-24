import 'package:flutter/material.dart';

import '../../application/security/app_lock.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// Covers the app while it is locked and asks for the phone's screen lock.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.lock, required this.locale, this.title});

  final AppLock lock;
  final AppLocale locale;

  /// The workspace name, shown so the owner knows which app this is.
  final String? title;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool _asking = false;
  bool _failed = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_asking) return;
    setState(() {
      _asking = true;
      _failed = false;
    });
    final passed = await widget.lock.unlock(t('app_lock_reason'));
    if (mounted) {
      setState(() {
        _asking = false;
        _failed = !passed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 56, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: Space.md),
                Text(widget.title ?? t('app_name'), style: text.headlineSmall, textAlign: TextAlign.center),
                const SizedBox(height: Space.sm),
                Text(t('app_locked_message'), textAlign: TextAlign.center),
                if (_failed) ...[
                  const SizedBox(height: Space.sm),
                  Text(t('app_unlock_failed'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: Space.lg),
                FilledButton.icon(
                  key: const Key('app_unlock'),
                  style: FilledButton.styleFrom(minimumSize: const Size(220, Space.touch)),
                  onPressed: _asking ? null : _unlock,
                  icon: const Icon(Icons.fingerprint),
                  label: Text(t('app_unlock')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

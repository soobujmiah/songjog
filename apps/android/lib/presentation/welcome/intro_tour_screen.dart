import 'package:flutter/material.dart';

import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// A short look at what Songjog does, before making an account. The last
/// page starts setup; returns true when the person chose to start.
class IntroTourScreen extends StatefulWidget {
  const IntroTourScreen({super.key, this.locale = AppLocale.bangla});

  final AppLocale locale;

  @override
  State<IntroTourScreen> createState() => _IntroTourScreenState();
}

class _IntroTourScreenState extends State<IntroTourScreen> {
  final _pages = PageController();
  int _index = 0;

  static const _slides = [
    (Icons.storefront_outlined, 'tour_1_title', 'tour_1_body'),
    (Icons.school_outlined, 'tour_2_title', 'tour_2_body'),
    (Icons.receipt_long_outlined, 'tour_3_title', 'tour_3_body'),
    (Icons.lock_outline, 'tour_4_title', 'tour_4_body'),
  ];

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final last = _index == _slides.length - 1;
    return Scaffold(
      appBar: AppBar(
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(t('tour_skip'))),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _index = i),
                children: [
                  for (final (icon, title, body) in _slides)
                    Padding(
                      padding: const EdgeInsets.all(Space.xl),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 120,
                            height: 120,
                            decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
                            child: Icon(icon, size: 60, color: scheme.onPrimaryContainer),
                          ),
                          const SizedBox(height: Space.xl),
                          Text(t(title), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                          const SizedBox(height: Space.md),
                          Text(t(body), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _slides.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _index ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _index ? scheme.primary : scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: FilledButton(
                key: const Key('tour_next'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                onPressed: () => last
                    ? Navigator.of(context).pop(true)
                    : _pages.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                child: Text(t(last ? 'create_account' : 'tour_next')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

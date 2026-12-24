import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/app_theme.dart';
import '../../app/theme_design.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import 'document_style_screen.dart';

/// Lets the owner make the app their own: a ready colour theme or any
/// colour, corner shape, card borders, text size and a background picture.
/// A live sample shows the result in light and dark before saving.
class ThemeDesignerScreen extends StatefulWidget {
  const ThemeDesignerScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  /// Saves the design for the next start. A seam for tests.
  static Future<void> Function(ThemeDesign design) persist = ThemeDesignStore.save;

  @override
  State<ThemeDesignerScreen> createState() => _ThemeDesignerScreenState();
}

class _ThemeDesignerScreenState extends State<ThemeDesignerScreen> {
  late ThemeDesign _design = widget.services.themeDesign.value;
  bool _saving = false;

  String t(String key) => AppText.get(widget.locale, key);

  Future<void> _pickPicture() async {
    final messenger = ScaffoldMessenger.of(context);
    final bytes = await LogoFiles.pick();
    if (bytes == null) return;
    try {
      final small = await shrinkLogo(bytes, maxSide: 900);
      if (mounted) setState(() => _design = _design.copyWith(background: () => small));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t('document_logo_failed'))));
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ThemeDesignerScreen.persist(_design);
      widget.services.setThemeDesign(_design);
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(t('theme_saved'))));
    } catch (_) {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(t('theme_save_failed'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget heading(String s) => Padding(padding: const EdgeInsets.only(top: Space.lg, bottom: Space.sm), child: Text(s, style: text.titleSmall));
    return Scaffold(
      appBar: AppBar(
        title: Text(t('theme_designer')),
        actions: [
          TextButton(
            key: const Key('theme_reset'),
            onPressed: () => setState(() => _design = const ThemeDesign()),
            child: Text(t('theme_reset')),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            Text(t('theme_designer_hint'), style: text.bodySmall),
            heading(t('theme_preview')),
            Row(children: [
              Expanded(child: _Sample(design: _design, dark: false, label: t('theme_light'), t: t)),
              const SizedBox(width: Space.sm),
              Expanded(child: _Sample(design: _design, dark: true, label: t('theme_dark'), t: t)),
            ]),
            heading(t('theme_colours')),
            Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
              for (final (key, colour) in ThemeDesign.presets)
                Tooltip(
                  message: t(key),
                  child: InkWell(
                    key: Key('theme_preset_${colour.toRadixString(16)}'),
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _design = _design.copyWith(seed: colour)),
                    child: CircleAvatar(
                      radius: 22,
                      backgroundColor: Color(colour),
                      child: _design.seed == colour ? const Icon(Icons.check, color: Colors.white) : null,
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: Space.sm),
            Text(t('theme_own_colour'), style: text.bodyMedium),
            Slider(
              key: const Key('theme_hue'),
              value: HSVColor.fromColor(Color(_design.seed)).hue,
              max: 359,
              onChanged: (h) => setState(() => _design = _design.copyWith(seed: HSVColor.fromAHSV(1, h, 0.75, 0.6).toColor().toARGB32())),
            ),
            heading(t('theme_corners')),
            SegmentedButton<ThemeCorners>(
              segments: [for (final c in ThemeCorners.values) ButtonSegment(value: c, label: Text(t('theme_corners_${c.name}')))],
              selected: {_design.corners},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _design = _design.copyWith(corners: s.first)),
            ),
            SwitchListTile(
              key: const Key('theme_borders'),
              contentPadding: EdgeInsets.zero,
              value: _design.cardBorders,
              title: Text(t('theme_card_borders')),
              onChanged: (v) => setState(() => _design = _design.copyWith(cardBorders: v)),
            ),
            heading(t('theme_text_size')),
            Row(children: [
              const Icon(Icons.text_decrease, size: 18),
              Expanded(
                child: Slider(
                  key: const Key('theme_text'),
                  value: _design.textScale,
                  min: 0.9,
                  max: 1.3,
                  divisions: 4,
                  onChanged: (v) => setState(() => _design = _design.copyWith(textScale: v)),
                ),
              ),
              const Icon(Icons.text_increase, size: 18),
            ]),
            heading(t('theme_background')),
            Text(t('theme_background_hint'), style: text.bodySmall),
            const SizedBox(height: Space.sm),
            Row(children: [
              Container(
                width: 96,
                height: 64,
                decoration: BoxDecoration(
                  border: Border.all(color: Theme.of(context).dividerColor),
                  borderRadius: BorderRadius.circular(8),
                  image: _design.background == null ? null : DecorationImage(image: MemoryImage(_design.background!), fit: BoxFit.cover),
                ),
                child: _design.background == null ? const Icon(Icons.wallpaper_outlined) : null,
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Wrap(spacing: Space.sm, children: [
                  OutlinedButton(key: const Key('theme_pick_picture'), onPressed: _pickPicture, child: Text(t('theme_pick_picture'))),
                  if (_design.background != null)
                    TextButton(
                      onPressed: () => setState(() => _design = _design.copyWith(background: () => null)),
                      child: Text(t('document_logo_remove')),
                    ),
                ]),
              ),
            ]),
            if (_design.background != null) ...[
              const SizedBox(height: Space.sm),
              Text(t('theme_background_strength'), style: text.bodyMedium),
              Slider(
                value: _design.backgroundStrength,
                min: 0.1,
                max: 0.6,
                onChanged: (v) => setState(() => _design = _design.copyWith(backgroundStrength: v)),
              ),
            ],
            const SizedBox(height: Space.lg),
            FilledButton(
              key: const Key('theme_save'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _saving ? null : _save,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small screen drawn with the design, so changes show at once.
class _Sample extends StatelessWidget {
  const _Sample({required this.design, required this.dark, required this.label, required this.t});

  final ThemeDesign design;
  final bool dark;
  final String label;
  final String Function(String) t;

  @override
  Widget build(BuildContext context) {
    final theme = dark ? AppTheme.dark(design) : AppTheme.light(design);
    final scheme = theme.colorScheme;
    final Uint8List? picture = design.background;
    return Theme(
      data: theme,
      child: Container(
        height: 190,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(design.radius + 4),
          border: Border.all(color: scheme.outlineVariant),
          image: picture == null
              ? null
              : DecorationImage(
                  image: MemoryImage(picture),
                  fit: BoxFit.cover,
                  colorFilter: ColorFilter.mode(scheme.surface.withValues(alpha: 1 - design.backgroundStrength), BlendMode.srcOver),
                ),
        ),
        padding: const EdgeInsets.all(Space.sm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(label, style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurface)),
          const SizedBox(height: 6),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                Icon(Icons.account_balance_wallet_outlined, color: scheme.primary, size: 20),
                const SizedBox(width: 6),
                Expanded(child: Text(t('theme_sample_card'), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall)),
              ]),
            ),
          ),
          const Spacer(),
          FilledButton(onPressed: () {}, child: Text(t('theme_sample_button'), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }
}

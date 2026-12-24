import 'package:flutter/material.dart';

import '../../application/sale/sale_service.dart';
import '../../l10n/app_text.dart';

/// Shared spacing scale so screens stop inventing their own paddings.
class Space {
  const Space._();
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;

  /// Minimum touch target (Material accessibility guidance).
  static const double touch = 48;
}

String formatMoney(int minor, AppLocale locale) {
  final taka = minorToTaka(minor);
  return locale == AppLocale.bangla ? '৳${toBanglaDigits(taka)}' : 'BDT $taka';
}

/// A grade point to two places.
String formatGpa(double gpa, AppLocale locale) {
  final value = gpa.toStringAsFixed(2);
  return locale == AppLocale.bangla ? toBanglaDigits(value) : value;
}

/// Marks: whole numbers plain, halves to one place; a dash when missing.
String formatMark(double? mark, AppLocale locale) {
  if (mark == null) return '—';
  final value = mark == mark.roundToDouble() ? mark.toStringAsFixed(0) : mark.toStringAsFixed(1);
  return locale == AppLocale.bangla ? toBanglaDigits(value) : value;
}

/// A quantity: whole numbers without decimals, fractions to two places.
String formatQuantity(double value, AppLocale locale) {
  final text = value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);
  return locale == AppLocale.bangla ? toBanglaDigits(text) : text;
}

String formatCount(int value, AppLocale locale) =>
    locale == AppLocale.bangla ? toBanglaDigits('$value') : '$value';

String _two(int value) => value.toString().padLeft(2, '0');

/// Day/month/year, digits in the active script.
String formatDate(DateTime value, AppLocale locale) {
  final text = '${_two(value.day)}/${_two(value.month)}/${value.year}';
  return locale == AppLocale.bangla ? toBanglaDigits(text) : text;
}

String formatTime(DateTime value, AppLocale locale) {
  final text = '${_two(value.hour)}:${_two(value.minute)}';
  return locale == AppLocale.bangla ? toBanglaDigits(text) : text;
}

/// A labelled figure on a dashboard. Every tile has the same height and the
/// same three lines (label, figure, note), so a grid of them lines up. A
/// figure too wide for the tile is scaled down, never wrapped. Tone is shown
/// with an icon and text, never by colour alone.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.caption,
    this.emphasis = false,
    this.valueColor,
    this.onTap,
  });

  /// Height of one tile at normal text size.
  static const baseHeight = 116.0;

  final IconData icon;
  final String label;
  final String value;
  final String? caption;
  final bool emphasis;

  /// Colour for the figure, such as money in or out; the label still says it.
  final Color? valueColor;

  /// Opens the list behind the figure.
  final VoidCallback? onTap;

  static double heightFor(BuildContext context) =>
      baseHeight * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.8);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final ink = emphasis ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: ink),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelLarge?.copyWith(color: ink),
                ),
              ),
              if (onTap != null) Icon(Icons.chevron_right, size: 18, color: ink),
            ],
          ),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: text.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: valueColor ?? (emphasis ? scheme.onPrimaryContainer : scheme.onSurface),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            caption ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(color: ink),
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      button: onTap != null,
      label: '$label: $value${caption == null ? '' : ', $caption'}',
      onTap: onTap,
      excludeSemantics: true,
      child: SizedBox(
        height: heightFor(context),
        child: Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          color: emphasis ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          child: onTap == null ? body : InkWell(onTap: onTap, child: body),
        ),
      ),
    );
  }
}

/// Two-column (wider screens: three or four) grid of equal tiles.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({super.key, required this.children, this.minTileWidth = 160});

  final List<Widget> children;
  final double minTileWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final effectiveMin = minTileWidth * (scale > 1.3 ? 1.6 : 1);
        final columns = (constraints.maxWidth / effectiveMin).floor().clamp(1, 4);
        final width = (constraints.maxWidth - Space.sm * (columns - 1)) / columns;
        return Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [for (final child in children) SizedBox(width: width, child: child)],
        );
      },
    );
  }
}

/// A shortcut on a dashboard: icon over a two-line label, all the same size.
class ActionTile extends StatelessWidget {
  const ActionTile({super.key, required this.icon, required this.label, required this.onTap});

  static const baseHeight = 96.0;

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.8);
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: SizedBox(
        height: baseHeight * scale,
        child: Material(
          color: scheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.xs, vertical: Space.sm),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(10)),
                    child: Icon(icon, size: 20, color: scheme.onPrimaryContainer),
                  ),
                  const SizedBox(height: Space.xs + 2),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(height: 1.25),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A section heading on a dashboard, the same everywhere.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: Space.lg, bottom: Space.sm),
        child: Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
          ?action,
        ]),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: Space.md),
            Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
            if (message != null) ...[
              const SizedBox(height: Space.sm),
              Text(message!, textAlign: TextAlign.center),
            ],
            if (action != null) ...[
              const SizedBox(height: Space.lg),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

class LoadFailure extends StatelessWidget {
  const LoadFailure({super.key, required this.message, required this.retryLabel, required this.onRetry});

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: Space.md),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: Space.md),
            FilledButton(onPressed: onRetry, child: Text(retryLabel)),
          ],
        ),
      ),
    );
  }
}

/// Unique-enough local id: time plus a per-process counter.
String newLocalId(String prefix) {
  _idCounter = (_idCounter + 1) % 100000;
  return '$prefix-${DateTime.now().microsecondsSinceEpoch}-$_idCounter';
}

int _idCounter = 0;

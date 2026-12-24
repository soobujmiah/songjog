import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../domain/models/own_page.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import '../lms/lesson_media.dart';
import '../organization/organization_page_screens.dart' show phoneUri, whatsappUri;

/// What a visitor sees on the organization's own page. With [poster] on it
/// is laid out as one tall picture for sharing, with contact lines in place
/// of buttons.
class OwnPageView extends StatelessWidget {
  const OwnPageView({
    super.key,
    required this.page,
    required this.name,
    required this.accent,
    required this.locale,
    this.typeLabel = '',
    this.phone,
    this.address,
    this.logo,
    this.photos = const {},
    this.poster = false,
    this.now,
  });

  final OwnPage page;
  final String name;
  final Color accent;
  final AppLocale locale;
  final String typeLabel;
  final String? phone;
  final String? address;
  final Uint8List? logo;
  final Map<String, Uint8List> photos;
  final bool poster;
  final DateTime? now;

  String t(String key) => AppText.get(locale, key);

  Future<void> _open(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    final opened = await LessonMedia.openLink(uri);
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(t('page_link_failed'))));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final today = now ?? DateTime.now();
    final offers = [for (final o in page.offers) if (!o.isOver(today)) o];
    final dark = Color.lerp(accent, Colors.black, 0.4)!;
    final initial = name.isEmpty ? '?' : name.characters.first;

    final header = Container(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, Space.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [accent, dark], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                child: logo == null
                    ? Text(initial, style: text.headlineMedium?.copyWith(color: accent, fontWeight: FontWeight.w700))
                    : Padding(padding: const EdgeInsets.all(6), child: Image.memory(logo!, fit: BoxFit.contain)),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: text.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                    if (typeLabel.isNotEmpty)
                      Text(typeLabel, style: text.labelLarge?.copyWith(color: Colors.white.withValues(alpha: 0.85))),
                  ],
                ),
              ),
            ],
          ),
          if (page.tagline != null) ...[
            const SizedBox(height: Space.md),
            Text(page.tagline!, style: text.titleMedium?.copyWith(color: Colors.white)),
          ],
        ],
      ),
    );

    final contacts = <Widget>[
      if (phone != null && phone!.trim().isNotEmpty)
        _Contact(
            key: const Key('own_page_call'),
            icon: Icons.call,
            label: poster ? phone! : t('page_call'),
            accent: accent,
            onTap: poster ? null : () => _open(context, phoneUri(phone!))),
      if (page.whatsapp != null)
        _Contact(
            key: const Key('own_page_whatsapp'),
            icon: Icons.chat,
            label: poster ? '${t('page_whatsapp')}: ${page.whatsapp!}' : t('page_whatsapp'),
            accent: accent,
            onTap: poster ? null : () => _open(context, whatsappUri(page.whatsapp!))),
      if (page.mapUrl != null && !poster)
        _Contact(
            key: const Key('own_page_map'),
            icon: Icons.map_outlined,
            label: t('page_map'),
            accent: accent,
            onTap: () => _open(context, Uri.parse(page.mapUrl!))),
      if (page.facebookUrl != null && !poster)
        _Contact(
            key: const Key('own_page_facebook'),
            icon: Icons.public,
            label: t('page_facebook'),
            accent: accent,
            onTap: () => _open(context, Uri.parse(page.facebookUrl!))),
    ];

    Widget heading(String label) => Padding(
          padding: const EdgeInsets.only(top: Space.lg, bottom: Space.sm),
          child: Text(label, style: text.titleMedium?.copyWith(color: accent, fontWeight: FontWeight.w700)),
        );

    final shown = [for (final id in page.photoIds) if (photos[id] != null) photos[id]!];
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (contacts.isNotEmpty) Wrap(spacing: Space.sm, runSpacing: Space.sm, children: contacts),
          if (offers.isNotEmpty) ...[
            heading(t('own_page_offers')),
            for (final o in offers)
              Container(
                margin: const EdgeInsets.only(bottom: Space.sm),
                padding: const EdgeInsets.all(Space.md),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.1),
                  border: Border.all(color: accent.withValues(alpha: 0.5)),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.local_offer, color: accent),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(o.title, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          if (o.details != null) Text(o.details!),
                          if (o.until != null)
                            Text(t('own_page_offer_until').replaceFirst('{date}', formatDate(o.until!, locale)),
                                style: text.bodySmall?.copyWith(color: accent)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (page.items.isNotEmpty) ...[
            heading(t('own_page_items')),
            for (final item in page.items)
              Container(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor))),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.name, style: text.bodyLarge),
                          if (item.note != null) Text(item.note!, style: text.bodySmall),
                        ],
                      ),
                    ),
                    if (item.priceMinor != null)
                      Text(formatMoney(item.priceMinor!, locale),
                          style: text.titleSmall?.copyWith(color: accent, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
          ],
          if (shown.isNotEmpty) ...[
            heading(t('own_page_photos')),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              children: [
                for (final bytes in shown)
                  ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(bytes, fit: BoxFit.cover)),
              ],
            ),
          ],
          if (page.about != null) ...[heading(t('page_about')), Text(page.about!, style: text.bodyMedium)],
          if (page.hours != null) ...[heading(t('page_hours')), Text(page.hours!, style: text.bodyMedium)],
          if (address != null && address!.trim().isNotEmpty) ...[
            heading(t('page_address')),
            Text(address!, style: text.bodyMedium),
          ],
        ],
      ),
    );

    final children = [header, body];
    return poster
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children)
        : ListView(padding: EdgeInsets.zero, children: children);
  }
}

class _Contact extends StatelessWidget {
  const _Contact({super.key, required this.icon, required this.label, required this.accent, this.onTap});

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: accent),
        const SizedBox(width: 6),
        Text(label),
      ]);
    }
    return FilledButton.tonalIcon(
      onPressed: onTap,
      style: FilledButton.styleFrom(foregroundColor: accent, minimumSize: const Size(0, Space.touch)),
      icon: Icon(icon),
      label: Text(label),
    );
  }
}

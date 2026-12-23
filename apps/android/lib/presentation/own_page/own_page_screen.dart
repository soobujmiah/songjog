import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/business_profile.dart';
import '../../domain/models/document_style.dart';
import '../../domain/models/own_page.dart';
import '../../l10n/app_text.dart';
import '../common/document_kit.dart';
import '../common/ui_kit.dart';
import '../organization/organization_page_screens.dart' show orgTypeLabel;
import '../settings/document_style_screen.dart' show LogoFiles, shrinkLogo;
import 'own_page_view.dart';

/// The organization's own page: details, offers, what it sells or teaches,
/// photos. Shown at the counter and shared as a picture.
class OwnPageScreen extends StatefulWidget {
  const OwnPageScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<OwnPageScreen> createState() => _OwnPageScreenState();
}

class _OwnPageScreenState extends State<OwnPageScreen> {
  OwnPage? _page;
  OwnPage? _saved;
  BusinessProfile? _profile;
  DocumentStyle _style = const DocumentStyle();
  Map<String, Uint8List> _photos = {};
  final _fields = <String, TextEditingController>{
    for (final k in const ['tagline', 'about', 'hours', 'whatsapp', 'facebook', 'map']) k: TextEditingController(),
  };

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final page = await widget.services.ownPage.load();
    final photos = await widget.services.ownPage.photos(page);
    final profile = await widget.services.repository.getProfile();
    final style = await widget.services.documentStyles.load();
    if (!mounted) return;
    _fields['tagline']!.text = page.tagline ?? '';
    _fields['about']!.text = page.about ?? '';
    _fields['hours']!.text = page.hours ?? '';
    _fields['whatsapp']!.text = page.whatsapp ?? '';
    _fields['facebook']!.text = page.facebookUrl ?? '';
    _fields['map']!.text = page.mapUrl ?? '';
    setState(() {
      _page = page;
      _saved = page;
      _photos = photos;
      _profile = profile;
      _style = style;
    });
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  String? _text(String key) => _fields[key]!.text.trim().isEmpty ? null : _fields[key]!.text.trim();

  String? _link(String key) {
    final v = _text(key);
    if (v == null) return null;
    return v.startsWith('http://') || v.startsWith('https://') ? v : 'https://$v';
  }

  OwnPage _current() => _page!.copyWith(
        tagline: () => _text('tagline'),
        about: () => _text('about'),
        hours: () => _text('hours'),
        whatsapp: () => _text('whatsapp') == null ? null : toLatinDigits(_text('whatsapp')!),
        facebookUrl: () => _link('facebook'),
        mapUrl: () => _link('map'),
      );

  Map<String, String> _summary(OwnPage p) => {
        'own_page_tagline': p.tagline ?? '',
        'page_about': p.about ?? '',
        'page_hours': p.hours ?? '',
        'page_whatsapp': p.whatsapp ?? '',
        'page_facebook': p.facebookUrl ?? '',
        'page_map': p.mapUrl ?? '',
        'own_page_items': p.items.map((i) => i.name).join(', '),
        'own_page_offers': p.offers.map((o) => o.title).join(', '),
        'own_page_photos': formatCount(p.photoIds.length, widget.locale),
      };

  Future<void> _save() async {
    final page = _current();
    final messenger = ScaffoldMessenger.of(context);
    await widget.services.ownPage.save(page);
    await widget.services.changes.edited('own_page', 'page',
        label: t('own_page_title'), before: _summary(_saved!), after: _summary(page));
    if (!mounted) return;
    setState(() {
      _page = page;
      _saved = page;
    });
    messenger.showSnackBar(SnackBar(content: Text(t('own_page_saved'))));
  }

  OwnPageView _view({bool poster = false}) => OwnPageView(
        page: _current(),
        name: _profile?.name ?? '',
        accent: Color(_style.accent),
        locale: widget.locale,
        typeLabel: _profile == null ? '' : orgTypeLabel(_profile!.businessType.name, widget.locale),
        phone: _profile?.phone,
        address: _profile?.address,
        logo: _style.logoPng,
        photos: _photos,
        poster: poster,
      );

  void _preview() {
    final view = _view();
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(appBar: AppBar(title: Text(t('own_page_preview'))), body: view),
    ));
  }

  void _share() {
    final view = _view(poster: true);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: widget.services,
        locale: widget.locale,
        title: t('own_page_share'),
        filename: 'page',
        pageSize: (_) => const Size(420, double.infinity),
        build: (_) => view,
      ),
    ));
  }

  Future<void> _editItem([PageItem? existing]) async {
    final item = await showDialog<PageItem>(
      context: context,
      builder: (_) => _ItemDialog(locale: widget.locale, existing: existing),
    );
    if (item == null || !mounted) return;
    final items = [..._page!.items];
    final i = items.indexWhere((e) => e.id == item.id);
    if (i >= 0) {
      items[i] = item;
    } else {
      items.add(item);
    }
    setState(() => _page = _page!.copyWith(items: items));
  }

  Future<void> _addFromCatalog() async {
    final s = widget.services;
    final isInstitution = _profile?.workspaceKind == WorkspaceKind.institution;
    final choices = isInstitution
        ? [
            for (final p in await s.institution.getPrograms())
              PageItem(id: 'program:${p.id}', name: p.name, priceMinor: p.courseFeeMinor > 0 ? p.courseFeeMinor : null),
          ]
        : [
            for (final p in await s.repository.getProducts())
              PageItem(id: 'product:${p.id}', name: p.name, priceMinor: p.sellingPriceMinor > 0 ? p.sellingPriceMinor : null),
          ];
    if (!mounted) return;
    final have = {for (final i in _page!.items) i.id};
    final picked = await showDialog<List<PageItem>>(
      context: context,
      builder: (_) => _CatalogDialog(locale: widget.locale, choices: [for (final c in choices) if (!have.contains(c.id)) c]),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    setState(() => _page = _page!.copyWith(items: [..._page!.items, ...picked]));
  }

  Future<void> _editOffer([PageOffer? existing]) async {
    final offer = await showDialog<PageOffer>(
      context: context,
      builder: (_) => _OfferDialog(locale: widget.locale, existing: existing),
    );
    if (offer == null || !mounted) return;
    final offers = [..._page!.offers];
    final i = offers.indexWhere((e) => e.id == offer.id);
    if (i >= 0) {
      offers[i] = offer;
    } else {
      offers.add(offer);
    }
    setState(() => _page = _page!.copyWith(offers: offers));
  }

  Future<void> _addPhoto() async {
    if (_page!.photoIds.length >= OwnPage.maxPhotos) return;
    final messenger = ScaffoldMessenger.of(context);
    final bytes = await LogoFiles.pick();
    if (bytes == null) return;
    Uint8List small;
    try {
      small = await shrinkLogo(bytes, maxSide: 640);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t('document_logo_failed'))));
      return;
    }
    final id = newLocalId('photo');
    await widget.services.ownPage.savePhoto(id, small);
    if (!mounted) return;
    setState(() {
      _photos = {..._photos, id: small};
      _page = _page!.copyWith(photoIds: [..._page!.photoIds, id]);
    });
  }

  Future<void> _removePhoto(String id) async {
    await widget.services.ownPage.dropPhoto(id);
    if (!mounted) return;
    setState(() {
      _photos = {..._photos}..remove(id);
      _page = _page!.copyWith(photoIds: [for (final p in _page!.photoIds) if (p != id) p]);
    });
  }

  Widget _field(String key, String label, {int lines = 1, TextInputType? type, String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: TextField(
          key: Key('own_page_$key'),
          controller: _fields[key],
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 3,
          keyboardType: type,
          decoration: InputDecoration(labelText: label, helperText: hint),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final text = Theme.of(context).textTheme;
    Widget heading(String label, {Widget? action}) => Padding(
          padding: const EdgeInsets.only(top: Space.lg, bottom: Space.xs),
          child: Row(children: [Expanded(child: Text(label, style: text.titleMedium)), ?action]),
        );
    return Scaffold(
        appBar: AppBar(
          title: Text(t('own_page_title')),
          actions: [
            IconButton(
                key: const Key('own_page_preview'),
                tooltip: t('own_page_preview'),
                icon: const Icon(Icons.visibility_outlined),
                onPressed: page == null ? null : _preview),
            IconButton(
                key: const Key('own_page_share'),
                tooltip: t('own_page_share'),
                icon: const Icon(Icons.ios_share),
                onPressed: page == null ? null : _share),
          ],
        ),
        body: page == null
            ? const Center(child: CircularProgressIndicator())
            : SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(Space.md),
                  children: [
                    Text(t('own_page_hint'), style: text.bodyMedium),
                    heading(t('own_page_details')),
                    _field('tagline', t('own_page_tagline')),
                    _field('about', t('page_about'), lines: 3),
                    _field('hours', t('page_hours'), hint: t('own_page_hours_hint')),
                    _field('whatsapp', t('page_whatsapp'), type: TextInputType.phone),
                    _field('facebook', t('page_facebook'), type: TextInputType.url),
                    _field('map', t('own_page_map_link'), type: TextInputType.url),
                    Text(t('own_page_profile_note'), style: text.bodySmall),
                    heading(t('own_page_offers'),
                        action: TextButton.icon(
                            key: const Key('own_page_add_offer'),
                            onPressed: () => _editOffer(),
                            icon: const Icon(Icons.add),
                            label: Text(t('add')))),
                    if (page.offers.isEmpty) Text(t('own_page_no_offers'), style: text.bodySmall),
                    for (final o in page.offers)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.local_offer_outlined),
                        title: Text(o.title),
                        subtitle: o.until == null
                            ? null
                            : Text(t('own_page_offer_until').replaceFirst('{date}', formatDate(o.until!, widget.locale))),
                        onTap: () => _editOffer(o),
                        trailing: IconButton(
                          tooltip: t('remove'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => setState(() => _page = page.copyWith(offers: [for (final e in page.offers) if (e.id != o.id) e])),
                        ),
                      ),
                    heading(t('own_page_items'),
                        action: Row(mainAxisSize: MainAxisSize.min, children: [
                          TextButton(
                              key: const Key('own_page_from_catalog'),
                              onPressed: _addFromCatalog,
                              child: Text(t('own_page_from_catalog'))),
                          TextButton.icon(
                              key: const Key('own_page_add_item'),
                              onPressed: () => _editItem(),
                              icon: const Icon(Icons.add),
                              label: Text(t('add'))),
                        ])),
                    if (page.items.isEmpty) Text(t('own_page_no_items'), style: text.bodySmall),
                    ReorderableListView(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      onReorder: (from, to) {
                        final items = [...page.items];
                        final moved = items.removeAt(from);
                        items.insert(to > from ? to - 1 : to, moved);
                        setState(() => _page = page.copyWith(items: items));
                      },
                      children: [
                        for (final (i, item) in page.items.indexed)
                          ListTile(
                            key: ValueKey(item.id),
                            contentPadding: EdgeInsets.zero,
                            leading: ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_indicator)),
                            title: Text(item.name),
                            subtitle: item.priceMinor == null ? null : Text(formatMoney(item.priceMinor!, widget.locale)),
                            onTap: () => _editItem(item),
                            trailing: IconButton(
                              tooltip: t('remove'),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => setState(() => _page = page.copyWith(items: [for (final e in page.items) if (e.id != item.id) e])),
                            ),
                          ),
                      ],
                    ),
                    heading(
                      '${t('own_page_photos')} (${formatCount(page.photoIds.length, widget.locale)}/${formatCount(OwnPage.maxPhotos, widget.locale)})',
                      action: TextButton.icon(
                          key: const Key('own_page_add_photo'),
                          onPressed: page.photoIds.length >= OwnPage.maxPhotos ? null : _addPhoto,
                          icon: const Icon(Icons.add_photo_alternate_outlined),
                          label: Text(t('add'))),
                    ),
                    Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: [
                        for (final id in page.photoIds)
                          if (_photos[id] != null)
                            Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.memory(_photos[id]!, width: 96, height: 96, fit: BoxFit.cover),
                                ),
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  child: IconButton.filledTonal(
                                    tooltip: t('remove'),
                                    iconSize: 16,
                                    icon: const Icon(Icons.close),
                                    onPressed: () => _removePhoto(id),
                                  ),
                                ),
                              ],
                            ),
                      ],
                    ),
                    const SizedBox(height: Space.lg),
                    FilledButton(key: const Key('own_page_save'), onPressed: _save, child: Text(t('save'))),
                    const SizedBox(height: Space.sm),
                    OutlinedButton.icon(
                        onPressed: _share, icon: const Icon(Icons.ios_share), label: Text(t('own_page_share'))),
                  ],
                ),
              ),
    );
  }
}

class _ItemDialog extends StatefulWidget {
  const _ItemDialog({required this.locale, this.existing});

  final AppLocale locale;
  final PageItem? existing;

  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _price = TextEditingController(
      text: widget.existing?.priceMinor == null ? '' : minorToTaka(widget.existing!.priceMinor!));
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  void _done() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = t('own_page_name_needed'));
      return;
    }
    int? price;
    if (_price.text.trim().isNotEmpty) {
      try {
        price = takaToMinor(_price.text.trim());
      } on FormatException {
        setState(() => _error = t('pos_amount_invalid'));
        return;
      }
    }
    Navigator.of(context).pop(PageItem(
      id: widget.existing?.id ?? newLocalId('item'),
      name: name,
      priceMinor: price,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(t(widget.existing == null ? 'own_page_add_item' : 'own_page_edit_item')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(key: const Key('own_page_item_name'), controller: _name, decoration: InputDecoration(labelText: t('own_page_item_name'))),
            TextField(
                key: const Key('own_page_item_price'),
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: t('own_page_item_price'))),
            TextField(key: const Key('own_page_item_note'), controller: _note, decoration: InputDecoration(labelText: t('own_page_item_note'))),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.only(top: Space.sm),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('cancel'))),
          FilledButton(key: const Key('own_page_item_done'), onPressed: _done, child: Text(t('save'))),
        ],
      );
}

class _OfferDialog extends StatefulWidget {
  const _OfferDialog({required this.locale, this.existing});

  final AppLocale locale;
  final PageOffer? existing;

  @override
  State<_OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends State<_OfferDialog> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _details = TextEditingController(text: widget.existing?.details ?? '');
  late DateTime? _until = widget.existing?.until;
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _until ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null) setState(() => _until = picked);
  }

  void _done() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = t('own_page_name_needed'));
      return;
    }
    Navigator.of(context).pop(PageOffer(
      id: widget.existing?.id ?? newLocalId('offer'),
      title: title,
      details: _details.text.trim().isEmpty ? null : _details.text.trim(),
      until: _until,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(t(widget.existing == null ? 'own_page_add_offer' : 'own_page_edit_offer')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(key: const Key('own_page_offer_title'), controller: _title, decoration: InputDecoration(labelText: t('own_page_offer_title'))),
            TextField(
                key: const Key('own_page_offer_details'),
                controller: _details,
                maxLines: 3,
                minLines: 1,
                decoration: InputDecoration(labelText: t('own_page_offer_details'))),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(_until == null
                  ? t('own_page_offer_no_end')
                  : t('own_page_offer_until').replaceFirst('{date}', formatDate(_until!, widget.locale))),
              onTap: _pickDate,
              trailing: _until == null
                  ? null
                  : IconButton(tooltip: t('remove'), icon: const Icon(Icons.close), onPressed: () => setState(() => _until = null)),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('cancel'))),
          FilledButton(key: const Key('own_page_offer_done'), onPressed: _done, child: Text(t('save'))),
        ],
      );
}

class _CatalogDialog extends StatefulWidget {
  const _CatalogDialog({required this.locale, required this.choices});

  final AppLocale locale;
  final List<PageItem> choices;

  @override
  State<_CatalogDialog> createState() => _CatalogDialogState();
}

class _CatalogDialogState extends State<_CatalogDialog> {
  final _picked = <String>{};

  String t(String key) => AppText.get(widget.locale, key);

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(t('own_page_from_catalog')),
        content: SizedBox(
          width: double.maxFinite,
          child: widget.choices.isEmpty
              ? Text(t('own_page_catalog_empty'))
              : ListView(shrinkWrap: true, children: [
                  for (final c in widget.choices)
                    CheckboxListTile(
                      key: Key('own_page_pick_${c.id}'),
                      value: _picked.contains(c.id),
                      title: Text(c.name),
                      subtitle: c.priceMinor == null ? null : Text(formatMoney(c.priceMinor!, widget.locale)),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          _picked.add(c.id);
                        } else {
                          _picked.remove(c.id);
                        }
                      }),
                    ),
                ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('cancel'))),
          FilledButton(
            key: const Key('own_page_pick_done'),
            onPressed: () => Navigator.of(context).pop([for (final c in widget.choices) if (_picked.contains(c.id)) c]),
            child: Text(t('add')),
          ),
        ],
      );
}

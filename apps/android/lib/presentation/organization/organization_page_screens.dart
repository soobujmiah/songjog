import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../data/remote/api_client.dart';
import '../../data/remote/organization_api.dart';
import '../../data/remote/organization_page_api.dart';
import '../../l10n/app_text.dart';
import '../auth/sign_in_screen.dart';
import '../common/ui_kit.dart';
import '../lms/lesson_media.dart';

/// The label for a Songjog type key such as `generalShop`, or empty when the
/// key is unknown.
String orgTypeLabel(String orgType, AppLocale locale) {
  final suffix = orgType.replaceAllMapped(RegExp(r'[A-Z]'), (m) => '_${m.group(0)!.toLowerCase()}');
  final key = 'business_type_$suffix';
  final table = AppText.values[locale]!;
  return table.containsKey(key) ? table[key]! : '';
}

/// `#RRGGBB` to a colour, or null.
Color? pageColor(String? hex) {
  if (hex == null || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex)) return null;
  return Color(int.parse('FF${hex.substring(1)}', radix: 16));
}

/// A tel: link for [phone], digits and a leading plus only.
Uri phoneUri(String phone) => Uri(scheme: 'tel', path: toLatinDigits(phone).replaceAll(RegExp(r'[^0-9+]'), ''));

/// A WhatsApp chat link. A local Bangladesh number (01XXXXXXXXX) gets 880.
Uri whatsappUri(String number) {
  var digits = toLatinDigits(number).replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 11 && digits.startsWith('01')) digits = '88$digits';
  return Uri.https('wa.me', '/$digits');
}

/// Colours an owner can pick for the page, plus "the app's own".
const pageColorChoices = ['#0B7A75', '#1565C0', '#6A1B9A', '#C62828', '#EF6C00', '#2E7D32', '#37474F', '#AD1457'];

/// What a visitor sees: cover, logo, name, contact buttons and details.
class OrganizationPageView extends StatelessWidget {
  const OrganizationPageView({super.key, required this.page, required this.locale});

  final OrganizationPage page;
  final AppLocale locale;

  String t(String key) => AppText.get(locale, key);

  Future<void> _open(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    final opened = await LessonMedia.openLink(uri);
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(t('page_link_failed'))));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final accent = pageColor(page.themeColor) ?? scheme.primary;
    final typeLabel = orgTypeLabel(page.orgType, locale);
    final initial = page.name.isEmpty ? '?' : page.name.characters.first;

    final actions = <Widget>[
      if (page.phone != null)
        _ActionButton(
          key: const Key('page_action_call'),
          icon: Icons.call,
          label: t('page_call'),
          color: accent,
          onTap: () => _open(context, phoneUri(page.phone!)),
        ),
      if (page.whatsapp != null)
        _ActionButton(
          key: const Key('page_action_whatsapp'),
          icon: Icons.chat,
          label: t('page_whatsapp'),
          color: accent,
          onTap: () => _open(context, whatsappUri(page.whatsapp!)),
        ),
      if (page.email != null)
        _ActionButton(
          key: const Key('page_action_email'),
          icon: Icons.email_outlined,
          label: t('page_email'),
          color: accent,
          onTap: () => _open(context, Uri(scheme: 'mailto', path: page.email)),
        ),
      if (page.mapUrl != null)
        _ActionButton(
          key: const Key('page_action_map'),
          icon: Icons.map_outlined,
          label: t('page_map'),
          color: accent,
          onTap: () => _open(context, Uri.parse(page.mapUrl!)),
        ),
      if (page.facebookUrl != null)
        _ActionButton(
          key: const Key('page_action_facebook'),
          icon: Icons.public,
          label: t('page_facebook'),
          color: accent,
          onTap: () => _open(context, Uri.parse(page.facebookUrl!)),
        ),
    ];

    final plainCover = Container(
      height: 160,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [accent, Color.lerp(accent, Colors.black, 0.35)!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
    final Widget cover = page.coverUrl == null
        ? plainCover
        : SizedBox(
            height: 160,
            width: double.infinity,
            child: Image.network(page.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, _, _) => plainCover),
          );

    final avatar = CircleAvatar(
      radius: 40,
      backgroundColor: scheme.surface,
      child: CircleAvatar(
        radius: 36,
        backgroundColor: accent,
        foregroundImage: page.logoUrl == null ? null : NetworkImage(page.logoUrl!),
        onForegroundImageError: page.logoUrl == null ? null : (_, _) {},
        child: Text(initial, style: text.headlineMedium?.copyWith(color: Colors.white)),
      ),
    );

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            cover,
            Positioned(left: Space.md, bottom: -40, child: avatar),
          ],
        ),
        const SizedBox(height: 48),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(page.name, style: text.headlineSmall),
              if (typeLabel.isNotEmpty) Text(typeLabel, style: text.labelLarge?.copyWith(color: accent)),
              if (page.tagline != null) ...[
                const SizedBox(height: Space.xs),
                Text(page.tagline!, style: text.bodyLarge),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: Space.md),
                Wrap(spacing: Space.sm, runSpacing: Space.sm, children: actions),
              ],
              const SizedBox(height: Space.md),
              if (page.about != null) _Section(icon: Icons.info_outline, title: t('page_about'), body: page.about!),
              if (page.openingHours != null)
                _Section(icon: Icons.schedule, title: t('page_hours'), body: page.openingHours!),
              if (page.address != null)
                _Section(icon: Icons.place_outlined, title: t('page_address'), body: page.address!),
              if (page.phone != null)
                _Section(icon: Icons.call_outlined, title: t('page_phone'), body: page.phone!),
              if (page.email != null)
                _Section(icon: Icons.email_outlined, title: t('page_email'), body: page.email!),
              const SizedBox(height: Space.lg),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({super.key, required this.icon, required this.label, required this.color, required this.onTap});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: onTap,
      style: FilledButton.styleFrom(foregroundColor: color, minimumSize: const Size(0, Space.touch)),
      icon: Icon(icon),
      label: Text(label),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: Space.sm),
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.labelLarge),
                  const SizedBox(height: Space.xs),
                  SelectableText(body),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A published page, loaded for a visitor.
class PublicPageScreen extends StatefulWidget {
  const PublicPageScreen({super.key, required this.api, required this.orgId, this.locale = AppLocale.bangla});

  final OrganizationPageApi api;
  final String orgId;
  final AppLocale locale;

  @override
  State<PublicPageScreen> createState() => _PublicPageScreenState();
}

class _PublicPageScreenState extends State<PublicPageScreen> {
  late Future<OrganizationPage> _page = widget.api.view(widget.orgId);

  String t(String key) => AppText.get(widget.locale, key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('page_title'))),
      body: FutureBuilder<OrganizationPage>(
        future: _page,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final error = snapshot.error;
          if (error is ApiException && error.kind == ApiFailureKind.notFound) {
            return EmptyState(icon: Icons.storefront_outlined, title: t('page_not_found'));
          }
          if (error != null) {
            return LoadFailure(
              message: apiFailureText(error, widget.locale),
              retryLabel: t('retry'),
              onRetry: () {
                final page = widget.api.view(widget.orgId);
                setState(() {
                  _page = page;
                });
              },
            );
          }
          return OrganizationPageView(page: snapshot.data!, locale: widget.locale);
        },
      ),
    );
  }
}

/// Find businesses and institutions that have published a page.
class PageSearchScreen extends StatefulWidget {
  const PageSearchScreen({super.key, required this.services, this.locale = AppLocale.bangla, this.api});

  final AppServices services;
  final AppLocale locale;
  final OrganizationPageApi? api;

  @override
  State<PageSearchScreen> createState() => _PageSearchScreenState();
}

class _PageSearchScreenState extends State<PageSearchScreen> {
  late final OrganizationPageApi _api = widget.api ?? OrganizationPageApi(widget.services.auth);
  final _query = TextEditingController();
  Future<List<PageListing>>? _results;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search() {
    final results = _api.search(_query.text);
    setState(() {
      _results = results;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('page_search_title'))),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(Space.md),
              child: TextField(
                key: const Key('page_search_field'),
                controller: _query,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: t('page_search_hint'),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: _results == null
                  ? EmptyState(icon: Icons.storefront_outlined, title: t('page_search_prompt'))
                  : FutureBuilder<List<PageListing>>(
                      future: _results,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final error = snapshot.error;
                        if (error is ApiException && error.kind == ApiFailureKind.notConfigured) {
                          return EmptyState(
                            icon: Icons.cloud_off_outlined,
                            title: t('online_not_configured_title'),
                            message: t('online_not_configured_message'),
                          );
                        }
                        if (error != null) {
                          return LoadFailure(
                            message: apiFailureText(error, widget.locale),
                            retryLabel: t('retry'),
                            onRetry: _search,
                          );
                        }
                        final items = snapshot.data!;
                        if (items.isEmpty) {
                          return EmptyState(icon: Icons.search_off, title: t('page_search_empty'));
                        }
                        return ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            final type = orgTypeLabel(item.orgType, widget.locale);
                            final subtitle = [type, item.address ?? ''].where((s) => s.isNotEmpty).join(' · ');
                            return ListTile(
                              leading: const Icon(Icons.storefront_outlined),
                              title: Text(item.name),
                              subtitle: subtitle.isEmpty ? null : Text(subtitle),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => PublicPageScreen(
                                    api: _api,
                                    orgId: item.organizationId,
                                    locale: widget.locale,
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// For owners and admins: fill in the page, pick a colour, preview it and
/// publish. The server checks the manager role and every field again.
class OrganizationPageEditorScreen extends StatefulWidget {
  const OrganizationPageEditorScreen({
    super.key,
    required this.services,
    required this.membership,
    this.locale = AppLocale.bangla,
    this.api,
  });

  final AppServices services;
  final MembershipContext membership;
  final AppLocale locale;
  final OrganizationPageApi? api;

  @override
  State<OrganizationPageEditorScreen> createState() => _OrganizationPageEditorScreenState();
}

class _OrganizationPageEditorScreenState extends State<OrganizationPageEditorScreen> {
  late final OrganizationPageApi _api = widget.api ?? OrganizationPageApi(widget.services.auth);
  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{
    for (final name in _fieldNames) name: TextEditingController(),
  };
  late Future<OrganizationPage> _load = _fetch();
  OrganizationPage? _loaded;
  String? _color;
  bool _published = false;
  bool _saving = false;

  static const _fieldNames = [
    'tagline',
    'about',
    'phone',
    'whatsapp',
    'email',
    'address',
    'openingHours',
    'mapUrl',
    'facebookUrl',
    'logoUrl',
    'coverUrl',
  ];

  String t(String key) => AppText.get(widget.locale, key);
  String get _orgId => widget.membership.organization.id;

  Future<OrganizationPage> _fetch() async {
    final page = await _api.forEditing(_orgId);
    _fill(page);
    return page;
  }

  void _fill(OrganizationPage page) {
    _loaded = page;
    _fields['tagline']!.text = page.tagline ?? '';
    _fields['about']!.text = page.about ?? '';
    _fields['phone']!.text = page.phone ?? '';
    _fields['whatsapp']!.text = page.whatsapp ?? '';
    _fields['email']!.text = page.email ?? '';
    _fields['address']!.text = page.address ?? '';
    _fields['openingHours']!.text = page.openingHours ?? '';
    _fields['mapUrl']!.text = page.mapUrl ?? '';
    _fields['facebookUrl']!.text = page.facebookUrl ?? '';
    _fields['logoUrl']!.text = page.logoUrl ?? '';
    _fields['coverUrl']!.text = page.coverUrl ?? '';
    _color = page.themeColor;
    _published = page.published;
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _value(String name) {
    var text = _fields[name]!.text.trim();
    if (name == 'phone' || name == 'whatsapp') text = toLatinDigits(text);
    return text.isEmpty ? null : text;
  }

  OrganizationPage _current() {
    final base = _loaded!;
    return OrganizationPage(
      organizationId: base.organizationId,
      name: base.name,
      orgType: base.orgType,
      tagline: _value('tagline'),
      about: _value('about'),
      phone: _value('phone'),
      whatsapp: _value('whatsapp'),
      email: _value('email'),
      address: _value('address'),
      openingHours: _value('openingHours'),
      mapUrl: _value('mapUrl'),
      facebookUrl: _value('facebookUrl'),
      logoUrl: _value('logoUrl'),
      coverUrl: _value('coverUrl'),
      themeColor: _color,
      published: _published,
      canEdit: true,
    );
  }

  String? _validate(String name, String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty) return null;
    switch (name) {
      case 'phone':
      case 'whatsapp':
        return RegExp(r'^\+?[0-9 ]{6,20}$').hasMatch(toLatinDigits(value)) ? null : t('page_invalid_phone');
      case 'email':
        return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value) ? null : t('page_invalid_email');
      case 'mapUrl':
      case 'facebookUrl':
      case 'logoUrl':
      case 'coverUrl':
        return RegExp(r'^https://\S+$').hasMatch(value) ? null : t('page_invalid_link');
    }
    return null;
  }

  int _maxLength(String name) => switch (name) {
        'tagline' => 120,
        'about' => 4000,
        'email' => 254,
        'phone' || 'whatsapp' => 20,
        _ => 500,
      };

  void _preview() {
    if (_loaded == null) return;
    if (!(_form.currentState?.validate() ?? false)) return;
    final page = _current();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(t('page_preview'))),
          body: OrganizationPageView(page: page, locale: widget.locale),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved = await _api.save(_current());
      if (!mounted) return;
      setState(() => _fill(saved));
      messenger.showSnackBar(SnackBar(content: Text(t(saved.published ? 'page_saved_published' : 'page_saved_draft'))));
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(apiFailureText(error, widget.locale))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(String name, {int lines = 1, TextInputType? keyboard, IconData? icon, String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: TextFormField(
        key: Key('page_field_$name'),
        controller: _fields[name],
        minLines: lines,
        maxLines: lines == 1 ? 1 : lines + 4,
        maxLength: _maxLength(name),
        keyboardType: keyboard,
        validator: (value) => _validate(name, value),
        decoration: InputDecoration(
          labelText: t('page_field_$name'),
          helperText: hint,
          prefixIcon: icon == null ? null : Icon(icon),
          border: const OutlineInputBorder(),
          counterText: lines == 1 ? '' : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('page_edit_title')),
        actions: [
          IconButton(
            key: const Key('page_preview_button'),
            tooltip: t('page_preview'),
            icon: const Icon(Icons.visibility_outlined),
            onPressed: _preview,
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<OrganizationPage>(
          future: _load,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final error = snapshot.error;
            if (error != null) {
              if (error is ApiException && error.kind == ApiFailureKind.notConfigured) {
                return EmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: t('online_not_configured_title'),
                  message: t('online_not_configured_message'),
                );
              }
              return LoadFailure(
                message: apiFailureText(error, widget.locale),
                retryLabel: t('retry'),
                onRetry: () {
                  final load = _fetch();
                  setState(() {
                    _load = load;
                  });
                },
              );
            }
            return Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  Text(t('page_edit_intro'), style: text.bodyMedium),
                  const SizedBox(height: Space.md),
                  Card(
                    child: SwitchListTile(
                      key: const Key('page_published_switch'),
                      value: _published,
                      onChanged: (value) => setState(() => _published = value),
                      title: Text(t('page_published')),
                      subtitle: Text(t(_published ? 'page_published_on' : 'page_published_off')),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Text(t('page_section_look'), style: text.titleMedium),
                  const SizedBox(height: Space.sm),
                  Text(t('page_color'), style: text.labelLarge),
                  const SizedBox(height: Space.xs),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      ChoiceChip(
                        key: const Key('page_color_default'),
                        label: Text(t('page_color_default')),
                        selected: _color == null,
                        onSelected: (_) => setState(() => _color = null),
                      ),
                      for (final hex in pageColorChoices)
                        ChoiceChip(
                          key: Key('page_color_$hex'),
                          label: const SizedBox(width: 20, height: 20),
                          avatar: CircleAvatar(backgroundColor: pageColor(hex)),
                          selected: _color == hex,
                          onSelected: (_) => setState(() => _color = hex),
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  _field('tagline', icon: Icons.short_text, hint: t('page_hint_tagline')),
                  _field('logoUrl', keyboard: TextInputType.url, icon: Icons.account_circle_outlined, hint: t('page_hint_image')),
                  _field('coverUrl', keyboard: TextInputType.url, icon: Icons.image_outlined, hint: t('page_hint_image')),
                  Text(t('page_section_about'), style: text.titleMedium),
                  const SizedBox(height: Space.sm),
                  _field('about', lines: 4),
                  _field('openingHours', lines: 2, hint: t('page_hint_hours')),
                  Text(t('page_section_contact'), style: text.titleMedium),
                  const SizedBox(height: Space.sm),
                  _field('phone', keyboard: TextInputType.phone, icon: Icons.call_outlined),
                  _field('whatsapp', keyboard: TextInputType.phone, icon: Icons.chat_outlined),
                  _field('email', keyboard: TextInputType.emailAddress, icon: Icons.email_outlined),
                  _field('address', lines: 2, icon: Icons.place_outlined),
                  _field('mapUrl', keyboard: TextInputType.url, icon: Icons.map_outlined, hint: t('page_hint_map')),
                  _field('facebookUrl', keyboard: TextInputType.url, icon: Icons.public),
                  const SizedBox(height: Space.sm),
                  FilledButton.icon(
                    key: const Key('page_save'),
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.save_outlined),
                    label: Text(t('save')),
                  ),
                  const SizedBox(height: Space.sm),
                  OutlinedButton.icon(
                    onPressed: _preview,
                    icon: const Icon(Icons.visibility_outlined),
                    label: Text(t('page_preview')),
                  ),
                  const SizedBox(height: Space.lg),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

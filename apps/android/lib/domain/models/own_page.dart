import 'dart:convert';
import 'dart:typed_data';

/// Something the page shows for sale or on offer: a product, a course or a
/// service, with an optional price.
class PageItem {
  const PageItem({required this.id, required this.name, this.priceMinor, this.note});

  final String id;
  final String name;
  final int? priceMinor;
  final String? note;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'price_minor': priceMinor, 'note': note};

  static PageItem? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String || raw['name'] is! String) return null;
    final price = raw['price_minor'];
    final note = raw['note'];
    return PageItem(
      id: raw['id'] as String,
      name: raw['name'] as String,
      priceMinor: price is int ? price : null,
      note: note is String && note.trim().isNotEmpty ? note : null,
    );
  }
}

/// A special offer, with an optional last day.
class PageOffer {
  const PageOffer({required this.id, required this.title, this.details, this.until});

  final String id;
  final String title;
  final String? details;
  final DateTime? until;

  bool isOver(DateTime now) => until != null && DateTime(now.year, now.month, now.day).isAfter(until!);

  Map<String, Object?> toJson() => {'id': id, 'title': title, 'details': details, 'until': until?.toIso8601String()};

  static PageOffer? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String || raw['title'] is! String) return null;
    final details = raw['details'];
    final until = raw['until'];
    return PageOffer(
      id: raw['id'] as String,
      title: raw['title'] as String,
      details: details is String && details.trim().isNotEmpty ? details : null,
      until: until is String ? DateTime.tryParse(until) : null,
    );
  }
}

/// The organization's own page, made and kept on this phone. It can be
/// shown to visitors at the counter and shared as a picture; it goes online
/// once the online service runs.
class OwnPage {
  const OwnPage({
    this.tagline,
    this.about,
    this.hours,
    this.whatsapp,
    this.facebookUrl,
    this.mapUrl,
    this.items = const [],
    this.offers = const [],
    this.photoIds = const [],
  });

  static const storageKey = 'own_page';
  static const maxPhotos = 8;
  static String photoKey(String id) => 'page_photo_$id';

  final String? tagline;
  final String? about;
  final String? hours;
  final String? whatsapp;
  final String? facebookUrl;
  final String? mapUrl;
  final List<PageItem> items;
  final List<PageOffer> offers;
  final List<String> photoIds;

  bool get isEmpty =>
      tagline == null && about == null && hours == null && items.isEmpty && offers.isEmpty && photoIds.isEmpty;

  OwnPage copyWith({
    String? Function()? tagline,
    String? Function()? about,
    String? Function()? hours,
    String? Function()? whatsapp,
    String? Function()? facebookUrl,
    String? Function()? mapUrl,
    List<PageItem>? items,
    List<PageOffer>? offers,
    List<String>? photoIds,
  }) =>
      OwnPage(
        tagline: tagline == null ? this.tagline : tagline(),
        about: about == null ? this.about : about(),
        hours: hours == null ? this.hours : hours(),
        whatsapp: whatsapp == null ? this.whatsapp : whatsapp(),
        facebookUrl: facebookUrl == null ? this.facebookUrl : facebookUrl(),
        mapUrl: mapUrl == null ? this.mapUrl : mapUrl(),
        items: items ?? this.items,
        offers: offers ?? this.offers,
        photoIds: photoIds ?? this.photoIds,
      );

  String encode() => jsonEncode({
        'tagline': tagline,
        'about': about,
        'hours': hours,
        'whatsapp': whatsapp,
        'facebook_url': facebookUrl,
        'map_url': mapUrl,
        'items': [for (final i in items) i.toJson()],
        'offers': [for (final o in offers) o.toJson()],
        'photo_ids': photoIds,
      });

  static OwnPage decode(String? raw) {
    if (raw == null) return const OwnPage();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const OwnPage();
      String? text(String key) {
        final v = m[key];
        return v is String && v.trim().isNotEmpty ? v.trim() : null;
      }

      List<T> list<T>(String key, T? Function(Object?) read) {
        final v = m[key];
        if (v is! List) return const [];
        return [for (final e in v) ?read(e)];
      }

      return OwnPage(
        tagline: text('tagline'),
        about: text('about'),
        hours: text('hours'),
        whatsapp: text('whatsapp'),
        facebookUrl: text('facebook_url'),
        mapUrl: text('map_url'),
        items: list('items', PageItem.fromJson),
        offers: list('offers', PageOffer.fromJson),
        photoIds: list('photo_ids', (e) => e is String ? e : null),
      );
    } on FormatException {
      return const OwnPage();
    }
  }
}

/// Reads and keeps the page and its photos.
class OwnPageStore {
  OwnPageStore({required Future<String?> Function(String) read, required Future<void> Function(String, String) write})
      : _read = read,
        _write = write;

  final Future<String?> Function(String) _read;
  final Future<void> Function(String, String) _write;

  Future<OwnPage> load() async => OwnPage.decode(await _read(OwnPage.storageKey));
  Future<void> save(OwnPage page) => _write(OwnPage.storageKey, page.encode());

  Future<Uint8List?> photo(String id) async {
    final raw = await _read(OwnPage.photoKey(id));
    if (raw == null || raw.isEmpty) return null;
    try {
      return base64Decode(raw);
    } on FormatException {
      return null;
    }
  }

  Future<void> savePhoto(String id, Uint8List bytes) => _write(OwnPage.photoKey(id), base64Encode(bytes));

  /// Removed photos are blanked, so a later backup doesn't carry them.
  Future<void> dropPhoto(String id) => _write(OwnPage.photoKey(id), '');

  Future<Map<String, Uint8List>> photos(OwnPage page) async {
    final found = <String, Uint8List>{};
    for (final id in page.photoIds) {
      final bytes = await photo(id);
      if (bytes != null) found[id] = bytes;
    }
    return found;
  }
}

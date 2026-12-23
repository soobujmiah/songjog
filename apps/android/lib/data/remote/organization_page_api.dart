import '../../application/auth/auth_service.dart';

/// An organization's public page (server migration 008). Visitors see only
/// published pages; owners and admins also see and edit drafts.
class OrganizationPage {
  const OrganizationPage({
    required this.organizationId,
    required this.name,
    required this.orgType,
    this.tagline,
    this.about,
    this.address,
    this.phone,
    this.whatsapp,
    this.email,
    this.openingHours,
    this.facebookUrl,
    this.mapUrl,
    this.logoUrl,
    this.coverUrl,
    this.themeColor,
    this.published = false,
    this.canEdit = false,
  });

  final String organizationId;
  final String name;

  /// The Songjog business type key, e.g. `school` or `generalShop`.
  final String orgType;
  final String? tagline;
  final String? about;
  final String? address;
  final String? phone;
  final String? whatsapp;
  final String? email;
  final String? openingHours;
  final String? facebookUrl;
  final String? mapUrl;
  final String? logoUrl;
  final String? coverUrl;

  /// `#RRGGBB`, or null for the app's own colour.
  final String? themeColor;
  final bool published;
  final bool canEdit;

  static String? _text(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static OrganizationPage fromJson(Map<String, Object?> json) => OrganizationPage(
        organizationId: '${json['organizationId']}',
        name: '${json['name'] ?? ''}',
        orgType: '${json['orgType'] ?? ''}',
        tagline: _text(json['tagline']),
        about: _text(json['about']),
        address: _text(json['address']),
        phone: _text(json['phone']),
        whatsapp: _text(json['whatsapp']),
        email: _text(json['email']),
        openingHours: _text(json['openingHours']),
        facebookUrl: _text(json['facebookUrl']),
        mapUrl: _text(json['mapUrl']),
        logoUrl: _text(json['logoUrl']),
        coverUrl: _text(json['coverUrl']),
        themeColor: _text(json['themeColor']),
        published: json['published'] == true,
        canEdit: json['canEdit'] == true,
      );

  /// The editable fields as the server takes them; an empty string clears one.
  Map<String, Object?> toUpdateJson() => {
        'tagline': tagline ?? '',
        'about': about ?? '',
        'address': address ?? '',
        'phone': phone ?? '',
        'whatsapp': whatsapp ?? '',
        'email': email ?? '',
        'openingHours': openingHours ?? '',
        'facebookUrl': facebookUrl ?? '',
        'mapUrl': mapUrl ?? '',
        'logoUrl': logoUrl ?? '',
        'coverUrl': coverUrl ?? '',
        'themeColor': themeColor ?? '',
        'published': published,
      };
}

/// A published page in search results.
class PageListing {
  const PageListing({required this.organizationId, required this.name, required this.orgType, this.address});

  final String organizationId;
  final String name;
  final String orgType;
  final String? address;

  static PageListing fromJson(Map<String, Object?> json) => PageListing(
        organizationId: '${json['organizationId']}',
        name: '${json['name'] ?? ''}',
        orgType: '${json['orgType'] ?? ''}',
        address: OrganizationPage._text(json['address']),
      );
}

class OrganizationPageApi {
  OrganizationPageApi(this.auth);

  final AuthService auth;

  /// The published page, open to anyone. Throws not found for a draft.
  Future<OrganizationPage> view(String orgId) async {
    final body = await auth.api.get('/orgs/$orgId/page');
    return OrganizationPage.fromJson(Map<String, Object?>.from(body as Map));
  }

  /// The page with its draft fields, for owners and admins.
  Future<OrganizationPage> forEditing(String orgId) async {
    final body = await auth.authorized((token) => auth.api.get('/orgs/$orgId/page/edit', token: token));
    return OrganizationPage.fromJson(Map<String, Object?>.from(body as Map));
  }

  Future<OrganizationPage> save(OrganizationPage page) async {
    final body = await auth.authorized(
      (token) => auth.api.put('/orgs/${page.organizationId}/page', body: page.toUpdateJson(), token: token),
    );
    return OrganizationPage.fromJson(Map<String, Object?>.from(body as Map));
  }

  /// Published pages whose name contains [query]; shorter than 2 letters finds none.
  Future<List<PageListing>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];
    final body = await auth.api.get('/orgs/pages/search?q=${Uri.encodeQueryComponent(trimmed)}');
    return [
      if (body is List)
        for (final item in body)
          if (item is Map) PageListing.fromJson(Map<String, Object?>.from(item)),
    ];
  }
}

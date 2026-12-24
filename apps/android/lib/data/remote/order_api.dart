import '../../application/auth/auth_service.dart';

/// Order states as the server names them.
const orderStatuses = [
  'created',
  'awaiting_payment',
  'confirmed',
  'preparing',
  'ready_for_pickup',
  'in_transit',
  'delivered',
  'cancelled',
];

class OrderLine {
  const OrderLine({required this.listingId, this.titleBn, this.titleEn, required this.quantity, required this.unitPrice});

  final String listingId;
  final String? titleBn;
  final String? titleEn;
  final int quantity;

  /// Taka as the server sends it, e.g. "120.00".
  final String unitPrice;

  static OrderLine fromJson(Map<String, Object?> json) => OrderLine(
        listingId: '${json['listingId']}',
        titleBn: json['titleBn'] as String?,
        titleEn: json['titleEn'] as String?,
        quantity: json['quantity'] is num ? (json['quantity'] as num).toInt() : 0,
        unitPrice: '${json['unitPriceBdt'] ?? '0'}',
      );
}

class OrderSummary {
  const OrderSummary({
    required this.orderId,
    required this.status,
    required this.paymentMethod,
    required this.total,
    required this.advance,
    required this.createdAt,
    required this.merchantRoleId,
    required this.items,
    required this.nextStatuses,
    this.deliveryDeadlineAt,
  });

  final String orderId;
  final String status;

  /// `cod`, `bkash`, `nagad` or `escrow`.
  final String paymentMethod;

  /// Taka as the server sends it, e.g. "620.00".
  final String total;
  final String advance;
  final DateTime createdAt;
  final DateTime? deliveryDeadlineAt;
  final String merchantRoleId;
  final List<OrderLine> items;

  /// What this person may move the order to next; the server decides.
  final List<String> nextStatuses;

  static OrderSummary fromJson(Map<String, Object?> json) => OrderSummary(
        orderId: '${json['orderId']}',
        status: '${json['status'] ?? ''}',
        paymentMethod: '${json['paymentMethod'] ?? ''}',
        total: '${json['totalBdt'] ?? '0'}',
        advance: '${json['advanceAmountBdt'] ?? '0'}',
        createdAt: DateTime.tryParse('${json['createdAt']}')?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0),
        deliveryDeadlineAt: DateTime.tryParse('${json['deliveryDeadlineAt']}')?.toLocal(),
        merchantRoleId: '${json['merchantRoleId'] ?? ''}',
        items: [
          if (json['items'] is List)
            for (final item in json['items'] as List)
              if (item is Map) OrderLine.fromJson(Map<String, Object?>.from(item)),
        ],
        nextStatuses: [
          if (json['nextStatuses'] is List)
            for (final s in json['nextStatuses'] as List) '$s',
        ],
      );
}

class OrderApi {
  OrderApi(this.auth);

  final AuthService auth;

  /// Orders this account placed, newest first.
  Future<List<OrderSummary>> mine() async =>
      _list(await auth.authorized((token) => auth.api.get('/orders/mine', token: token)));

  /// Orders placed with the merchant role this session acts as.
  Future<List<OrderSummary>> forMerchant() async =>
      _list(await auth.authorized((token) => auth.api.get('/orders/merchant', token: token)));

  Future<OrderSummary> changeStatus(String orderId, String to) async {
    final body = await auth.authorized(
      (token) => auth.api.post('/orders/$orderId/status', body: {'to': to}, token: token),
    );
    return OrderSummary.fromJson(Map<String, Object?>.from(body as Map));
  }

  static List<OrderSummary> _list(Object? body) => [
        if (body is List)
          for (final item in body)
            if (item is Map) OrderSummary.fromJson(Map<String, Object?>.from(item)),
      ];
}

/// A seller's NID submission waiting for a platform admin.
class PendingKyc {
  const PendingKyc({
    required this.roleId,
    required this.roleType,
    required this.phone,
    this.businessName,
    this.nidNumber,
    this.documentUrls = const [],
    this.submittedAt,
  });

  final String roleId;
  final String roleType;
  final String phone;
  final String? businessName;
  final String? nidNumber;
  final List<String> documentUrls;
  final DateTime? submittedAt;

  static PendingKyc fromJson(Map<String, Object?> json) => PendingKyc(
        roleId: '${json['roleId']}',
        roleType: '${json['roleType'] ?? ''}',
        phone: '${json['phoneE164'] ?? ''}',
        businessName: json['businessNameBn'] as String?,
        nidNumber: json['nidNumber'] as String?,
        documentUrls: [
          if (json['documentUrls'] is List)
            for (final url in json['documentUrls'] as List) '$url',
        ],
        submittedAt: DateTime.tryParse('${json['submittedAt']}')?.toLocal(),
      );
}

/// Reasons an admin may give when rejecting; the server accepts only these.
const kycRejectReasons = [
  'kyc.reject.unreadable_document',
  'kyc.reject.details_mismatch',
  'kyc.reject.invalid_nid',
  'kyc.reject.incomplete',
];

class KycReviewApi {
  KycReviewApi(this.auth);

  final AuthService auth;

  /// The review queue. Throws not found for anyone who is not a platform admin.
  Future<List<PendingKyc>> pending() async {
    final body = await auth.authorized((token) => auth.api.get('/admin/kyc/pending', token: token));
    return [
      if (body is List)
        for (final item in body)
          if (item is Map) PendingKyc.fromJson(Map<String, Object?>.from(item)),
    ];
  }

  Future<void> decide(String roleId, {required bool verified, String? reasonKey}) async {
    await auth.authorized(
      (token) => auth.api.post(
        '/admin/kyc/$roleId/decision',
        body: {'decision': verified ? 'verified' : 'rejected', 'reasonKey': ?reasonKey},
        token: token,
      ),
    );
  }
}

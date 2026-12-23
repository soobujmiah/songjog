import 'dart:convert';

/// The shop's points rule: spend a set amount to earn a point, and each
/// point is worth a set amount off a later purchase.
class LoyaltyRule {
  const LoyaltyRule({this.enabled = false, this.takaPerPoint = 100, this.pointValueMinor = 100});

  static const storageKey = 'loyalty_rule';

  final bool enabled;

  /// Taka spent for one point.
  final int takaPerPoint;

  /// What one point takes off, in poisha.
  final int pointValueMinor;

  /// Points for a purchase of [amountMinor].
  int pointsFor(int amountMinor) =>
      !enabled || amountMinor <= 0 || takaPerPoint <= 0 ? 0 : amountMinor ~/ (takaPerPoint * 100);

  /// Money off for [points].
  int valueOf(int points) => points * pointValueMinor;

  /// Points needed to take [minor] off, rounded up.
  int pointsForValue(int minor) => pointValueMinor <= 0 ? 0 : (minor + pointValueMinor - 1) ~/ pointValueMinor;

  String encode() => jsonEncode({'enabled': enabled, 'taka_per_point': takaPerPoint, 'point_value_minor': pointValueMinor});

  static LoyaltyRule decode(String? raw) {
    if (raw == null) return const LoyaltyRule();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const LoyaltyRule();
      int whole(Object? v, int fallback) => v is int && v > 0 ? v : fallback;
      return LoyaltyRule(
        enabled: m['enabled'] == true,
        takaPerPoint: whole(m['taka_per_point'], 100),
        pointValueMinor: whole(m['point_value_minor'], 100),
      );
    } on FormatException {
      return const LoyaltyRule();
    }
  }
}

/// Points added (earned) or taken off (used, or undone by a return).
class LoyaltyEntry {
  const LoyaltyEntry({
    required this.id,
    required this.customerId,
    required this.points,
    required this.at,
    this.transactionId,
    this.note,
  });

  final String id;
  final String customerId;
  final int points;
  final DateTime at;
  final String? transactionId;
  final String? note;
}

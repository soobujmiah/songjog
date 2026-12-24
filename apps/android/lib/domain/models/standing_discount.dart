import 'dart:convert';

/// A lasting discount or scholarship for one person, taken off each time a
/// fee is added for many people at once (such as the month's tuition).
/// Either a share of the fee ([percent]) or a fixed amount ([amountMinor]).
class StandingDiscount {
  const StandingDiscount({required this.label, this.percent, this.amountMinor})
      : assert((percent == null) != (amountMinor == null));

  /// What it is called on the account, such as "Merit scholarship".
  final String label;

  /// 1 to 100.
  final int? percent;
  final int? amountMinor;

  /// The amount taken off [feeMinor], never more than the fee.
  int off(int feeMinor) {
    if (feeMinor <= 0) return 0;
    final v = percent != null ? (feeMinor * percent! / 100).round() : amountMinor!;
    return v > feeMinor ? feeMinor : v;
  }

  Map<String, Object?> toJson() => {'label': label, 'percent': percent, 'amount': amountMinor};

  static StandingDiscount? fromJson(Object? r) {
    if (r is! Map || r['label'] is! String || (r['label'] as String).trim().isEmpty) return null;
    final p = r['percent'];
    final a = r['amount'];
    if (p is int && p >= 1 && p <= 100) return StandingDiscount(label: r['label'] as String, percent: p);
    if (a is int && a > 0) return StandingDiscount(label: r['label'] as String, amountMinor: a);
    return null;
  }
}

/// Standing discounts by person id.
class DiscountBook {
  const DiscountBook([this.byPerson = const {}]);

  static const storageKey = 'standing_discounts';

  final Map<String, StandingDiscount> byPerson;

  StandingDiscount? of(String personId) => byPerson[personId];

  DiscountBook set(String personId, StandingDiscount? d) {
    final next = {...byPerson}..remove(personId);
    if (d != null) next[personId] = d;
    return DiscountBook(next);
  }

  String encode() => jsonEncode({for (final e in byPerson.entries) e.key: e.value.toJson()});

  static DiscountBook decode(String? raw) {
    if (raw == null || raw.isEmpty) return const DiscountBook();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const DiscountBook();
      return DiscountBook({
        for (final e in m.entries)
          if (e.key is String && StandingDiscount.fromJson(e.value) != null) e.key as String: StandingDiscount.fromJson(e.value)!,
      });
    } on FormatException {
      return const DiscountBook();
    }
  }
}

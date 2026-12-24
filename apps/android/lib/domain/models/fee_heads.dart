import 'dart:convert';

import '../workspace/workspace_profile.dart';

/// Label keys of the standard heads money is taken or charged under, per
/// kind of person. The owner can change the list; these are the defaults.
const defaultFeeHeadKeys = <PersonKind, List<String>>{
  PersonKind.student: [
    'head_admission',
    'head_tuition',
    'head_session',
    'head_exam',
    'head_registration',
    'head_books',
    'head_uniform',
    'head_transport',
    'head_hostel',
    'head_lab',
    'head_certificate',
    'head_late_fine',
    'head_other',
  ],
  PersonKind.patient: [
    'head_treatment',
    'head_consultation',
    'head_tests',
    'head_medicine',
    'head_bed',
    'head_surgery',
    'head_ambulance',
    'head_advance',
    'head_other',
  ],
  PersonKind.member: [
    'head_member_admission',
    'head_monthly_dues',
    'head_yearly_dues',
    'head_donation',
    'head_event',
    'head_other',
  ],
};

/// The organization's own list of heads, or null to use the defaults.
class FeeHeads {
  const FeeHeads._();

  static const storageKey = 'fee_heads';

  static List<String>? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return null;
      final heads = [for (final h in list) if (h is String && h.trim().isNotEmpty) h.trim()];
      return heads.isEmpty ? null : heads;
    } on FormatException {
      return null;
    }
  }

  static String encode(List<String> heads) => jsonEncode(heads);

  static const pricesKey = 'fee_prices';

  /// Fixed amounts for some heads, such as a doctor's fee or the exam fee.
  static Map<String, int> decodePrices(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const {};
      return {for (final e in m.entries) if (e.key is String && e.value is int && (e.value as int) > 0) e.key as String: e.value as int};
    } on FormatException {
      return const {};
    }
  }

  static String encodePrices(Map<String, int> prices) => jsonEncode(prices);
}

/// What is still owed under each head: charges due by now minus money taken
/// under the same head. Only heads with something owed are listed.
Map<String, int> duesByHead(Iterable<(String, int)> dueCharges, Iterable<(String, int)> collections) {
  final owed = <String, int>{};
  for (final (head, amount) in dueCharges) {
    owed[head] = (owed[head] ?? 0) + amount;
  }
  for (final (head, amount) in collections) {
    if (owed.containsKey(head)) owed[head] = owed[head]! - amount;
  }
  owed.removeWhere((_, v) => v <= 0);
  return owed;
}

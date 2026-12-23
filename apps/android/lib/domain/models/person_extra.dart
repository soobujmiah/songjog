import 'dart:convert';

import '../workspace/workspace_profile.dart';

/// More details kept for a person, as label key → text. Kept beside the
/// person record so older records need no change.
const personExtraFields = <PersonKind, List<String>>{
  PersonKind.student: ['extra_father', 'extra_mother', 'extra_birth_date', 'extra_gender', 'extra_blood_group', 'extra_religion', 'extra_address', 'extra_previous_school', 'extra_guardian_phone'],
  PersonKind.patient: ['extra_age', 'extra_gender', 'extra_blood_group', 'extra_address', 'extra_emergency_contact', 'extra_allergies'],
  PersonKind.member: ['extra_father', 'extra_birth_date', 'extra_blood_group', 'extra_profession', 'extra_address', 'extra_nominee'],
};

class PersonExtra {
  const PersonExtra._();

  static String key(String personId) => 'person_extra_$personId';

  static Map<String, String> decode(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const {};
      return {for (final e in m.entries) if (e.key is String && e.value is String && (e.value as String).trim().isNotEmpty) e.key as String: (e.value as String).trim()};
    } on FormatException {
      return const {};
    }
  }

  static String encode(Map<String, String> values) =>
      jsonEncode({for (final e in values.entries) if (e.value.trim().isNotEmpty) e.key: e.value.trim()});
}

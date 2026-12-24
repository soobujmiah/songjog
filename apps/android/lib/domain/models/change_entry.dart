/// What happened to a record.
enum ChangeAction { added, edited, archived, restored, removed }

/// One line in the change log: who/what changed, when, and the fields
/// before and after. Field keys are label keys, so the log reads in the
/// language the owner is using today.
class ChangeEntry {
  const ChangeEntry({
    required this.id,
    required this.at,
    required this.entity,
    required this.entityId,
    required this.action,
    this.label,
    this.before = const {},
    this.after = const {},
  });

  final String id;
  final DateTime at;

  /// Kind of record, such as person, program or medicine.
  final String entity;
  final String entityId;
  final ChangeAction action;

  /// The record's name when it changed, so a removed record still reads.
  final String? label;
  final Map<String, String> before;
  final Map<String, String> after;

  /// Fields whose value differs, in the order they first appear.
  List<(String field, String? from, String? to)> get changes {
    final fields = <String>{...before.keys, ...after.keys};
    return [
      for (final f in fields)
        if (before[f] != after[f]) (f, before[f], after[f]),
    ];
  }
}

/// A record as label key to shown value, dropping empty values.
Map<String, String> snapshot(Map<String, Object?> fields) => {
      for (final e in fields.entries)
        if (e.value != null && '${e.value}'.trim().isNotEmpty) e.key: '${e.value}'.trim(),
    };

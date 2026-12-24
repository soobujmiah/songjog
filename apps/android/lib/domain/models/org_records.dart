/// Records nonprofits and associations keep beyond members and dues:
/// donations, projects and their spending, beneficiaries and the help they
/// got, meetings, committee posts, elections and events.
library;

enum OrgKind { donation, project, projectSpend, beneficiary, help, meeting, committeePost, election, event, registration }

/// One saved record. [data] holds the kind's own fields.
class OrgRecord {
  const OrgRecord({required this.id, required this.kind, required this.at, required this.data, this.archived = false});

  final String id;
  final OrgKind kind;
  final DateTime at;
  final Map<String, Object?> data;
  final bool archived;

  String text(String key) => data[key] is String ? data[key] as String : '';
  String? maybe(String key) => data[key] is String && (data[key] as String).trim().isNotEmpty ? data[key] as String : null;
  int whole(String key) => data[key] is int ? data[key] as int : 0;
  DateTime? date(String key) => data[key] is String ? DateTime.tryParse(data[key] as String) : null;
  List<String> ids(String key) => [if (data[key] is List) for (final v in data[key] as List) if (v is String) v];

  OrgRecord copyWith({Map<String, Object?>? data, bool? archived, DateTime? at}) =>
      OrgRecord(id: id, kind: kind, at: at ?? this.at, data: data ?? this.data, archived: archived ?? this.archived);

  /// Money this record brought in; donations and event fees.
  int get incomeMinor => switch (kind) {
        OrgKind.donation || OrgKind.registration => whole('amount_minor'),
        _ => 0,
      };

  /// Money this record paid out: project spending and cash help.
  int get spendingMinor => switch (kind) {
        OrgKind.projectSpend || OrgKind.help => whole('amount_minor'),
        _ => 0,
      };

  /// Money records keep their amount once saved; only other details change.
  bool get isMoney => incomeMinor != 0 || spendingMinor != 0;
}

/// A candidate's line in an election result.
class Candidate {
  const Candidate({required this.name, this.personId, this.votes = 0});

  final String name;
  final String? personId;
  final int votes;

  Map<String, Object?> toJson() => {'name': name, 'person_id': personId, 'votes': votes};

  static Candidate? fromJson(Object? raw) {
    if (raw is! Map || raw['name'] is! String) return null;
    return Candidate(
      name: raw['name'] as String,
      personId: raw['person_id'] is String ? raw['person_id'] as String : null,
      votes: raw['votes'] is int ? raw['votes'] as int : 0,
    );
  }
}

/// One post in an election and who stood for it.
class ElectionPost {
  const ElectionPost({required this.post, this.candidates = const []});

  final String post;
  final List<Candidate> candidates;

  /// The most votes; null when nobody has votes or the top is a tie.
  Candidate? get winner {
    if (candidates.isEmpty) return null;
    final sorted = [...candidates]..sort((a, b) => b.votes.compareTo(a.votes));
    if (sorted.first.votes == 0) return null;
    if (sorted.length > 1 && sorted[1].votes == sorted.first.votes) return null;
    return sorted.first;
  }

  Map<String, Object?> toJson() => {'post': post, 'candidates': [for (final c in candidates) c.toJson()]};

  static ElectionPost? fromJson(Object? raw) {
    if (raw is! Map || raw['post'] is! String) return null;
    final list = raw['candidates'];
    return ElectionPost(
      post: raw['post'] as String,
      candidates: [if (list is List) for (final c in list) ?Candidate.fromJson(c)],
    );
  }
}

List<ElectionPost> electionPosts(OrgRecord election) {
  final raw = election.data['posts'];
  return [if (raw is List) for (final p in raw) ?ElectionPost.fromJson(p)];
}

/// Totals for one project: what it raised, what it spent and its balance.
class ProjectTotals {
  const ProjectTotals({required this.raisedMinor, required this.spentMinor, required this.helped});

  final int raisedMinor;
  final int spentMinor;
  final int helped;

  int get balanceMinor => raisedMinor - spentMinor;
}

ProjectTotals projectTotals(String projectId, Iterable<OrgRecord> records) {
  var raised = 0;
  var spent = 0;
  final people = <String>{};
  for (final r in records) {
    if (r.text('project_id') != projectId) continue;
    raised += r.kind == OrgKind.donation ? r.incomeMinor : 0;
    spent += r.spendingMinor;
    if (r.kind == OrgKind.help) people.add(r.text('beneficiary_id'));
  }
  return ProjectTotals(raisedMinor: raised, spentMinor: spent, helped: people.length);
}

/// Committee posts held on [day].
Iterable<OrgRecord> currentCommittee(Iterable<OrgRecord> records, DateTime day) => records.where((r) {
      if (r.kind != OrgKind.committeePost || r.archived) return false;
      final from = r.date('from_on');
      final to = r.date('to_on');
      return (from == null || !from.isAfter(day)) && (to == null || !to.isBefore(DateTime(day.year, day.month, day.day)));
    });

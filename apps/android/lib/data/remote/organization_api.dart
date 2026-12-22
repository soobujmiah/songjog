import '../../application/auth/auth_service.dart';
import 'api_client.dart';

/// Roles a person may ask for with a join code (owner/admin are granted only).
const joinableRoles = ['student', 'teacher', 'staff', 'guardian', 'member', 'patient', 'customer'];

class OrganizationInfo {
  const OrganizationInfo({required this.id, required this.name, required this.orgType, this.joinCode});

  final String id;
  final String name;

  /// The Songjog business type key, e.g. `school` or `generalShop`.
  final String orgType;

  /// Shown only to owners and admins.
  final String? joinCode;

  static OrganizationInfo fromJson(Map<String, Object?> json) => OrganizationInfo(
        id: '${json['id']}',
        name: '${json['name'] ?? ''}',
        orgType: '${json['orgType'] ?? ''}',
        joinCode: json['joinCode'] as String?,
      );
}

/// One membership of the signed-in account: an organization and a role.
class MembershipContext {
  const MembershipContext({
    required this.membershipId,
    required this.role,
    required this.status,
    required this.organization,
  });

  final String membershipId;
  final String role;

  /// `pending`, `active`, `rejected` or `removed`.
  final String status;
  final OrganizationInfo organization;

  bool get isActive => status == 'active';
  bool get canManage => isActive && (role == 'owner' || role == 'admin');

  static MembershipContext fromJson(Map<String, Object?> json) {
    final org = json['organization'];
    return MembershipContext(
      membershipId: '${json['membershipId']}',
      role: '${json['role'] ?? ''}',
      status: '${json['status'] ?? ''}',
      organization: OrganizationInfo.fromJson(
        org is Map ? Map<String, Object?>.from(org) : const <String, Object?>{},
      ),
    );
  }
}

class MemberInfo {
  const MemberInfo({
    required this.membershipId,
    required this.role,
    required this.status,
    this.displayName,
    this.email,
    this.phone,
  });

  final String membershipId;
  final String role;
  final String status;
  final String? displayName;
  final String? email;
  final String? phone;

  String get label => displayName ?? email ?? phone ?? '';

  static MemberInfo fromJson(Map<String, Object?> json) => MemberInfo(
        membershipId: '${json['membershipId']}',
        role: '${json['role'] ?? ''}',
        status: '${json['status'] ?? ''}',
        displayName: json['displayName'] as String?,
        email: json['email'] as String?,
        phone: json['phone'] as String?,
      );
}

enum JoinStatus { requested, alreadyMember }

class JoinOutcome {
  const JoinOutcome(this.status, this.context);

  final JoinStatus status;
  final MembershipContext context;
}

/// Organizations and memberships on the platform backend. Every decision
/// (who may approve, who sees the join code) is made by the server.
class OrganizationApi {
  OrganizationApi(this.auth);

  final AuthService auth;

  Future<List<MembershipContext>> mine() async {
    final body = await auth.authorized((token) => auth.api.get('/orgs/mine', token: token));
    return _contexts(body);
  }

  Future<MembershipContext> create(String name, String orgType) async {
    final body = await auth.authorized(
      (token) => auth.api.post('/orgs', body: {'name': name, 'orgType': orgType}, token: token),
    );
    return MembershipContext.fromJson(Map<String, Object?>.from(body as Map));
  }

  /// Throws [ApiException] with [ApiFailureKind.notFound] for an unknown code.
  Future<JoinOutcome> join(String code, String role) async {
    final body = await auth.authorized(
      (token) => auth.api.post('/orgs/join', body: {'code': code, 'role': role}, token: token),
    );
    final map = Map<String, Object?>.from(body as Map);
    final context = MembershipContext.fromJson(Map<String, Object?>.from(map['context'] as Map));
    return JoinOutcome(
      map['status'] == 'already_member' ? JoinStatus.alreadyMember : JoinStatus.requested,
      context,
    );
  }

  Future<List<MemberInfo>> members(String orgId, {String? status}) async {
    final query = status == null ? '' : '?status=$status';
    final body = await auth.authorized((token) => auth.api.get('/orgs/$orgId/members$query', token: token));
    return _members(body);
  }

  /// [decision] is `approve`, `reject` or `remove`. Returns the updated list.
  Future<List<MemberInfo>> decide(String orgId, String membershipId, String decision) async {
    final body = await auth.authorized(
      (token) => auth.api.post('/orgs/$orgId/members/$membershipId/$decision', token: token),
    );
    return _members(body);
  }

  Future<OrganizationInfo> rotateJoinCode(String orgId) async {
    final body = await auth.authorized((token) => auth.api.post('/orgs/$orgId/join-code', token: token));
    return OrganizationInfo.fromJson(Map<String, Object?>.from(body as Map));
  }

  static List<MembershipContext> _contexts(Object? body) => [
        if (body is List)
          for (final item in body)
            if (item is Map) MembershipContext.fromJson(Map<String, Object?>.from(item)),
      ];

  static List<MemberInfo> _members(Object? body) => [
        if (body is List)
          for (final item in body)
            if (item is Map) MemberInfo.fromJson(Map<String, Object?>.from(item)),
      ];
}

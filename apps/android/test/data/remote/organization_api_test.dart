import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/application/auth/auth_service.dart';
import 'package:songjog/data/remote/api_client.dart';
import 'package:songjog/data/remote/organization_api.dart';

class ScriptedTransport implements ApiTransport {
  ScriptedTransport(this.routes);

  final Map<String, ApiResponse> routes;
  final calls = <String>[];
  final tokens = <String?>[];

  @override
  Future<ApiResponse> send(String method, String path, {Object? body, String? token}) async {
    calls.add('$method $path');
    tokens.add(token);
    return routes['$method $path'] ?? const ApiResponse(404, {'message': 'error.not_found'});
  }
}

Map<String, Object?> context(String role, String status, {String? code}) => {
      'membershipId': 'm-$role',
      'role': role,
      'status': status,
      'organization': {'id': 'org-1', 'name': 'আলোর পাঠশালা', 'orgType': 'school', 'joinCode': code},
    };

Future<(OrganizationApi, ScriptedTransport)> signedIn(Map<String, ApiResponse> routes) async {
  final transport = ScriptedTransport(routes);
  final storage = MemorySessionStorage();
  await storage.write(const StoredSession(token: 'session-token', userId: 'u1', email: 'a@example.test'));
  final auth = AuthService(api: ApiClient(transport), storage: storage);
  await auth.restore();
  return (OrganizationApi(auth), transport);
}

void main() {
  test('lists every membership with its role, status and manager rights', () async {
    final (api, transport) = await signedIn({
      'GET /orgs/mine': ApiResponse(200, [
        context('owner', 'active', code: 'ABCD2345'),
        context('student', 'pending'),
      ]),
    });

    final items = await api.mine();
    expect(items.map((c) => c.role), ['owner', 'student']);
    expect(items.first.canManage, isTrue);
    expect(items.first.organization.joinCode, 'ABCD2345');
    expect(items.last.canManage, isFalse);
    expect(items.last.isActive, isFalse);
    expect(transport.tokens.single, 'session-token');
  });

  test('a join returns the pending request', () async {
    final (api, transport) = await signedIn({
      'POST /orgs/join': ApiResponse(200, {'status': 'requested', 'context': context('student', 'pending')}),
    });
    final outcome = await api.join('ABCD2345', 'student');
    expect(outcome.status, JoinStatus.requested);
    expect(outcome.context.status, 'pending');
    expect(transport.calls, ['POST /orgs/join']);
  });

  test('an unknown code is reported as not found', () async {
    final (api, _) = await signedIn({
      'POST /orgs/join': const ApiResponse(404, {'message': 'error.org.join_code_not_found'}),
    });
    await expectLater(
      api.join('ZZZZZZZZ', 'student'),
      throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiFailureKind.notFound)),
    );
  });

  test('approving returns the updated member list', () async {
    final (api, transport) = await signedIn({
      'POST /orgs/org-1/members/m-2/approve': const ApiResponse(200, [
        {'membershipId': 'm-2', 'role': 'student', 'status': 'active', 'displayName': 'রিমা'},
      ]),
    });
    final members = await api.decide('org-1', 'm-2', 'approve');
    expect(members.single.status, 'active');
    expect(members.single.label, 'রিমা');
    expect(transport.calls, ['POST /orgs/org-1/members/m-2/approve']);
  });

  test('without a session nothing is sent', () async {
    final transport = ScriptedTransport({});
    final api = OrganizationApi(AuthService(api: ApiClient(transport), storage: MemorySessionStorage()));
    await expectLater(api.mine(), throwsA(isA<ApiException>()));
    expect(transport.calls, isEmpty);
  });
}

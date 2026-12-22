import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/application/auth/auth_service.dart';
import 'package:songjog/application/auth/google_identity.dart';
import 'package:songjog/data/remote/api_client.dart';

class RecordingTransport implements ApiTransport {
  RecordingTransport(this.respond);

  final ApiResponse Function(String method, String path, Object? body) respond;
  final calls = <String>[];
  final bodies = <Object?>[];

  @override
  Future<ApiResponse> send(String method, String path, {Object? body, String? token}) async {
    calls.add('$method $path');
    bodies.add(body);
    return respond(method, path, body);
  }
}

class FakeGoogle implements GoogleIdentity {
  FakeGoogle(this.result);

  GoogleIdTokenResult result;
  int signOuts = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<GoogleIdTokenResult> obtainIdToken() async => result;

  @override
  Future<void> signOut() async => signOuts++;
}

void main() {
  const picked = GoogleIdTokenResult(
    GoogleIdTokenStatus.obtained,
    idToken: 'header.payload.signature',
    email: 'rima@example.test',
  );

  test('a verified Google sign-in stores the server session and the address', () async {
    final transport = RecordingTransport(
      (_, _, _) => const ApiResponse(200, {'status': 'authenticated', 'token': 'tok', 'userId': 'u1'}),
    );
    final storage = MemorySessionStorage();
    final auth = AuthService(api: ApiClient(transport), storage: storage, google: FakeGoogle(picked));

    expect(auth.googleAvailable, isTrue);
    expect(await auth.signInWithGoogle(), GoogleSignInStatus.authenticated);
    expect(transport.calls, ['POST /auth/google']);
    expect(transport.bodies.single, {'idToken': 'header.payload.signature'});
    expect(auth.current?.token, 'tok');
    expect(auth.current?.label, 'rima@example.test');
    expect((await storage.read())?.userId, 'u1');
  });

  test('a cancelled account picker sends nothing to the server', () async {
    final transport = RecordingTransport((_, _, _) => const ApiResponse(500, null));
    final auth = AuthService(
      api: ApiClient(transport),
      storage: MemorySessionStorage(),
      google: FakeGoogle(const GoogleIdTokenResult(GoogleIdTokenStatus.cancelled)),
    );

    expect(await auth.signInWithGoogle(), GoogleSignInStatus.cancelled);
    expect(transport.calls, isEmpty);
    expect(auth.isSignedIn, isFalse);
  });

  test('server answers map to statuses without creating a session', () async {
    for (final entry in {
      'not_configured': GoogleSignInStatus.notConfigured,
      'rate_limited': GoogleSignInStatus.rateLimited,
      'rejected': GoogleSignInStatus.rejected,
    }.entries) {
      final auth = AuthService(
        api: ApiClient(RecordingTransport((_, _, _) => ApiResponse(200, {'status': entry.key}))),
        storage: MemorySessionStorage(),
        google: FakeGoogle(picked),
      );
      expect(await auth.signInWithGoogle(), entry.value);
      expect(auth.isSignedIn, isFalse);
    }
  });

  test('Google sign-in is hidden without a backend or a client id', () async {
    expect(
      AuthService(api: ApiClient.unconfigured(), storage: MemorySessionStorage(), google: FakeGoogle(picked))
          .googleAvailable,
      isFalse,
    );
    expect(
      AuthService(
        api: ApiClient(RecordingTransport((_, _, _) => const ApiResponse(200, null))),
        storage: MemorySessionStorage(),
      ).googleAvailable,
      isFalse,
    );
  });

  test('signing out clears the session and forgets the Google account', () async {
    final google = FakeGoogle(picked);
    final auth = AuthService(
      api: ApiClient(RecordingTransport(
        (_, _, _) => const ApiResponse(200, {'status': 'authenticated', 'token': 't', 'userId': 'u'}),
      )),
      storage: MemorySessionStorage(),
      google: google,
    );
    await auth.signInWithGoogle();
    await auth.signOut();
    expect(auth.isSignedIn, isFalse);
    expect(google.signOuts, 1);
  });
}

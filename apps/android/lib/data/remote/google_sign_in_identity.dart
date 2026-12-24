import 'package:google_sign_in/google_sign_in.dart' hide GoogleIdentity;

import '../../application/auth/google_identity.dart';

/// The OAuth "Web application" client id from the owner's Google Cloud
/// project, injected at build time with
/// `--dart-define=SONGJOG_GOOGLE_SERVER_CLIENT_ID=...`. It is the audience
/// the backend checks (GOOGLE_CLIENT_IDS). It is not a secret, but it is
/// never committed so each environment uses its own project.
const String kGoogleServerClientId = String.fromEnvironment('SONGJOG_GOOGLE_SERVER_CLIENT_ID');

/// Google sign-in through the platform account picker (Credential Manager
/// on Android).
class GoogleSignInIdentity implements GoogleIdentity {
  GoogleSignInIdentity(this.serverClientId);

  final String serverClientId;
  Future<void>? _initialized;

  static GoogleIdentity fromEnvironment() => kGoogleServerClientId.isEmpty
      ? const UnconfiguredGoogleIdentity()
      : GoogleSignInIdentity(kGoogleServerClientId);

  @override
  bool get isConfigured => serverClientId.isNotEmpty;

  Future<void> _ready() =>
      _initialized ??= GoogleSignIn.instance.initialize(serverClientId: serverClientId);

  @override
  Future<GoogleIdTokenResult> obtainIdToken() async {
    try {
      await _ready();
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        return const GoogleIdTokenResult(GoogleIdTokenStatus.unavailable);
      }
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        return const GoogleIdTokenResult(GoogleIdTokenStatus.unavailable);
      }
      return GoogleIdTokenResult(GoogleIdTokenStatus.obtained, idToken: idToken, email: account.email);
    } on GoogleSignInException catch (e) {
      switch (e.code) {
        case GoogleSignInExceptionCode.canceled:
        case GoogleSignInExceptionCode.interrupted:
          return const GoogleIdTokenResult(GoogleIdTokenStatus.cancelled);
        case GoogleSignInExceptionCode.clientConfigurationError:
        case GoogleSignInExceptionCode.providerConfigurationError:
          return const GoogleIdTokenResult(GoogleIdTokenStatus.notConfigured);
        default:
          return const GoogleIdTokenResult(GoogleIdTokenStatus.unavailable);
      }
    } catch (_) {
      return const GoogleIdTokenResult(GoogleIdTokenStatus.unavailable);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _ready();
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Forgetting the picker choice is best effort; the Songjog session is
      // already cleared by the caller.
    }
  }
}

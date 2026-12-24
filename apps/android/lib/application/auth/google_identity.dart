/// Obtaining a Google ID token on the device. The token is sent to the
/// Songjog backend, which verifies it with Google's keys; the app never
/// treats the token itself as proof of anything.
library;

enum GoogleIdTokenStatus { obtained, cancelled, notConfigured, unavailable }

class GoogleIdTokenResult {
  const GoogleIdTokenResult(this.status, {this.idToken, this.email});

  final GoogleIdTokenStatus status;
  final String? idToken;

  /// The chosen Google account's address, for display only.
  final String? email;
}

abstract interface class GoogleIdentity {
  /// False when this build has no OAuth client id; the button is hidden.
  bool get isConfigured;

  Future<GoogleIdTokenResult> obtainIdToken();

  /// Forgets the chosen Google account on this device.
  Future<void> signOut();
}

/// For builds and tests without a Google client id.
class UnconfiguredGoogleIdentity implements GoogleIdentity {
  const UnconfiguredGoogleIdentity();

  @override
  bool get isConfigured => false;

  @override
  Future<GoogleIdTokenResult> obtainIdToken() async =>
      const GoogleIdTokenResult(GoogleIdTokenStatus.notConfigured);

  @override
  Future<void> signOut() async {}
}

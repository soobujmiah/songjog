import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/remote/api_client.dart';
import 'google_identity.dart';

/// Where the session token lives between launches. Production uses
/// app-private shared preferences; tests use memory.
abstract interface class SessionStorage {
  Future<StoredSession?> read();
  Future<void> write(StoredSession session);
  Future<void> clear();
}

class StoredSession {
  const StoredSession({
    required this.token,
    required this.userId,
    this.phone = '',
    this.email = '',
    this.activeRoleId,
  });

  final String token;
  final String userId;

  /// The server role this session acts as (for example a merchant role);
  /// null until the person picks one.
  final String? activeRoleId;

  /// The number the person signed in with, as they typed it (for display).
  final String phone;

  /// The Google account address the person chose (for display).
  final String email;

  /// What to show as "signed in as".
  String get label => email.isNotEmpty ? email : phone;
}

class MemorySessionStorage implements SessionStorage {
  StoredSession? _session;

  @override
  Future<StoredSession?> read() async => _session;

  @override
  Future<void> write(StoredSession session) async => _session = session;

  @override
  Future<void> clear() async => _session = null;
}

class PreferencesSessionStorage implements SessionStorage {
  static const _tokenKey = 'songjog_session_token';
  static const _userKey = 'songjog_session_user';
  static const _phoneKey = 'songjog_session_phone';
  static const _emailKey = 'songjog_session_email';
  static const _roleKey = 'songjog_session_role';

  @override
  Future<StoredSession?> read() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    final user = prefs.getString(_userKey);
    if (token == null || user == null) return null;
    return StoredSession(
      token: token,
      userId: user,
      phone: prefs.getString(_phoneKey) ?? '',
      email: prefs.getString(_emailKey) ?? '',
      activeRoleId: prefs.getString(_roleKey),
    );
  }

  @override
  Future<void> write(StoredSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, session.token);
    await prefs.setString(_userKey, session.userId);
    await prefs.setString(_phoneKey, session.phone);
    await prefs.setString(_emailKey, session.email);
    final role = session.activeRoleId;
    if (role == null) {
      await prefs.remove(_roleKey);
    } else {
      await prefs.setString(_roleKey, role);
    }
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
    await prefs.remove(_phoneKey);
    await prefs.remove(_emailKey);
    await prefs.remove(_roleKey);
  }
}

enum OtpRequestStatus { sent, invalidPhone, rateLimited }

class OtpRequestResult {
  const OtpRequestResult(this.status, {this.retryAfterSeconds = 0});

  final OtpRequestStatus status;
  final int retryAfterSeconds;
}

enum OtpVerifyStatus { authenticated, invalidCode, expired, tooManyAttempts, invalidPhone, rateLimited }

enum GoogleSignInStatus { authenticated, cancelled, notConfigured, unavailable, rejected, rateLimited }

class AccountRole {
  const AccountRole({required this.id, required this.type, required this.kycVerified});

  final String id;

  /// Server role type: customer, merchant, rider or professional.
  final String type;
  final bool kycVerified;
}

/// One central account: Google sign-in first, phone + one-time code as the
/// second way in. The backend verifies every credential; the app only
/// keeps the session token it returns.
///
/// Signing in never touches local business records: the workspace keeps
/// working offline, signed in or not.
class AuthService {
  AuthService({
    required this.api,
    required this.storage,
    this.google = const UnconfiguredGoogleIdentity(),
  });

  final ApiClient api;
  final SessionStorage storage;
  final GoogleIdentity google;

  /// Google sign-in needs both a Google client id and a backend.
  bool get googleAvailable => google.isConfigured && api.isConfigured;

  final ValueNotifier<StoredSession?> _session = ValueNotifier(null);
  ValueListenable<StoredSession?> get session => _session;
  StoredSession? get current => _session.value;
  bool get isSignedIn => _session.value != null;

  Future<void> restore() async {
    try {
      _session.value = await storage.read();
    } catch (_) {
      _session.value = null;
    }
  }

  Future<OtpRequestResult> requestCode(String phone) async {
    final body = await api.post('/auth/otp/request', body: {'phone': phone.trim()});
    final map = body is Map ? body : const {};
    switch (map['status']) {
      case 'sent':
        return OtpRequestResult(OtpRequestStatus.sent, retryAfterSeconds: _int(map['retryAfterSeconds']));
      case 'rate_limited':
        return OtpRequestResult(OtpRequestStatus.rateLimited, retryAfterSeconds: _int(map['retryAfterSeconds']));
      default:
        return const OtpRequestResult(OtpRequestStatus.invalidPhone);
    }
  }

  Future<OtpVerifyStatus> verifyCode(String phone, String code) async {
    final body = await api.post('/auth/otp/verify', body: {'phone': phone.trim(), 'code': code.trim()});
    final map = body is Map ? body : const {};
    switch (map['status']) {
      case 'authenticated':
        final token = map['token'];
        final userId = map['userId'];
        if (token is! String || userId is! String) return OtpVerifyStatus.invalidCode;
        final stored = StoredSession(token: token, userId: userId, phone: phone.trim());
        await storage.write(stored);
        _session.value = stored;
        return OtpVerifyStatus.authenticated;
      case 'rejected':
        switch (map['reason']) {
          case 'expired':
            return OtpVerifyStatus.expired;
          case 'too_many_attempts':
            return OtpVerifyStatus.tooManyAttempts;
          default:
            return OtpVerifyStatus.invalidCode;
        }
      case 'rate_limited':
        return OtpVerifyStatus.rateLimited;
      default:
        return OtpVerifyStatus.invalidPhone;
    }
  }

  Future<GoogleSignInStatus> signInWithGoogle() async {
    if (!api.isConfigured) throw const ApiException(ApiFailureKind.notConfigured);
    final picked = await google.obtainIdToken();
    switch (picked.status) {
      case GoogleIdTokenStatus.cancelled:
        return GoogleSignInStatus.cancelled;
      case GoogleIdTokenStatus.notConfigured:
        return GoogleSignInStatus.notConfigured;
      case GoogleIdTokenStatus.unavailable:
        return GoogleSignInStatus.unavailable;
      case GoogleIdTokenStatus.obtained:
        break;
    }
    final body = await api.post('/auth/google', body: {'idToken': picked.idToken});
    final map = body is Map ? body : const {};
    switch (map['status']) {
      case 'authenticated':
        final token = map['token'];
        final userId = map['userId'];
        if (token is! String || userId is! String) return GoogleSignInStatus.rejected;
        final stored = StoredSession(token: token, userId: userId, email: picked.email ?? '');
        await storage.write(stored);
        _session.value = stored;
        return GoogleSignInStatus.authenticated;
      case 'not_configured':
        return GoogleSignInStatus.notConfigured;
      case 'rate_limited':
        return GoogleSignInStatus.rateLimited;
      default:
        return GoogleSignInStatus.rejected;
    }
  }

  Future<List<AccountRole>> roles() async {
    final body = await authorized((token) => api.get('/auth/roles', token: token));
    final list = body is List ? body : const [];
    return [
      for (final item in list)
        if (item is Map)
          AccountRole(
            id: '${item['id'] ?? ''}',
            type: '${item['type'] ?? ''}',
            kycVerified: item['kycVerified'] == true,
          ),
    ];
  }

  /// Acts as [roleId] from now on. The server checks that the role belongs
  /// to this account and issues a new session token for it. Returns false
  /// when the role is not this account's.
  Future<bool> switchRole(String roleId) async {
    final current = _session.value;
    if (current == null) throw const ApiException(ApiFailureKind.unauthorized);
    final body = await authorized((token) => api.post('/auth/roles/switch', body: {'roleId': roleId}, token: token));
    final map = body is Map ? body : const {};
    final token = map['token'];
    if (map['status'] != 'switched' || token is! String) return false;
    final next = StoredSession(
      token: token,
      userId: current.userId,
      phone: current.phone,
      email: current.email,
      activeRoleId: roleId,
    );
    await storage.write(next);
    _session.value = next;
    return true;
  }

  /// Runs [call] with the session token. A 401 means the session is no longer
  /// valid on the server, so the local session is cleared.
  Future<Object?> authorized(Future<Object?> Function(String token) call) async {
    final session = _session.value;
    if (session == null) throw const ApiException(ApiFailureKind.unauthorized);
    try {
      return await call(session.token);
    } on ApiException catch (e) {
      if (e.kind == ApiFailureKind.unauthorized) await signOut();
      rethrow;
    }
  }

  Future<void> signOut() async {
    await storage.clear();
    _session.value = null;
    await google.signOut();
  }

  static int _int(Object? value) => value is int ? value : (value is num ? value.toInt() : 0);
}

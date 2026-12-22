import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/remote/api_client.dart';

/// Where the session token lives between launches. Production uses
/// app-private shared preferences; tests use memory.
abstract interface class SessionStorage {
  Future<StoredSession?> read();
  Future<void> write(StoredSession session);
  Future<void> clear();
}

class StoredSession {
  const StoredSession({required this.token, required this.userId, required this.phone});

  final String token;
  final String userId;

  /// The number the person signed in with, as they typed it (for display).
  final String phone;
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

  @override
  Future<StoredSession?> read() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    final user = prefs.getString(_userKey);
    if (token == null || user == null) return null;
    return StoredSession(token: token, userId: user, phone: prefs.getString(_phoneKey) ?? '');
  }

  @override
  Future<void> write(StoredSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, session.token);
    await prefs.setString(_userKey, session.userId);
    await prefs.setString(_phoneKey, session.phone);
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
    await prefs.remove(_phoneKey);
  }
}

enum OtpRequestStatus { sent, invalidPhone, rateLimited }

class OtpRequestResult {
  const OtpRequestResult(this.status, {this.retryAfterSeconds = 0});

  final OtpRequestStatus status;
  final int retryAfterSeconds;
}

enum OtpVerifyStatus { authenticated, invalidCode, expired, tooManyAttempts, invalidPhone, rateLimited }

class AccountRole {
  const AccountRole({required this.id, required this.type, required this.active});

  final String id;
  final String type;
  final bool active;
}

/// Phone + one-time-code sign-in against the platform backend.
///
/// Signing in never touches local business records: the workspace keeps
/// working offline, signed in or not.
class AuthService {
  AuthService({required this.api, required this.storage});

  final ApiClient api;
  final SessionStorage storage;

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

  Future<List<AccountRole>> roles() async {
    final body = await authorized((token) => api.get('/auth/roles', token: token));
    final list = body is List ? body : (body is Map && body['roles'] is List ? body['roles'] as List : const []);
    return [
      for (final item in list)
        if (item is Map)
          AccountRole(
            id: '${item['id'] ?? item['roleId'] ?? ''}',
            type: '${item['type'] ?? item['roleType'] ?? ''}',
            active: item['active'] == true || item['isActive'] == true,
          ),
    ];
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
  }

  static int _int(Object? value) => value is int ? value : (value is num ? value.toInt() : 0);
}

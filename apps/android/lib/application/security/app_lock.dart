import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The phone's own screen lock: fingerprint, face, pattern, PIN or password.
abstract interface class DeviceAuth {
  /// True when the phone has a screen lock the app can ask for.
  Future<bool> available();

  /// Asks for the phone's screen lock. True when the person passed.
  Future<bool> confirm(String reason);
}

class LocalDeviceAuth implements DeviceAuth {
  final _auth = LocalAuthentication();

  @override
  Future<bool> available() async {
    try {
      return await _auth.isDeviceSupported();
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> confirm(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
    } on PlatformException {
      return false;
    }
  }
}

/// Where the on/off choice is kept. Kept on this phone only, never in a
/// backup: another phone has its own lock.
abstract interface class LockFlagStorage {
  Future<bool> read();
  Future<void> write(bool enabled);
}

class MemoryLockFlagStorage implements LockFlagStorage {
  bool _enabled = false;

  @override
  Future<bool> read() async => _enabled;

  @override
  Future<void> write(bool enabled) async => _enabled = enabled;
}

class PreferencesLockFlagStorage implements LockFlagStorage {
  static const _key = 'songjog_app_lock';

  @override
  Future<bool> read() async => (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  @override
  Future<void> write(bool enabled) async => (await SharedPreferences.getInstance()).setBool(_key, enabled);
}

enum LockChange { done, noScreenLock, notConfirmed }

/// Locks the app behind the phone's own screen lock, so others who pick up
/// the phone can't see the records. "Lock now" is the local sign-out.
class AppLock {
  AppLock({required this.auth, required this.storage, this.timeout = const Duration(minutes: 1), DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DeviceAuth auth;
  final LockFlagStorage storage;

  /// How long the app may sit in the background before it locks again.
  /// Short trips (sharing a PDF, picking a file) don't lock it.
  final Duration timeout;
  final DateTime Function() _clock;

  final ValueNotifier<bool> enabled = ValueNotifier(false);
  final ValueNotifier<bool> locked = ValueNotifier(false);
  DateTime? _leftAt;

  /// Reads the choice; a locked app starts locked.
  Future<void> load() async {
    enabled.value = await storage.read();
    locked.value = enabled.value;
  }

  Future<LockChange> turnOn(String reason) async {
    if (!await auth.available()) return LockChange.noScreenLock;
    if (!await auth.confirm(reason)) return LockChange.notConfirmed;
    await storage.write(true);
    enabled.value = true;
    return LockChange.done;
  }

  Future<LockChange> turnOff(String reason) async {
    if (!await auth.confirm(reason)) return LockChange.notConfirmed;
    await storage.write(false);
    enabled.value = false;
    locked.value = false;
    return LockChange.done;
  }

  void lockNow() {
    if (enabled.value) locked.value = true;
  }

  Future<bool> unlock(String reason) async {
    if (!locked.value) return true;
    final passed = await auth.confirm(reason);
    if (passed) locked.value = false;
    return passed;
  }

  void wentToBackground() => _leftAt = _clock();

  void cameBack() {
    final left = _leftAt;
    _leftAt = null;
    if (enabled.value && left != null && _clock().difference(left) >= timeout) locked.value = true;
  }
}

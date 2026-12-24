import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/application/security/app_lock.dart';

class _FakeAuth implements DeviceAuth {
  bool hasLock = true;
  bool pass = true;
  int asked = 0;

  @override
  Future<bool> available() async => hasLock;

  @override
  Future<bool> confirm(String reason) async {
    asked++;
    return pass;
  }
}

void main() {
  late _FakeAuth auth;
  late MemoryLockFlagStorage storage;
  late DateTime now;
  late AppLock lock;

  setUp(() {
    auth = _FakeAuth();
    storage = MemoryLockFlagStorage();
    now = DateTime(2026, 12, 23, 10);
    lock = AppLock(auth: auth, storage: storage, clock: () => now);
  });

  test('turning on needs a phone screen lock and the owner passing it', () async {
    auth.hasLock = false;
    expect(await lock.turnOn('r'), LockChange.noScreenLock);
    expect(lock.enabled.value, isFalse);

    auth.hasLock = true;
    auth.pass = false;
    expect(await lock.turnOn('r'), LockChange.notConfirmed);
    expect(await storage.read(), isFalse);

    auth.pass = true;
    expect(await lock.turnOn('r'), LockChange.done);
    expect(lock.enabled.value, isTrue);
    expect(await storage.read(), isTrue);
  });

  test('a locked app starts locked and opens only when the owner passes', () async {
    await storage.write(true);
    await lock.load();
    expect(lock.locked.value, isTrue);
    auth.pass = false;
    expect(await lock.unlock('r'), isFalse);
    expect(lock.locked.value, isTrue);
    auth.pass = true;
    expect(await lock.unlock('r'), isTrue);
    expect(lock.locked.value, isFalse);
  });

  test('lock now works only when the lock is on', () async {
    lock.lockNow();
    expect(lock.locked.value, isFalse);
    await lock.turnOn('r');
    lock.lockNow();
    expect(lock.locked.value, isTrue);
  });

  test('a short trip away does not lock; a longer one does', () async {
    await lock.turnOn('r');
    lock.wentToBackground();
    now = now.add(const Duration(seconds: 20));
    lock.cameBack();
    expect(lock.locked.value, isFalse);

    lock.wentToBackground();
    now = now.add(const Duration(minutes: 2));
    lock.cameBack();
    expect(lock.locked.value, isTrue);
  });

  test('turning off asks first and unlocks', () async {
    await lock.turnOn('r');
    lock.lockNow();
    auth.pass = false;
    expect(await lock.turnOff('r'), LockChange.notConfirmed);
    expect(lock.enabled.value, isTrue);
    auth.pass = true;
    expect(await lock.turnOff('r'), LockChange.done);
    expect(lock.enabled.value, isFalse);
    expect(lock.locked.value, isFalse);
  });
}

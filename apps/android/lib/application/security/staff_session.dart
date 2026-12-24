import 'package:flutter/foundation.dart';

import '../../domain/models/staff_access.dart';
import '../../domain/workspace/workspace_profile.dart';

/// Who is using the phone right now: the owner (no one signed in) or one
/// staff member. Kept across restarts, so closing the app never hands the
/// owner's view to a staff member.
class StaffSession {
  StaffSession({
    required Future<String?> Function(String) read,
    required Future<void> Function(String, String) write,
    DateTime Function()? clock,
  })  : _read = read,
        _write = write,
        _clock = clock ?? DateTime.now;

  static const activeKey = 'active_staff';
  static const maxTries = 5;
  static const waitAfterTries = Duration(seconds: 30);

  final Future<String?> Function(String) _read;
  final Future<void> Function(String, String) _write;
  final DateTime Function() _clock;

  /// The staff member using the phone, or null for the owner.
  final ValueNotifier<StaffAccess?> current = ValueNotifier(null);
  StaffAccessBook _book = const StaffAccessBook();
  int _wrong = 0;
  DateTime? _waitUntil;

  StaffAccessBook get book => _book;
  bool get isOwner => current.value == null;

  /// Owners edit saved records; staff only add new ones.
  bool get canEdit => isOwner;
  bool get canSeeTotals => isOwner || current.value!.seeTotals;
  bool get canRefund => isOwner || current.value!.refunds;
  bool get canOpenSettings => isOwner;
  bool get canSeeReports => isOwner;

  bool allows(WorkspaceModule module) =>
      isOwner || (module != WorkspaceModule.staff && current.value!.modules.contains(module));

  /// The workspace as this person may use it.
  WorkspaceProfile limit(WorkspaceProfile workspace) => isOwner
      ? workspace
      : WorkspaceProfile(
          family: workspace.family,
          modules: [for (final m in workspace.modules) if (allows(m)) m],
          personKind: workspace.personKind,
        );

  Future<void> load() async {
    _book = StaffAccessBook.decode(await _read(StaffAccessBook.storageKey));
    final id = await _read(activeKey);
    final access = id == null || id.isEmpty ? null : _book.of(id);
    current.value = access != null && access.active ? access : null;
  }

  Future<void> saveBook(StaffAccessBook book) async {
    _book = book;
    await _write(StaffAccessBook.storageKey, book.encode());
    final now = current.value;
    if (now != null) {
      final fresh = book.of(now.staffId);
      current.value = fresh != null && fresh.active ? fresh : null;
      if (current.value == null) await _write(activeKey, '');
    }
  }

  /// Seconds left before another try, or zero.
  int get waitSeconds {
    final until = _waitUntil;
    if (until == null) return 0;
    final left = until.difference(_clock()).inSeconds;
    return left > 0 ? left : 0;
  }

  bool _tooMany() => waitSeconds > 0;

  void _failed() {
    _wrong++;
    if (_wrong >= maxTries) {
      _wrong = 0;
      _waitUntil = _clock().add(waitAfterTries);
    }
  }

  /// A staff member starts using the phone. False on a wrong PIN or a wait.
  Future<bool> signIn(String staffId, String pin) async {
    if (_tooMany()) return false;
    final access = _book.of(staffId);
    if (access == null || !access.active || !access.checks(pin)) {
      _failed();
      return false;
    }
    _wrong = 0;
    current.value = access;
    await _write(activeKey, staffId);
    return true;
  }

  /// Back to the owner's view; needs the owner's PIN.
  Future<bool> backToOwner(String pin) async {
    if (_tooMany()) return false;
    if (!_book.ownerChecks(pin)) {
      _failed();
      return false;
    }
    _wrong = 0;
    current.value = null;
    await _write(activeKey, '');
    return true;
  }
}

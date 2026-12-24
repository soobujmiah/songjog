import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/doctors.dart';

void main() {
  const karim = Doctor(id: 'k', name: 'Dr Karim', specialty: 'Medicine', days: {DateTime.saturday, DateTime.monday}, feeMinor: 50000);
  const rina = Doctor(id: 'r', name: 'Dr Rina');

  test('a doctor sits only on their days; no days means every day', () {
    expect(karim.sitsOn(DateTime(2026, 12, 26)), isTrue); // Saturday
    expect(karim.sitsOn(DateTime(2026, 12, 27)), isFalse); // Sunday
    expect(rina.sitsOn(DateTime(2026, 12, 27)), isTrue);
  });

  test('serial numbers count in time order, separately for each doctor', () {
    final book = const DoctorBook(doctors: [karim, rina]).assign('a1', 'k').assign('a2', 'r').assign('a3', 'k');
    final serials = dailySerials([
      ('a3', DateTime(2026, 12, 26, 11)),
      ('a1', DateTime(2026, 12, 26, 10)),
      ('a2', DateTime(2026, 12, 26, 9)),
      ('a4', DateTime(2026, 12, 26, 12)),
    ], book);
    expect(serials, {'a2': 1, 'a1': 1, 'a3': 2, 'a4': 1});
  });

  test('removing a doctor clears their appointments, and the book survives saving', () {
    final book = const DoctorBook(doctors: [karim, rina]).assign('a1', 'k');
    final back = DoctorBook.decode(book.encode());
    expect(back.forAppointment('a1')!.feeMinor, 50000);
    expect(back.byId('k')!.days, {DateTime.saturday, DateTime.monday});
    expect(back.remove('k').forAppointment('a1'), isNull);
    expect(DoctorBook.decode('junk').doctors, isEmpty);
  });
}

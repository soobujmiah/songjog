import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/institution_records.dart';

void main() {
  test('splits the course fee exactly, remainder on the last installment', () {
    const program = Program(
      id: 'p',
      name: 'Diploma',
      durationMonths: 12,
      courseFeeMinor: 1000001,
      installments: 3,
      admissionFeeMinor: 20000,
    );
    final schedule = feeSchedule(program, DateTime(2026, 1, 31));
    expect(schedule.map((i) => i.number), [0, 1, 2, 3]);
    expect(schedule.fold<int>(0, (s, i) => s + i.amountMinor), program.totalFeeMinor);
    expect(schedule.map((i) => i.amountMinor), [20000, 333333, 333333, 333335]);
    // Every four months, clamped to the month's last day.
    expect(schedule.map((i) => i.dueAt), [
      DateTime(2026, 1, 31),
      DateTime(2026, 1, 31),
      DateTime(2026, 5, 31),
      DateTime(2026, 9, 30),
    ]);
  });

  test('a free program with no admission fee has no installments', () {
    const program = Program(id: 'f', name: 'Free', durationMonths: 3, courseFeeMinor: 0, installments: 3);
    expect(feeSchedule(program, DateTime(2026, 2, 1)), isEmpty);
  });

  test('installments crossing a year roll into the next year', () {
    const program = Program(id: 'y', name: 'Y', durationMonths: 4, courseFeeMinor: 400, installments: 4);
    final dates = feeSchedule(program, DateTime(2026, 11, 10)).map((i) => i.dueAt).toList();
    expect(dates, [DateTime(2026, 11, 10), DateTime(2026, 12, 10), DateTime(2027, 1, 10), DateTime(2027, 2, 10)]);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/member_pass.dart';

MemberPass pass({DateTime? issued, int paid = 50000}) => MemberPass(
      orgId: 'org1',
      orgName: 'আলোর পাঠশালা',
      orgType: 'school',
      personId: 'rima',
      personName: 'রিমা',
      groupName: 'ষষ্ঠ শ্রেণি',
      issuedAt: issued ?? DateTime(2026, 12, 20),
      charges: [
        PassMoney(purpose: 'ভর্তি ফি', amountMinor: 200000, at: DateTime(2026, 1, 2)),
        PassMoney(purpose: 'জানুয়ারির বেতন', amountMinor: 120000, at: DateTime(2026, 12, 1), dueAt: DateTime(2027, 1, 10)),
      ],
      payments: [PassMoney(purpose: 'ভর্তি ফি', amountMinor: paid, at: DateTime(2026, 1, 2), method: 'cash', receiptNo: 'c1')],
      results: [
        PassResult(exam: 'অর্ধবার্ষিক', heldOn: DateTime(2026, 6, 1), subjects: const [('গণিত', 78, 100, 'A'), ('ইংরেজি', null, 100, 'F')]),
      ],
      routine: const [PassPeriod(weekday: 6, startMinute: 600, endMinute: 645, subject: 'গণিত')],
      notices: [PassNotice(title: 'বিজয় দিবস', body: '', at: DateTime(2026, 12, 10), offFrom: DateTime(2026, 12, 16), offTo: DateTime(2026, 12, 16))],
    );

void main() {
  test('a pass survives the file round trip', () {
    final back = MemberPass.decode(pass().encode())!;
    expect(back.orgName, 'আলোর পাঠশালা');
    expect(back.payments.single.receiptNo, 'c1');
    expect(back.results.single.subjects[1].$2, isNull);
    expect(back.routine.single.subject, 'গণিত');
    expect(back.notices.single.offTo, DateTime(2026, 12, 16));
  });

  test('a fee not yet due is left out of what is owed', () {
    expect(pass().dueMinor(DateTime(2026, 12, 23)), 150000);
    expect(pass().dueMinor(DateTime(2027, 1, 11)), 270000);
  });

  test('other files are turned away and an older copy never replaces a newer one', () {
    expect(MemberPass.decode('{"format":"something-else"}'), isNull);
    expect(MemberPass.decode('not json'), isNull);
    final book = const MemberPassBook().add(pass(issued: DateTime(2026, 12, 20), paid: 50000));
    final older = book.add(pass(issued: DateTime(2026, 12, 1), paid: 1));
    expect(older.passes.single.paidMinor, 50000);
    final newer = book.add(pass(issued: DateTime(2026, 12, 22), paid: 70000));
    expect(newer.passes.single.paidMinor, 70000);
    expect(MemberPassBook.decode(newer.encode()).passes.length, 1);
    expect(newer.remove('org1/rima').passes, isEmpty);
  });
}

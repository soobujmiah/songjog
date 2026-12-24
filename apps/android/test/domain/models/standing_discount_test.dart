import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/standing_discount.dart';

void main() {
  test('a discount never takes off more than the fee', () {
    expect(const StandingDiscount(label: 'Merit', percent: 50).off(120000), 60000);
    expect(const StandingDiscount(label: 'Sibling', amountMinor: 20000).off(120000), 20000);
    expect(const StandingDiscount(label: 'Full', amountMinor: 500000).off(120000), 120000);
    expect(const StandingDiscount(label: 'Merit', percent: 50).off(0), 0);
  });

  test('the book survives saving and turns damaged lines away', () {
    final book = const DiscountBook().set('rima', const StandingDiscount(label: 'Merit', percent: 25));
    final back = DiscountBook.decode(book.encode());
    expect(back.of('rima')!.percent, 25);
    expect(back.set('rima', null).of('rima'), isNull);
    expect(DiscountBook.decode('{"x": {"label": "", "percent": 10}, "y": {"label": "A", "percent": 300}}').byPerson, isEmpty);
    expect(DiscountBook.decode('nope').byPerson, isEmpty);
  });
}

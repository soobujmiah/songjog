import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/services/amount_in_words.dart';

void main() {
  test('Bangla words follow crore, lakh, thousand and hundred', () {
    expect(numberInWords(0, bangla: true), 'শূন্য');
    expect(numberInWords(99, bangla: true), 'নিরানব্বই');
    expect(numberInWords(1250, bangla: true), 'এক হাজার দুই শত পঞ্চাশ');
    expect(numberInWords(150000, bangla: true), 'এক লক্ষ পঞ্চাশ হাজার');
    expect(numberInWords(123456789, bangla: true), 'বারো কোটি চৌত্রিশ লক্ষ ছাপ্পান্ন হাজার সাত শত ঊননব্বই');
  });

  test('English words use the same grouping', () {
    expect(numberInWords(1250, bangla: false), 'one thousand two hundred fifty');
    expect(numberInWords(2500075, bangla: false), 'twenty-five lakh seventy-five');
  });

  test('receipt amounts add taka, poisha and only', () {
    expect(takaInWords(125000, bangla: true), 'এক হাজার দুই শত পঞ্চাশ টাকা মাত্র');
    expect(takaInWords(1050, bangla: true), 'দশ টাকা পঞ্চাশ পয়সা মাত্র');
    expect(takaInWords(125000, bangla: false), 'One thousand two hundred fifty taka only');
    expect(takaInWords(1005, bangla: false), 'Ten taka and five poisha only');
  });
}

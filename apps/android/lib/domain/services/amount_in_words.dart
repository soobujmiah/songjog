/// Money written out in words, as Bangladeshi receipts carry it under
/// the figure ("কথায়"). Uses crore, lakh, thousand and hundred.
library;

const _bangla = [
  'শূন্য',
  'এক',
  'দুই',
  'তিন',
  'চার',
  'পাঁচ',
  'ছয়',
  'সাত',
  'আট',
  'নয়',
  'দশ',
  'এগারো',
  'বারো',
  'তেরো',
  'চৌদ্দ',
  'পনেরো',
  'ষোলো',
  'সতেরো',
  'আঠারো',
  'উনিশ',
  'বিশ',
  'একুশ',
  'বাইশ',
  'তেইশ',
  'চব্বিশ',
  'পঁচিশ',
  'ছাব্বিশ',
  'সাতাশ',
  'আটাশ',
  'ঊনত্রিশ',
  'ত্রিশ',
  'একত্রিশ',
  'বত্রিশ',
  'তেত্রিশ',
  'চৌত্রিশ',
  'পঁয়ত্রিশ',
  'ছত্রিশ',
  'সাঁইত্রিশ',
  'আটত্রিশ',
  'ঊনচল্লিশ',
  'চল্লিশ',
  'একচল্লিশ',
  'বিয়াল্লিশ',
  'তেতাল্লিশ',
  'চুয়াল্লিশ',
  'পঁয়তাল্লিশ',
  'ছেচল্লিশ',
  'সাতচল্লিশ',
  'আটচল্লিশ',
  'ঊনপঞ্চাশ',
  'পঞ্চাশ',
  'একান্ন',
  'বায়ান্ন',
  'তিপ্পান্ন',
  'চুয়ান্ন',
  'পঞ্চান্ন',
  'ছাপ্পান্ন',
  'সাতান্ন',
  'আটান্ন',
  'ঊনষাট',
  'ষাট',
  'একষট্টি',
  'বাষট্টি',
  'তেষট্টি',
  'চৌষট্টি',
  'পঁয়ষট্টি',
  'ছেষট্টি',
  'সাতষট্টি',
  'আটষট্টি',
  'ঊনসত্তর',
  'সত্তর',
  'একাত্তর',
  'বাহাত্তর',
  'তিয়াত্তর',
  'চুয়াত্তর',
  'পঁচাত্তর',
  'ছিয়াত্তর',
  'সাতাত্তর',
  'আটাত্তর',
  'ঊনআশি',
  'আশি',
  'একাশি',
  'বিরাশি',
  'তিরাশি',
  'চুরাশি',
  'পঁচাশি',
  'ছিয়াশি',
  'সাতাশি',
  'আটাশি',
  'ঊননব্বই',
  'নব্বই',
  'একানব্বই',
  'বিরানব্বই',
  'তিরানব্বই',
  'চুরানব্বই',
  'পঁচানব্বই',
  'ছিয়ানব্বই',
  'সাতানব্বই',
  'আটানব্বই',
  'নিরানব্বই',
];

const _englishOnes = [
  'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten',
  'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen',
];
const _englishTens = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety'];

String _english99(int n) {
  if (n < 20) return _englishOnes[n];
  final tens = _englishTens[n ~/ 10];
  return n % 10 == 0 ? tens : '$tens-${_englishOnes[n % 10]}';
}

/// [n] (0 or more) in words, Bangla when [bangla], else English.
String numberInWords(int n, {required bool bangla}) {
  if (n < 0) throw ArgumentError.value(n, 'n', 'must not be negative');
  String small(int v) => bangla ? _bangla[v] : _english99(v);
  if (n < 100) return small(n);
  final parts = <String>[];
  final crore = n ~/ 10000000;
  var rest = n % 10000000;
  if (crore > 0) parts.add('${numberInWords(crore, bangla: bangla)} ${bangla ? 'কোটি' : 'crore'}');
  final lakh = rest ~/ 100000;
  rest %= 100000;
  if (lakh > 0) parts.add('${small(lakh)} ${bangla ? 'লক্ষ' : 'lakh'}');
  final thousand = rest ~/ 1000;
  rest %= 1000;
  if (thousand > 0) parts.add('${small(thousand)} ${bangla ? 'হাজার' : 'thousand'}');
  final hundred = rest ~/ 100;
  rest %= 100;
  if (hundred > 0) parts.add('${small(hundred)} ${bangla ? 'শত' : 'hundred'}');
  if (rest > 0) parts.add(small(rest));
  return parts.join(' ');
}

/// An amount in poisha written out for a receipt, for example
/// "এক হাজার দুই শত পঞ্চাশ টাকা মাত্র" or
/// "One thousand two hundred fifty taka only".
String takaInWords(int minor, {required bool bangla}) {
  final negative = minor < 0;
  final abs = minor.abs();
  final taka = abs ~/ 100;
  final poisha = abs % 100;
  final buffer = StringBuffer();
  if (negative) buffer.write(bangla ? 'ঋণাত্মক ' : 'minus ');
  buffer.write('${numberInWords(taka, bangla: bangla)} ${bangla ? 'টাকা' : 'taka'}');
  if (poisha > 0) {
    buffer.write(bangla ? ' ${numberInWords(poisha, bangla: true)} পয়সা' : ' and ${numberInWords(poisha, bangla: false)} poisha');
  }
  buffer.write(bangla ? ' মাত্র' : ' only');
  final text = buffer.toString();
  return bangla ? text : '${text[0].toUpperCase()}${text.substring(1)}';
}

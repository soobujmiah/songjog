import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/fee_heads.dart';
import 'package:songjog/domain/workspace/workspace_profile.dart';

void main() {
  test('dues by head subtract money taken under the same head', () {
    final dues = duesByHead(
      [('ভর্তি ফি', 200000), ('মাসিক বেতন', 150000), ('মাসিক বেতন', 150000)],
      [('মাসিক বেতন', 150000), ('পরীক্ষার ফি', 50000)],
    );
    expect(dues, {'ভর্তি ফি': 200000, 'মাসিক বেতন': 150000});
  });

  test('every kind has standard heads, and a saved list wins', () {
    for (final kind in PersonKind.values) {
      expect(defaultFeeHeadKeys[kind], isNotEmpty);
    }
    expect(defaultFeeHeadKeys[PersonKind.student], containsAll(['head_admission', 'head_exam', 'head_session']));
    expect(FeeHeads.decode(FeeHeads.encode(['ভর্তি ফি', 'পরীক্ষার ফি'])), ['ভর্তি ফি', 'পরীক্ষার ফি']);
    expect(FeeHeads.decode(''), isNull);
  });
}

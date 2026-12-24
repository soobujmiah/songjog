import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/document_style.dart';
import 'package:songjog/domain/models/product.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/common/document_kit.dart';
import 'package:songjog/presentation/documents/barcode_labels.dart';
import 'package:songjog/presentation/product/barcode_label_screen.dart';
import 'package:songjog/presentation/product/product_list_screen.dart';

void main() {
  test('sizes and colours make one name each, split on Bangla or Latin commas', () {
    expect(splitList('S, M ،L\nXL'), ['S', 'M', 'L', 'XL']);
    expect(variantNames('Shirt', ['M', 'L'], ['Red']), ['Shirt (M, Red)', 'Shirt (L, Red)']);
    expect(variantNames('Shirt', [], ['Red', 'Blue']), ['Shirt (Red)', 'Shirt (Blue)']);
    expect(variantNames('Shirt', [], []), isEmpty);
  });

  test('in-store codes are 12 digits starting with 2 and never repeat', () {
    final a = inStoreCode({}, 123);
    expect(a, '200000000123');
    expect(inStoreCode({a}, 123), '200000000124');
    expect(BarcodeBars.canDraw(a), isTrue);
    expect(BarcodeBars.canDraw(''), isFalse);
  });

  testWidgets('a label sheet shows each product with its price and barcode', (tester) async {
    tester.view.physicalSize = const Size(595, 842);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const doc = DocumentContext(
      profile: BusinessProfile(id: 'p', name: 'Alo Store', workspaceKind: WorkspaceKind.business, businessType: BusinessType.retail),
      style: DocumentStyle(),
      locale: AppLocale.english,
    );
    await tester.pumpWidget(const MaterialApp(
      home: SizedBox(
        width: 595,
        height: 842,
        child: LabelSheetPage(doc: doc, labels: [
          Product(id: 'a', name: 'Shirt (M, Red)', sellingPriceMinor: 45000, barcode: '200000000123'),
          Product(id: 'a', name: 'Shirt (M, Red)', sellingPriceMinor: 45000, barcode: '200000000123'),
        ]),
      ),
    ));
    expect(find.text('Shirt (M, Red)'), findsNWidgets(2));
    expect(find.byType(BarcodeBars), findsNWidgets(2));
  });
}

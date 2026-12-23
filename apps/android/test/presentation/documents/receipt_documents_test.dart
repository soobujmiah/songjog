import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/document_style.dart';
import 'package:songjog/domain/models/institution_records.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/common/document_kit.dart';
import 'package:songjog/presentation/common/document_output.dart';
import 'package:songjog/presentation/common/ui_kit.dart';
import 'package:songjog/presentation/documents/receipt_documents.dart';

// A 1x1 white PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

const _profile = BusinessProfile(
  id: 'p1',
  name: 'আলোর পাঠশালা',
  workspaceKind: WorkspaceKind.institution,
  businessType: BusinessType.school,
  phone: '01711000000',
  address: 'মিরপুর, ঢাকা',
);

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  Future<void> show(WidgetTester tester, Widget page, Size size) async {
    tester.view.physicalSize = const Size(1600, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Material(color: Colors.white, child: SizedBox(width: size.width, height: size.height.isFinite ? size.height : null, child: page)),
        ),
      ),
    ));
  }

  testWidgets('a fee receipt names the payer, the purpose and the amount in words', (tester) async {
    const doc = DocumentContext(profile: _profile, style: DocumentStyle(signatoryTitle: 'হিসাবরক্ষক'), locale: locale);
    final collection = Collection(
      id: 'collection-000123',
      personId: 'rima',
      amountMinor: 150000,
      purpose: 'জানুয়ারির একাডেমিক ফি',
      method: CollectionMethod.mobileFinancialService,
      createdAt: DateTime(2026, 12, 23, 10, 30),
    );
    final person = Person(id: 'rima', name: 'রিমা আক্তার', createdAt: DateTime(2026, 1, 1), identifier: '২১');
    await show(
      tester,
      MoneyReceiptPage(
        doc: doc,
        collection: collection,
        person: person,
        details: const [('শ্রেণি বা ব্যাচ', 'ষষ্ঠ শ্রেণি')],
        balanceAfterMinor: 50000,
      ),
      halfA4,
    );
    expect(find.text(t('money_receipt')), findsOneWidget);
    expect(find.text('আলোর পাঠশালা'), findsOneWidget);
    expect(find.textContaining('রিমা আক্তার'), findsOneWidget);
    expect(find.textContaining('ষষ্ঠ শ্রেণি'), findsOneWidget);
    expect(find.text('জানুয়ারির একাডেমিক ফি'), findsOneWidget);
    expect(find.text('${t('receipt_in_words')}: এক হাজার পাঁচ শত টাকা মাত্র'), findsOneWidget);
    expect(find.text('${t('receipt_still_due')}: ${formatMoney(50000, locale)}'), findsOneWidget);
    expect(find.text('হিসাবরক্ষক'), findsOneWidget);
    expect(find.textContaining(receiptNumberText(collection.id, locale)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a counter receipt fits an 80 mm roll with every line and the change', (tester) async {
    const doc = DocumentContext(profile: _profile, style: DocumentStyle(footer: 'আবার আসবেন'), locale: locale);
    final record = TransactionRecord(
      id: 'sale-abcdef12',
      type: TransactionType.sale,
      createdAt: DateTime(2026, 12, 23, 9),
      paymentStatus: PaymentStatus.paid,
      paymentMethod: PaymentMethod.cash,
      paidMinor: 16000,
      lines: const [
        TransactionLine(id: '1', description: 'চাল', quantity: 2, sellingPriceMinor: 6000),
        TransactionLine(id: '2', description: 'সাবান', quantity: 1, sellingPriceMinor: 4000),
      ],
    );
    await show(tester, SaleReceiptPage(doc: doc, record: record, changeMinor: 4000, customerName: 'করিম'), roll80);
    expect(find.text('চাল'), findsOneWidget);
    expect(find.text('সাবান'), findsOneWidget);
    expect(find.text('আবার আসবেন'), findsOneWidget);
    expect(find.text('${t('receipt_customer')}: করিম'), findsOneWidget);
    expect(find.text(t('returnable')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every template lays out an A4 receipt without overflow', (tester) async {
    for (final template in DocumentTemplate.values) {
      final doc = DocumentContext(
        profile: _profile,
        style: DocumentStyle(template: template, receiptPaper: ReceiptPaper.a4, logoPng: _png, tagline: 'স্লোগান'),
        locale: locale,
      );
      final record = TransactionRecord(
        id: 'sale-1',
        type: TransactionType.sale,
        createdAt: DateTime(2026, 12, 23),
        paidMinor: 5000,
        lines: const [TransactionLine(id: '1', description: 'খাতা', quantity: 5, sellingPriceMinor: 2000)],
      );
      await show(tester, SaleReceiptPage(doc: doc, record: record), a4Portrait);
      expect(find.text('খাতা'), findsOneWidget, reason: template.name);
      expect(find.text(t('due')), findsOneWidget, reason: template.name);
      expect(tester.takeException(), isNull, reason: template.name);
    }
  });

  testWidgets('each signature spot shows its chosen signer, or a blank line to sign by hand', (tester) async {
    final style = DocumentStyle(
      signatoryName: 'পুরোনো নাম',
      signers: [Signer(id: 's1', name: 'রহিম উদ্দিন', title: 'প্রধান শিক্ষক', png: _png)],
      slots: const {'head_signature': 's1', 'class_teacher_signature': signatureBlank},
    );
    final back = DocumentStyle.fromJson(jsonDecode(jsonEncode(style.toJson())) as Map<String, Object?>);
    expect(back.signers.single.png, isNotNull);
    expect(back.slots['class_teacher_signature'], signatureBlank);

    final doc = DocumentContext(profile: _profile, style: back, locale: locale);
    await show(
      tester,
      DocumentSignatures(doc, [t('class_teacher_signature'), t('head_signature')]),
      const Size(600, 120),
    );
    expect(find.text('রহিম উদ্দিন'), findsOneWidget);
    expect(find.text('প্রধান শিক্ষক'), findsOneWidget);
    expect(find.text(t('class_teacher_signature')), findsOneWidget);
    expect(find.text('পুরোনো নাম'), findsNothing);
    expect(find.byType(Image), findsOneWidget);
  });
}

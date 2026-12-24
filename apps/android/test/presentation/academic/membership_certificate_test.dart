import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/academic_records.dart';
import 'package:songjog/domain/models/institution_records.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/academic/certificate_screens.dart';

void main() {
  test('members are offered membership and appreciation certificates, students the school ones', () {
    expect(certificateKindsFor(true).first, CertificateKind.membership);
    expect(certificateKindsFor(true), contains(CertificateKind.appreciation));
    expect(certificateKindsFor(false), isNot(contains(CertificateKind.membership)));
  });

  test('a membership certificate names the member, the organization and the joining date', () {
    for (final locale in AppLocale.values) {
      final text = composeCertificate(
        locale: locale,
        kind: CertificateKind.membership,
        institution: 'Alo Society',
        person: Person(id: 'm1', name: 'Rahim', createdAt: DateTime(2024, 3, 5), identifier: '42'),
        serial: '2026/0001',
        issuedOn: DateTime(2026, 12, 24),
      );
      expect(text, contains('Rahim'));
      expect(text, contains('Alo Society'));
      expect(text, contains(AppText.get(locale, 'cert_title_membership')));
      expect(text, isNot(contains('{since}')));
    }
  });
}

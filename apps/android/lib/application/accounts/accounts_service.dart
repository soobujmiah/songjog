import '../../data/institution/institution_repository.dart';
import '../../data/organization/org_repository.dart';
import '../../domain/models/org_records.dart';
import '../../data/repositories/business_repository.dart';
import '../../domain/services/accounts_report.dart';

/// The one accounts engine every workspace uses: it reads the business
/// ledger and institution collections into the same entries, so a shop, a
/// school, a clinic and a pharmacy get their totals by the same rules.
class AccountsService {
  const AccountsService({required this.business, required this.institution, this.org});

  final BusinessRepository business;
  final InstitutionRepository institution;
  final OrgRepository? org;

  Future<List<LedgerEntry>> entries() async {
    final transactions = await business.getTransactions();
    final collections = await institution.getCollections();
    final orgRecords = org == null ? const <OrgRecord>[] : await org!.all(includeArchived: true);
    return [
      ...entriesFromTransactions(transactions),
      ...entriesFromCollections(collections),
      ...entriesFromOrgRecords(orgRecords),
    ];
  }

  Future<AccountsReport> report(PeriodRange range) async =>
      buildAccountsReport(await entries(), range);
}

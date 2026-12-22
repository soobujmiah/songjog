import '../../data/institution/institution_repository.dart';
import '../../data/repositories/business_repository.dart';
import '../../domain/services/accounts_report.dart';

/// The one accounts engine every workspace uses: it reads the business
/// ledger and institution collections into the same entries, so a shop, a
/// school, a clinic and a pharmacy get their totals by the same rules.
class AccountsService {
  const AccountsService({required this.business, required this.institution});

  final BusinessRepository business;
  final InstitutionRepository institution;

  Future<List<LedgerEntry>> entries() async {
    final transactions = await business.getTransactions();
    final collections = await institution.getCollections();
    return [
      ...entriesFromTransactions(transactions),
      ...entriesFromCollections(collections),
    ];
  }

  Future<AccountsReport> report(PeriodRange range) async =>
      buildAccountsReport(await entries(), range);
}

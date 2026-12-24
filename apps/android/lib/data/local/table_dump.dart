/// A store that can copy out every table it holds, so a backup covers all
/// of the owner's records (sales, products, stock, staff, school, clinic,
/// cash counts and anything added later) and not only the ledger.
abstract interface class TableDumpSource {
  /// The schema version the rows belong to.
  int get schemaVersion;

  /// Every user table and its rows, keyed by table name, in a stable order.
  Future<Map<String, List<Map<String, Object?>>>> dumpTables();
}

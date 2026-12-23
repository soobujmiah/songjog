import 'package:sqflite/sqflite.dart';

import '../../domain/models/loyalty.dart';

/// Customer points (schema v13). Append-only: the balance is the sum.
abstract interface class LoyaltyRepository {
  /// Adds an entry; an entry with an id already recorded is ignored.
  Future<void> add(LoyaltyEntry entry);
  Future<int> balance(String customerId);

  /// Newest first.
  Future<List<LoyaltyEntry>> entries(String customerId);
}

class InMemoryLoyaltyRepository implements LoyaltyRepository {
  final List<LoyaltyEntry> _entries = [];

  @override
  Future<void> add(LoyaltyEntry entry) async {
    if (_entries.any((e) => e.id == entry.id)) return;
    _entries.add(entry);
  }

  @override
  Future<int> balance(String customerId) async =>
      _entries.where((e) => e.customerId == customerId).fold<int>(0, (s, e) => s + e.points);

  @override
  Future<List<LoyaltyEntry>> entries(String customerId) async =>
      _entries.where((e) => e.customerId == customerId).toList()..sort((a, b) => b.at.compareTo(a.at));
}

class SqliteLoyaltyRepository implements LoyaltyRepository {
  SqliteLoyaltyRepository(this._db);

  final Database _db;

  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS shop_loyalty (
        id TEXT PRIMARY KEY,
        customer_id TEXT NOT NULL,
        points INTEGER NOT NULL,
        at TEXT NOT NULL,
        transaction_id TEXT,
        note TEXT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_loyalty_customer ON shop_loyalty(customer_id)');
  }

  @override
  Future<void> add(LoyaltyEntry entry) async {
    await _db.insert(
      'shop_loyalty',
      {
        'id': entry.id,
        'customer_id': entry.customerId,
        'points': entry.points,
        'at': entry.at.toIso8601String(),
        'transaction_id': entry.transactionId,
        'note': entry.note,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  @override
  Future<int> balance(String customerId) async {
    final rows = await _db.rawQuery('SELECT COALESCE(SUM(points), 0) AS total FROM shop_loyalty WHERE customer_id = ?', [customerId]);
    return (rows.single['total'] as int?) ?? 0;
  }

  @override
  Future<List<LoyaltyEntry>> entries(String customerId) async {
    final rows = await _db.query('shop_loyalty', where: 'customer_id = ?', whereArgs: [customerId], orderBy: 'at DESC');
    return [
      for (final r in rows)
        LoyaltyEntry(
          id: r['id']! as String,
          customerId: r['customer_id']! as String,
          points: r['points']! as int,
          at: DateTime.parse(r['at']! as String),
          transactionId: r['transaction_id'] as String?,
          note: r['note'] as String?,
        ),
    ];
  }
}

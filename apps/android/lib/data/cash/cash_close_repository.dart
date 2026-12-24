import 'package:sqflite/sqflite.dart';

import '../../domain/models/cash_close.dart';

/// End-of-day cash counts (schema v10). Append-only.
abstract interface class CashCloseRepository {
  Future<void> add(CashClose close);

  /// Every count, newest first.
  Future<List<CashClose>> all();
}

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
int _dayKey(DateTime t) => t.year * 10000 + t.month * 100 + t.day;
DateTime _fromDayKey(int key) => DateTime(key ~/ 10000, (key ~/ 100) % 100, key % 100);

int _newestFirst(CashClose a, CashClose b) {
  final byDay = b.day.compareTo(a.day);
  return byDay != 0 ? byDay : b.closedAt.compareTo(a.closedAt);
}

class InMemoryCashCloseRepository implements CashCloseRepository {
  final List<CashClose> _closes = [];

  @override
  Future<void> add(CashClose close) async => _closes.add(close);

  @override
  Future<List<CashClose>> all() async => [..._closes]..sort(_newestFirst);
}

class SqliteCashCloseRepository implements CashCloseRepository {
  SqliteCashCloseRepository(this._db);

  final Database _db;

  /// Cash close table (schema v10). Additive only.
  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS core_cash_close (
        id TEXT PRIMARY KEY,
        day_key INTEGER NOT NULL,
        opening_minor INTEGER NOT NULL,
        cash_in_minor INTEGER NOT NULL,
        cash_out_minor INTEGER NOT NULL,
        counted_minor INTEGER NOT NULL,
        closed_at TEXT NOT NULL,
        note TEXT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_cash_close_day ON core_cash_close(day_key)');
  }

  @override
  Future<void> add(CashClose close) async {
    await _db.insert('core_cash_close', {
      'id': close.id,
      'day_key': _dayKey(close.day),
      'opening_minor': close.openingMinor,
      'cash_in_minor': close.cashInMinor,
      'cash_out_minor': close.cashOutMinor,
      'counted_minor': close.countedMinor,
      'closed_at': close.closedAt.toIso8601String(),
      'note': close.note,
    });
  }

  @override
  Future<List<CashClose>> all() async {
    final rows = await _db.query('core_cash_close');
    return [
      for (final row in rows)
        CashClose(
          id: row['id']! as String,
          day: _fromDayKey(row['day_key']! as int),
          openingMinor: row['opening_minor']! as int,
          cashInMinor: row['cash_in_minor']! as int,
          cashOutMinor: row['cash_out_minor']! as int,
          countedMinor: row['counted_minor']! as int,
          closedAt: DateTime.parse(row['closed_at']! as String),
          note: row['note'] as String?,
        ),
    ]..sort(_newestFirst);
  }
}

/// Exposed for the service and tests: a count's calendar day.
DateTime cashDay(DateTime t) => _day(t);

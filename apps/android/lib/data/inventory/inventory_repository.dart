import 'package:sqflite/sqflite.dart';

/// Why a product's stock changed.
/// [returned] is stock a customer brought back.
enum InventoryMovementKind { received, sold, adjusted, damaged, returned }

class InventoryMovement {
  const InventoryMovement({
    required this.id,
    required this.productId,
    required this.quantity,
    required this.kind,
    required this.at,
    this.note,
    this.transactionId,
  });

  final String id;
  final String productId;

  /// Positive adds to stock, negative removes it. Fractions allow loose
  /// goods sold by weight.
  final double quantity;
  final InventoryMovementKind kind;
  final DateTime at;
  final String? note;

  /// The sale that took this stock, for [InventoryMovementKind.sold].
  final String? transactionId;
}

/// Product stock for shops (schema v7). Stock is the sum of append-only
/// movements. Only products that have ever received stock are tracked, so
/// a shop that does not count stock is never shown negative numbers.
abstract interface class InventoryRepository {
  Future<void> addMovement(InventoryMovement movement);

  /// Records what a sale took. Idempotent per sale and product: recording
  /// the same sale again changes nothing.
  Future<void> recordSale(String transactionId, Map<String, double> quantities, DateTime at);

  /// Product id → stock, for tracked products only.
  Future<Map<String, double>> getStock();
  Future<List<InventoryMovement>> getMovements(String productId);
}

String _saleMovementId(String transactionId, String productId) => 'sale:$transactionId:$productId';

class InMemoryInventoryRepository implements InventoryRepository {
  final List<InventoryMovement> _movements = [];

  @override
  Future<void> addMovement(InventoryMovement movement) async {
    if (_movements.any((m) => m.id == movement.id)) throw StateError('Movement ${movement.id} already recorded');
    _movements.add(movement);
  }

  @override
  Future<void> recordSale(String transactionId, Map<String, double> quantities, DateTime at) async {
    for (final entry in quantities.entries) {
      final id = _saleMovementId(transactionId, entry.key);
      if (_movements.any((m) => m.id == id)) continue;
      _movements.add(InventoryMovement(
        id: id,
        productId: entry.key,
        quantity: -entry.value,
        kind: InventoryMovementKind.sold,
        at: at,
        transactionId: transactionId,
      ));
    }
  }

  @override
  Future<Map<String, double>> getStock() async {
    final tracked = _movements.where((m) => m.kind == InventoryMovementKind.received).map((m) => m.productId).toSet();
    final stock = <String, double>{};
    for (final m in _movements) {
      if (!tracked.contains(m.productId)) continue;
      stock[m.productId] = (stock[m.productId] ?? 0) + m.quantity;
    }
    return stock;
  }

  @override
  Future<List<InventoryMovement>> getMovements(String productId) async =>
      _movements.where((m) => m.productId == productId).toList().reversed.toList();
}

class SqliteInventoryRepository implements InventoryRepository {
  SqliteInventoryRepository(this._db);

  final Database _db;

  static Map<String, Object?> _row(InventoryMovement m) => {
        'id': m.id,
        'product_id': m.productId,
        'quantity': m.quantity,
        'kind': m.kind.name,
        'at': m.at.millisecondsSinceEpoch,
        'note': m.note,
        'transaction_id': m.transactionId,
      };

  @override
  Future<void> addMovement(InventoryMovement movement) => _db.insert('shop_stock_movements', _row(movement));

  @override
  Future<void> recordSale(String transactionId, Map<String, double> quantities, DateTime at) =>
      _db.transaction((txn) async {
        for (final entry in quantities.entries) {
          await txn.insert(
            'shop_stock_movements',
            _row(InventoryMovement(
              id: _saleMovementId(transactionId, entry.key),
              productId: entry.key,
              quantity: -entry.value,
              kind: InventoryMovementKind.sold,
              at: at,
              transactionId: transactionId,
            )),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      });

  @override
  Future<Map<String, double>> getStock() async {
    final rows = await _db.rawQuery('''
      SELECT product_id, SUM(quantity) AS total FROM shop_stock_movements
      WHERE product_id IN (SELECT product_id FROM shop_stock_movements WHERE kind = 'received')
      GROUP BY product_id
    ''');
    return {for (final r in rows) r['product_id']! as String: (r['total']! as num).toDouble()};
  }

  @override
  Future<List<InventoryMovement>> getMovements(String productId) async {
    final rows = await _db.query(
      'shop_stock_movements',
      where: 'product_id = ?',
      whereArgs: [productId],
      orderBy: 'at DESC, rowid DESC',
    );
    return [
      for (final r in rows)
        InventoryMovement(
          id: r['id']! as String,
          productId: r['product_id']! as String,
          quantity: (r['quantity']! as num).toDouble(),
          kind: InventoryMovementKind.values.byName(r['kind']! as String),
          at: DateTime.fromMillisecondsSinceEpoch(r['at']! as int),
          note: r['note'] as String?,
          transactionId: r['transaction_id'] as String?,
        ),
    ];
  }
}

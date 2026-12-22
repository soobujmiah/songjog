import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/data/inventory/inventory_repository.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

InventoryMovement _received(String id, String product, double quantity) => InventoryMovement(
    id: id, productId: product, quantity: quantity, kind: InventoryMovementKind.received, at: DateTime(2026, 12, 1));

void _contract(String label, Future<(InventoryRepository, Future<void> Function())> Function() create) {
  group(label, () {
    late InventoryRepository repo;
    late Future<void> Function() dispose;

    setUp(() async {
      final created = await create();
      repo = created.$1;
      dispose = created.$2;
    });

    tearDown(() => dispose());

    test('only products that received stock are counted', () async {
      await repo.addMovement(_received('r1', 'rice', 50));
      await repo.recordSale('t1', {'rice': 2.5, 'soap': 1}, DateTime(2026, 12, 2));
      expect(await repo.getStock(), {'rice': 47.5});
      expect((await repo.getMovements('soap')).single.kind, InventoryMovementKind.sold);
    });

    test('recording the same sale twice takes stock once', () async {
      await repo.addMovement(_received('r1', 'rice', 10));
      await repo.recordSale('t1', {'rice': 3}, DateTime(2026, 12, 2));
      await repo.recordSale('t1', {'rice': 3}, DateTime(2026, 12, 2));
      expect((await repo.getStock())['rice'], 7);
    });

    test('corrections and damage are movements, history is newest first', () async {
      await repo.addMovement(_received('r1', 'oil', 12));
      await repo.addMovement(InventoryMovement(
          id: 'd1', productId: 'oil', quantity: -2, kind: InventoryMovementKind.damaged, at: DateTime(2026, 12, 5), note: 'leak'));
      expect((await repo.getStock())['oil'], 10);
      final history = await repo.getMovements('oil');
      expect(history.map((m) => m.id), ['d1', 'r1']);
      expect(history.first.note, 'leak');
      await expectLater(repo.addMovement(_received('r1', 'oil', 1)), throwsA(anything));
    });
  });
}

void main() {
  sqfliteFfiInit();

  _contract('in-memory', () async => (InMemoryInventoryRepository(), () async {}));

  _contract('sqlite', () async {
    final dir = await Directory.systemTemp.createTemp('songjog_inv_');
    final store = await SqliteStore.open(databasePath: '${dir.path}/songjog.db', factory: databaseFactoryFfiNoIsolate);
    return (
      SqliteInventoryRepository(store.database),
      () async {
        await store.close();
        await dir.delete(recursive: true);
      },
    );
  });
}

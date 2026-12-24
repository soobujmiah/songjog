import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/data/institution/clinical_repository.dart';
import 'package:songjog/data/institution/institution_repository.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:songjog/domain/models/clinical_records.dart';
import 'package:songjog/domain/models/institution_records.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _napa = Medicine(id: 'napa', name: 'Napa', strength: '500 mg', form: MedicineForm.tablet, unitPriceMinor: 120, reorderLevel: 10);
const _seclo = Medicine(id: 'seclo', name: 'Seclo', strength: '20 mg', form: MedicineForm.capsule, unitPriceMinor: 700);

StockMovement _in(String id, String medicineId, int quantity) =>
    StockMovement(id: id, medicineId: medicineId, quantity: quantity, kind: StockMovementKind.received, at: DateTime(2026, 12, 1));

Prescription _rx(String id) => Prescription(
      id: id,
      personId: 'patient',
      issuedAt: DateTime(2026, 12, 2),
      doctor: 'Dr. Rahman',
      items: const [
        PrescriptionItem(medicineName: 'Napa 500 mg', medicineId: 'napa', dose: '1+1+1', days: 3),
        PrescriptionItem(medicineName: 'Seclo 20 mg', medicineId: 'seclo', dose: '1+0+1', days: 5),
        PrescriptionItem(medicineName: 'Saline', dose: 'as needed', days: 2),
      ],
    );

typedef _Created = (ClinicalRepository, InstitutionRepository, Future<void> Function());

void _contract(String label, Future<_Created> Function() create) {
  group(label, () {
    late ClinicalRepository repo;
    late InstitutionRepository institution;
    late Future<void> Function() dispose;
    var ids = 0;

    setUp(() async {
      final created = await create();
      repo = created.$1;
      institution = created.$2;
      dispose = created.$3;
      await repo.saveMedicine(_napa);
      await repo.saveMedicine(_seclo);
    });

    tearDown(() => dispose());

    test('stock is the sum of movements; corrections never overwrite', () async {
      await repo.addStockMovement(_in('m1', 'napa', 100));
      await repo.addStockMovement(StockMovement(
          id: 'm2', medicineId: 'napa', quantity: -5, kind: StockMovementKind.expired, at: DateTime(2026, 12, 3)));
      expect((await repo.getStock())['napa'], 95);
      expect((await repo.getMovements('napa')).length, 2);
      await expectLater(repo.addStockMovement(_in('m1', 'napa', 1)), throwsA(anything));
      expect((await repo.getMedicines()).map((m) => m.id), ['napa', 'seclo']);
    });

    test('dispensing takes stock, bills the patient and locks the prescription', () async {
      await repo.addStockMovement(_in('m1', 'napa', 20));
      await repo.addStockMovement(_in('m2', 'seclo', 20));
      await repo.savePrescription(_rx('rx1'));
      final lines = [
        const DispenseLine(medicine: _napa, quantity: 9),
        const DispenseLine(medicine: _seclo, quantity: 10),
      ];
      await repo.dispense(
        prescriptionId: 'rx1',
        lines: lines,
        at: DateTime(2026, 12, 2, 11),
        movementId: (_) => 'mv${ids++}',
        charge: Charge(id: 'chg1', personId: 'patient', amountMinor: 8080, purpose: 'Medicines', createdAt: DateTime(2026, 12, 2)),
      );

      expect(await repo.getStock(), {'napa': 11, 'seclo': 10});
      expect((await repo.getPrescription('rx1'))!.isDispensed, isTrue);
      final ledger = await institution.getLedger('patient');
      expect(ledger.charges.single.amountMinor, 8080);
      await expectLater(repo.savePrescription(_rx('rx1')), throwsStateError);
      await expectLater(
        repo.dispense(prescriptionId: 'rx1', lines: lines, at: DateTime(2026, 12, 3), movementId: (_) => 'mv${ids++}'),
        throwsStateError,
      );
    });

    test('short stock changes nothing at all', () async {
      await repo.addStockMovement(_in('m1', 'napa', 20));
      await repo.addStockMovement(_in('m2', 'seclo', 3));
      await repo.savePrescription(_rx('rx2'));
      await expectLater(
        repo.dispense(
          prescriptionId: 'rx2',
          lines: const [DispenseLine(medicine: _napa, quantity: 9), DispenseLine(medicine: _seclo, quantity: 10)],
          at: DateTime(2026, 12, 2),
          movementId: (_) => 'mv${ids++}',
          charge: Charge(id: 'chg2', personId: 'patient', amountMinor: 1, purpose: 'x', createdAt: DateTime(2026, 12, 2)),
        ),
        throwsA(isA<InsufficientStockException>()
            .having((e) => e.medicineId, 'medicine', 'seclo')
            .having((e) => e.available, 'available', 3)),
      );
      expect(await repo.getStock(), {'napa': 20, 'seclo': 3});
      expect((await repo.getPrescription('rx2'))!.isDispensed, isFalse);
      expect((await institution.getLedger('patient')).charges, isEmpty);
    });

    test('prescriptions keep their items and are listed newest first', () async {
      await repo.savePrescription(_rx('old'));
      await repo.savePrescription(Prescription(
        id: 'new',
        personId: 'other',
        issuedAt: DateTime(2026, 12, 9),
        items: const [PrescriptionItem(medicineName: 'ORS', dose: '1+1+1', days: 2, instruction: 'after meals')],
        followUpOn: DateTime(2026, 12, 16),
      ));
      expect((await repo.getPrescriptions()).map((p) => p.id), ['new', 'old']);
      expect((await repo.getPrescriptions(personId: 'patient')).single.items.length, 3);
      final loaded = await repo.getPrescription('new');
      expect(loaded!.items.single.instruction, 'after meals');
      expect(loaded.followUpOn, DateTime(2026, 12, 16));
    });
  });
}

void main() {
  sqfliteFfiInit();

  _contract('in-memory', () async {
    final institution = InMemoryInstitutionRepository();
    return (InMemoryClinicalRepository(institution: institution), institution, () async {});
  });

  _contract('sqlite', () async {
    final dir = await Directory.systemTemp.createTemp('songjog_clinic_');
    final store = await SqliteStore.open(databasePath: '${dir.path}/songjog.db', factory: databaseFactoryFfiNoIsolate);
    return (
      SqliteClinicalRepository(store.database),
      SqliteInstitutionRepository(store.database),
      () async {
        await store.close();
        await dir.delete(recursive: true);
      },
    );
  });

  test('course quantity follows the usual dose notation', () {
    expect(const PrescriptionItem(medicineName: 'a', dose: '1+0+1', days: 5).courseQuantity, 10);
    expect(const PrescriptionItem(medicineName: 'a', dose: '1+1+1', days: 7).courseQuantity, 21);
    expect(const PrescriptionItem(medicineName: 'a', dose: '½+0+½', days: 3).courseQuantity, 3);
    expect(const PrescriptionItem(medicineName: 'a', dose: '0+0+1', days: 30).courseQuantity, 30);
    expect(const PrescriptionItem(medicineName: 'a', dose: 'as needed', days: 3).courseQuantity, isNull);
    expect(const PrescriptionItem(medicineName: 'a', dose: '1+0+1', days: 5, quantity: 12).courseQuantity, 12);
  });
}

import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../domain/models/clinical_records.dart';
import '../../domain/models/institution_records.dart';
import 'institution_repository.dart';

/// Local persistence for prescriptions and the medicine store (schema v6).
///
/// Stock movements are append-only. Dispensing a prescription records the
/// stock going out, bills the patient and marks the prescription dispensed
/// in one step, so the three can never disagree.
abstract interface class ClinicalRepository {
  Future<void> saveMedicine(Medicine medicine);

  /// Sorted by name; inactive medicines only when asked.
  Future<List<Medicine>> getMedicines({bool includeInactive = false});

  Future<void> addStockMovement(StockMovement movement);

  /// Medicine id → units in stock.
  Future<Map<String, int>> getStock();
  Future<List<StockMovement>> getMovements(String medicineId);

  /// Saves a prescription that has not been dispensed. A dispensed
  /// prescription is part of the record and cannot be changed.
  Future<void> savePrescription(Prescription prescription);

  /// Newest first, for one patient or all.
  Future<List<Prescription>> getPrescriptions({String? personId});
  Future<Prescription?> getPrescription(String id);

  /// Hands over [lines] for [prescriptionId] and bills the patient with
  /// [charge] (null when nothing is billed). Throws
  /// [InsufficientStockException] and changes nothing when stock is short,
  /// and [StateError] when the prescription was already dispensed.
  Future<void> dispense({
    required String prescriptionId,
    required List<DispenseLine> lines,
    required DateTime at,
    required String Function(DispenseLine line) movementId,
    Charge? charge,
  });
}

int _byName(Medicine a, Medicine b) => a.label.toLowerCase().compareTo(b.label.toLowerCase());

class InMemoryClinicalRepository implements ClinicalRepository {
  InMemoryClinicalRepository({InstitutionRepository? institution})
      : _institution = institution ?? InMemoryInstitutionRepository();

  final InstitutionRepository _institution;
  final Map<String, Medicine> _medicines = {};
  final List<StockMovement> _movements = [];
  final Map<String, Prescription> _prescriptions = {};

  @override
  Future<void> saveMedicine(Medicine medicine) async => _medicines[medicine.id] = medicine;

  @override
  Future<List<Medicine>> getMedicines({bool includeInactive = false}) async =>
      _medicines.values.where((m) => includeInactive || m.active).toList()..sort(_byName);

  @override
  Future<void> addStockMovement(StockMovement movement) async {
    if (_movements.any((m) => m.id == movement.id)) throw StateError('Movement ${movement.id} already recorded');
    _movements.add(movement);
  }

  @override
  Future<Map<String, int>> getStock() async {
    final stock = <String, int>{};
    for (final m in _movements) {
      stock[m.medicineId] = (stock[m.medicineId] ?? 0) + m.quantity;
    }
    return stock;
  }

  @override
  Future<List<StockMovement>> getMovements(String medicineId) async =>
      _movements.where((m) => m.medicineId == medicineId).toList().reversed.toList();

  @override
  Future<void> savePrescription(Prescription prescription) async {
    if (_prescriptions[prescription.id]?.isDispensed ?? false) {
      throw StateError('Prescription ${prescription.id} was dispensed');
    }
    _prescriptions[prescription.id] = prescription;
  }

  @override
  Future<List<Prescription>> getPrescriptions({String? personId}) async => _prescriptions.values
      .where((p) => personId == null || p.personId == personId)
      .toList()
    ..sort((a, b) => b.issuedAt.compareTo(a.issuedAt));

  @override
  Future<Prescription?> getPrescription(String id) async => _prescriptions[id];

  @override
  Future<void> dispense({
    required String prescriptionId,
    required List<DispenseLine> lines,
    required DateTime at,
    required String Function(DispenseLine line) movementId,
    Charge? charge,
  }) async {
    final prescription = _prescriptions[prescriptionId];
    if (prescription == null) throw StateError('Prescription $prescriptionId not found');
    if (prescription.isDispensed) throw StateError('Prescription $prescriptionId was dispensed');
    final stock = await getStock();
    final wanted = <String, int>{};
    for (final line in lines) {
      wanted[line.medicine.id] = (wanted[line.medicine.id] ?? 0) + line.quantity;
    }
    for (final entry in wanted.entries) {
      final available = stock[entry.key] ?? 0;
      if (available < entry.value) throw InsufficientStockException(entry.key, available, entry.value);
    }
    for (final line in lines) {
      _movements.add(StockMovement(
        id: movementId(line),
        medicineId: line.medicine.id,
        quantity: -line.quantity,
        kind: StockMovementKind.dispensed,
        at: at,
        prescriptionId: prescriptionId,
      ));
    }
    if (charge != null) await _institution.addCharge(charge);
    _prescriptions[prescriptionId] = _withDispensed(prescription, at);
  }
}

Prescription _withDispensed(Prescription p, DateTime at) => Prescription(
      id: p.id,
      personId: p.personId,
      issuedAt: p.issuedAt,
      items: p.items,
      doctor: p.doctor,
      complaints: p.complaints,
      diagnosis: p.diagnosis,
      advice: p.advice,
      followUpOn: p.followUpOn,
      dispensedAt: at,
    );

class SqliteClinicalRepository implements ClinicalRepository {
  SqliteClinicalRepository(this._db);

  final Database _db;

  static Medicine _medicine(Map<String, Object?> row) => Medicine(
        id: row['id']! as String,
        name: row['name']! as String,
        strength: row['strength'] as String?,
        form: MedicineForm.values.byName(row['form']! as String),
        unitPriceMinor: row['unit_price_minor']! as int,
        reorderLevel: row['reorder_level']! as int,
        active: (row['active']! as int) == 1,
      );

  static StockMovement _movement(Map<String, Object?> row) => StockMovement(
        id: row['id']! as String,
        medicineId: row['medicine_id']! as String,
        quantity: row['quantity']! as int,
        kind: StockMovementKind.values.byName(row['kind']! as String),
        at: DateTime.fromMillisecondsSinceEpoch(row['at']! as int),
        note: row['note'] as String?,
        prescriptionId: row['prescription_id'] as String?,
      );

  static Prescription _prescription(Map<String, Object?> row) {
    int? millis(String key) => row[key] as int?;
    DateTime? date(String key) => millis(key) == null ? null : DateTime.fromMillisecondsSinceEpoch(millis(key)!);
    final decoded = jsonDecode(row['items']! as String) as List<Object?>;
    return Prescription(
      id: row['id']! as String,
      personId: row['person_id']! as String,
      issuedAt: DateTime.fromMillisecondsSinceEpoch(row['issued_at']! as int),
      doctor: row['doctor'] as String?,
      complaints: row['complaints'] as String?,
      diagnosis: row['diagnosis'] as String?,
      advice: row['advice'] as String?,
      followUpOn: date('follow_up_on'),
      dispensedAt: date('dispensed_at'),
      items: [
        for (final item in decoded)
          if (item is Map)
            PrescriptionItem(
              medicineName: item['name']! as String,
              medicineId: item['medicineId'] as String?,
              dose: item['dose']! as String,
              days: item['days']! as int,
              instruction: item['instruction'] as String?,
              quantity: item['quantity'] as int?,
            ),
      ],
    );
  }

  static Map<String, Object?> _movementRow(StockMovement m) => {
        'id': m.id,
        'medicine_id': m.medicineId,
        'quantity': m.quantity,
        'kind': m.kind.name,
        'at': m.at.millisecondsSinceEpoch,
        'note': m.note,
        'prescription_id': m.prescriptionId,
      };

  @override
  Future<void> saveMedicine(Medicine medicine) => _db.insert(
        'clinic_medicines',
        {
          'id': medicine.id,
          'name': medicine.name,
          'strength': medicine.strength,
          'form': medicine.form.name,
          'unit_price_minor': medicine.unitPriceMinor,
          'reorder_level': medicine.reorderLevel,
          'active': medicine.active ? 1 : 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<List<Medicine>> getMedicines({bool includeInactive = false}) async {
    final rows = includeInactive
        ? await _db.query('clinic_medicines')
        : await _db.query('clinic_medicines', where: 'active = 1');
    return rows.map(_medicine).toList()..sort(_byName);
  }

  @override
  Future<void> addStockMovement(StockMovement movement) =>
      // Plain insert: a duplicate id fails instead of overwriting history.
      _db.insert('clinic_stock_movements', _movementRow(movement));

  @override
  Future<Map<String, int>> getStock() async {
    final rows = await _db.rawQuery(
      'SELECT medicine_id, SUM(quantity) AS total FROM clinic_stock_movements GROUP BY medicine_id',
    );
    return {for (final r in rows) r['medicine_id']! as String: (r['total']! as num).toInt()};
  }

  @override
  Future<List<StockMovement>> getMovements(String medicineId) async {
    final rows = await _db.query(
      'clinic_stock_movements',
      where: 'medicine_id = ?',
      whereArgs: [medicineId],
      orderBy: 'at DESC, rowid DESC',
    );
    return rows.map(_movement).toList();
  }

  Map<String, Object?> _prescriptionRow(Prescription p) => {
        'id': p.id,
        'person_id': p.personId,
        'issued_at': p.issuedAt.millisecondsSinceEpoch,
        'doctor': p.doctor,
        'complaints': p.complaints,
        'diagnosis': p.diagnosis,
        'advice': p.advice,
        'follow_up_on': p.followUpOn?.millisecondsSinceEpoch,
        'dispensed_at': p.dispensedAt?.millisecondsSinceEpoch,
        'items': jsonEncode([
          for (final i in p.items)
            {
              'name': i.medicineName,
              'medicineId': i.medicineId,
              'dose': i.dose,
              'days': i.days,
              'instruction': i.instruction,
              'quantity': i.quantity,
            },
        ]),
      };

  @override
  Future<void> savePrescription(Prescription prescription) => _db.transaction((txn) async {
        final existing = await txn.query(
          'clinic_prescriptions',
          columns: ['dispensed_at'],
          where: 'id = ?',
          whereArgs: [prescription.id],
        );
        if (existing.isNotEmpty && existing.first['dispensed_at'] != null) {
          throw StateError('Prescription ${prescription.id} was dispensed');
        }
        await txn.insert('clinic_prescriptions', _prescriptionRow(prescription),
            conflictAlgorithm: ConflictAlgorithm.replace);
      });

  @override
  Future<List<Prescription>> getPrescriptions({String? personId}) async {
    final rows = personId == null
        ? await _db.query('clinic_prescriptions', orderBy: 'issued_at DESC')
        : await _db.query('clinic_prescriptions',
            where: 'person_id = ?', whereArgs: [personId], orderBy: 'issued_at DESC');
    return rows.map(_prescription).toList();
  }

  @override
  Future<Prescription?> getPrescription(String id) async {
    final rows = await _db.query('clinic_prescriptions', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _prescription(rows.first);
  }

  @override
  Future<void> dispense({
    required String prescriptionId,
    required List<DispenseLine> lines,
    required DateTime at,
    required String Function(DispenseLine line) movementId,
    Charge? charge,
  }) =>
      _db.transaction((txn) async {
        final rows = await txn.query('clinic_prescriptions', where: 'id = ?', whereArgs: [prescriptionId]);
        if (rows.isEmpty) throw StateError('Prescription $prescriptionId not found');
        if (rows.first['dispensed_at'] != null) throw StateError('Prescription $prescriptionId was dispensed');
        final wanted = <String, int>{};
        for (final line in lines) {
          wanted[line.medicine.id] = (wanted[line.medicine.id] ?? 0) + line.quantity;
        }
        for (final entry in wanted.entries) {
          final sum = await txn.rawQuery(
            'SELECT COALESCE(SUM(quantity), 0) AS total FROM clinic_stock_movements WHERE medicine_id = ?',
            [entry.key],
          );
          final available = (sum.first['total']! as num).toInt();
          if (available < entry.value) throw InsufficientStockException(entry.key, available, entry.value);
        }
        for (final line in lines) {
          await txn.insert(
            'clinic_stock_movements',
            _movementRow(StockMovement(
              id: movementId(line),
              medicineId: line.medicine.id,
              quantity: -line.quantity,
              kind: StockMovementKind.dispensed,
              at: at,
              prescriptionId: prescriptionId,
            )),
          );
        }
        if (charge != null) await txn.insert('inst_charges', SqliteInstitutionRepository.chargeRow(charge));
        await txn.update(
          'clinic_prescriptions',
          {'dispensed_at': at.millisecondsSinceEpoch},
          where: 'id = ?',
          whereArgs: [prescriptionId],
        );
      });
}

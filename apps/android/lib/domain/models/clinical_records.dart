/// Clinic and hospital records beyond patients and appointments:
/// prescriptions, the medicine store and dispensing.
///
/// Stock is never stored as a number to overwrite. It is the sum of
/// append-only movements (received, dispensed, adjusted, expired), so every
/// change has a trace.
library;

enum MedicineForm { tablet, capsule, syrup, injection, ointment, drops, other }

class Medicine {
  const Medicine({
    required this.id,
    required this.name,
    required this.form,
    required this.unitPriceMinor,
    this.strength,
    this.reorderLevel = 0,
    this.active = true,
  });

  final String id;

  /// Brand or generic name as the pharmacy writes it.
  final String name;

  /// For example `500 mg` or `5 ml`.
  final String? strength;
  final MedicineForm form;

  /// Selling price of one unit (tablet, bottle...).
  final int unitPriceMinor;

  /// Stock at or below this level is shown as running low.
  final int reorderLevel;
  final bool active;

  String get label => strength == null || strength!.isEmpty ? name : '$name $strength';
}

enum StockMovementKind { received, dispensed, adjusted, expired }

class StockMovement {
  const StockMovement({
    required this.id,
    required this.medicineId,
    required this.quantity,
    required this.kind,
    required this.at,
    this.note,
    this.prescriptionId,
  });

  final String id;
  final String medicineId;

  /// Positive adds to stock, negative removes it.
  final int quantity;
  final StockMovementKind kind;
  final DateTime at;
  final String? note;
  final String? prescriptionId;
}

/// One line of a prescription, e.g. Napa 500 mg, 1+0+1, 5 days, after meal.
class PrescriptionItem {
  const PrescriptionItem({
    required this.medicineName,
    required this.dose,
    required this.days,
    this.medicineId,
    this.instruction,
    this.quantity,
  });

  final String medicineName;

  /// Linked when the medicine is in this store, so it can be dispensed.
  final String? medicineId;

  /// Morning + noon + night, written the usual way: `1+0+1`.
  final String dose;
  final int days;
  final String? instruction;

  /// Units to dispense; worked out from the dose when not given.
  final int? quantity;

  /// Units for the whole course from a `1+0+1` style dose, or null when the
  /// dose is not written that way.
  int? get courseQuantity {
    if (quantity != null) return quantity;
    final parts = dose.split('+');
    if (parts.length < 2) return null;
    var perDay = 0.0;
    for (final part in parts) {
      final value = double.tryParse(part.trim().replaceAll('½', '.5'));
      if (value == null || value < 0) return null;
      perDay += value;
    }
    final total = (perDay * days).ceil();
    return total > 0 ? total : null;
  }
}

class Prescription {
  const Prescription({
    required this.id,
    required this.personId,
    required this.issuedAt,
    required this.items,
    this.doctor,
    this.complaints,
    this.diagnosis,
    this.advice,
    this.followUpOn,
    this.dispensedAt,
  });

  final String id;

  /// The patient.
  final String personId;
  final DateTime issuedAt;
  final List<PrescriptionItem> items;
  final String? doctor;
  final String? complaints;
  final String? diagnosis;
  final String? advice;
  final DateTime? followUpOn;

  /// Set once the medicines were handed over from this store.
  final DateTime? dispensedAt;

  bool get isDispensed => dispensedAt != null;
}

/// One medicine to hand over when dispensing a prescription.
class DispenseLine {
  const DispenseLine({required this.medicine, required this.quantity}) : assert(quantity > 0);

  final Medicine medicine;
  final int quantity;

  int get amountMinor => medicine.unitPriceMinor * quantity;
}

/// Thrown when a store does not hold enough of a medicine to dispense.
class InsufficientStockException implements Exception {
  const InsufficientStockException(this.medicineId, this.available, this.requested);

  final String medicineId;
  final int available;
  final int requested;

  @override
  String toString() => 'InsufficientStockException($medicineId: $available < $requested)';
}

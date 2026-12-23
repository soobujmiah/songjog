import '../../data/cash/cash_close_repository.dart';
import '../../data/repositories/business_repository.dart';
import '../../domain/models/cash_close.dart';

/// Where a day's drawer stands before it is counted.
class CashDay {
  const CashDay({
    required this.day,
    required this.suggestedOpeningMinor,
    required this.cashInMinor,
    required this.cashOutMinor,
    this.lastClose,
  });

  final DateTime day;

  /// The last count before this day, carried forward; the owner can change it.
  final int suggestedOpeningMinor;
  final int cashInMinor;
  final int cashOutMinor;

  /// The newest count already saved for this day, if any.
  final CashClose? lastClose;
}

class CashCloseService {
  const CashCloseService({required this.closes, required this.business});

  final CashCloseRepository closes;
  final BusinessRepository business;

  Future<CashDay> dayFor(DateTime when) async {
    final day = cashDay(when);
    final all = await closes.all();
    final earlier = all.where((c) => c.day.isBefore(day));
    final today = all.where((c) => sameDay(c.day, day));
    final moves = cashMovements(await business.getTransactions(), day);
    return CashDay(
      day: day,
      suggestedOpeningMinor: today.isNotEmpty
          ? today.first.openingMinor
          : (earlier.isEmpty ? 0 : earlier.first.countedMinor),
      cashInMinor: moves.cashIn,
      cashOutMinor: moves.cashOut,
      lastClose: today.isEmpty ? null : today.first,
    );
  }

  Future<CashClose> close({
    required DateTime day,
    required int openingMinor,
    required int countedMinor,
    String? note,
    DateTime? now,
  }) async {
    if (openingMinor < 0 || countedMinor < 0) {
      throw ArgumentError('amounts cannot be negative');
    }
    final at = now ?? DateTime.now();
    final moves = cashMovements(await business.getTransactions(), cashDay(day));
    final trimmed = note?.trim();
    final record = CashClose(
      id: 'cash-${at.microsecondsSinceEpoch}',
      day: cashDay(day),
      openingMinor: openingMinor,
      cashInMinor: moves.cashIn,
      cashOutMinor: moves.cashOut,
      countedMinor: countedMinor,
      closedAt: at,
      note: trimmed == null || trimmed.isEmpty ? null : trimmed,
    );
    await closes.add(record);
    return record;
  }

  Future<List<CashClose>> history() async {
    final all = await closes.all();
    final seen = <String>{};
    // The newest count of each day.
    return [
      for (final close in all)
        if (seen.add('${close.day.year}-${close.day.month}-${close.day.day}')) close,
    ];
  }
}

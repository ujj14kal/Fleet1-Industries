import 'package:intl/intl.dart';

/// Works out how a load compares with a truck's capacity.
class TruckLoadStatus {
  final int capacityKg;
  final int loadKg;

  TruckLoadStatus({required this.capacityKg, required double weightKg})
    // Rounded up: 750.5 kg does not fit a 750 kg truck, and pricing refuses it.
    : loadKg = weightKg.ceil();

  /// False when the capacity is missing or zero, so there is nothing to compare.
  bool get hasCapacity => capacityKg > 0;

  bool get isOver => hasCapacity && loadKg > capacityKg;

  String get label {
    if (!hasCapacity) return 'Capacity not listed';
    final kg = NumberFormat.decimalPattern().format(
      (capacityKg - loadKg).abs(),
    );
    // Same words as the TruckCard in the design system.
    if (isOver) return 'Over limit · $kg kg over';
    return 'Under limit · $kg kg spare';
  }
}

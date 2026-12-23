import 'package:fleet1_app/shared/widgets/truck_load_status.dart';
import 'package:flutter_test/flutter_test.dart';

TruckLoadStatus status(int capacityKg, double weightKg) =>
    TruckLoadStatus(capacityKg: capacityKg, weightKg: weightKg);

void main() {
  test('under capacity shows spare weight', () {
    expect(status(2000, 900).isOver, isFalse);
    expect(status(2000, 900).label, 'Under limit · 1,100 kg spare');
  });

  test('over capacity shows extra weight', () {
    expect(status(750, 900).isOver, isTrue);
    expect(status(750, 900).label, 'Over limit · 150 kg over');
  });

  test('a load exactly at capacity fits', () {
    expect(status(1000, 1000).isOver, isFalse);
    expect(status(1000, 1000).label, 'Under limit · 0 kg spare');
  });

  test('zero capacity is not divided by', () {
    expect(status(0, 900).hasCapacity, isFalse);
    expect(status(0, 900).isOver, isFalse);
    expect(status(0, 900).label, 'Capacity not listed');
  });

  test('part of a kilogram over capacity is over', () {
    expect(status(750, 750.5).isOver, isTrue);
    expect(status(750, 750.5).label, 'Over limit · 1 kg over');
  });
}

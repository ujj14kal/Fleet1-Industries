import 'truck_catalogue.dart';

/// Road ministry advisory RT11028/11/2017-MVL of 7 August 2018 (Annexure B),
/// on a government website. The backend keeps the same table.
final kWeightRuleSource = Uri.parse(
  'https://transport.mizoram.gov.in/uploads/attachments/2025/09/547b1dd6a668a385905e7b613d1bb88a/posts-275-advisory-regarding-revision-of-safe-axle.pdf',
);

/// Most a vehicle may weigh in total, with its goods, by number of axles.
const kTruckLimitKg = {2: 18500, 3: 28000, 4: 35000, 5: 46500, 6: 49000};
const kTrailerLimitKg = {3: 30000, 4: 39500, 5: 49000, 6: 55000};

/// What the biggest truck in the catalogue takes. A part load travels on one
/// truck, so it cannot be heavier either.
final int kMaxLoadKg = kTruckCatalogue
    .map((t) => t['cap_kg'] as int)
    .reduce((a, b) => a > b ? a : b);

/// Why [weightKg] cannot go on this truck, or null when it can. The load a
/// truck takes is FLEET1's estimate; only the total weight is the government's.
String? overweightReason(Map<String, dynamic> truck, double weightKg) {
  final capacity = truck['cap_kg'] as int;
  if (weightKg <= capacity) return null;
  final load = weightKg.ceil();
  final axles = truck['axles'] as int;
  final isTrailer = (truck['id'] as String).startsWith('trailer');
  final limit = (isTrailer ? kTrailerLimitKg : kTruckLimitKg)[axles]!;
  return 'This truck takes about ${_kg(capacity)}. Your load is ${_kg(load)}, '
      'which is ${_kg(load - capacity)} over. By government rule a '
      '$axles-axle ${isTrailer ? 'trailer' : 'truck'} may weigh at most '
      '${_kg(limit)} in total, with its goods.';
}

String? partLoadOverweightReason(double weightKg) => weightKg <= kMaxLoadKg
    ? null
    : 'Our biggest truck takes about ${_kg(kMaxLoadKg)}. Your load is '
          '${_kg(weightKg.ceil())}. Split it into smaller bookings. By '
          'government rule even the biggest trailer may weigh at most '
          '${_kg(kTrailerLimitKg[6]!)} in total, with its goods.';

String _kg(int kg) =>
    '${'$kg'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',')} kg';

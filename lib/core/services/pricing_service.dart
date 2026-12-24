import '../../shared/constants/cities.dart';
import '../../shared/constants/truck_catalogue.dart';
import '../../shared/constants/weight_limits.dart';
import '../models/price_quote.dart';

/// PLACEHOLDER RATES. Replace every number here with FLEET1's real rate card
/// (later: load it from the backend, where the admin panel will set it).
class RateCard {
  RateCard._();

  /// FLEET1 charges no GST. The server has the real switch.
  static const int gstPercent = 0;

  /// Full truck: rupees per km, by truck capacity (kg).
  static const Map<int, int> ftlPerKm = {
    5000: 28,
    7000: 32,
    10000: 38,
    12000: 44,
    15000: 50,
    20000: 60,
    25000: 70,
    30000: 80,
  };
  static const int ftlMinimum = 4000;

  /// Part load: rupees per kg, by distance (km).
  static const Map<int, int> ptlPerKg = {250: 4, 750: 6, 1500: 9, 100000: 12};
  static const int ptlMinimum = 500;
  static const int ptlHandlingPerPackage = 10;
}

/// The load is more than the truck may take. [message] says why.
class OverweightError extends ArgumentError {
  OverweightError(String super.message);
}

class PricingService {
  PricingService._();

  static PriceQuote quote({
    required String pickupCity,
    required String deliveryCity,
    required String loadType,
    required double weightKg,
    required int packages,
    String? truckTypeId,
  }) {
    if (weightKg <= 0) throw ArgumentError('Enter the weight.');
    if (packages <= 0) throw ArgumentError('Enter the number of packages.');
    final km = estimatedRoadKm(pickupCity, deliveryCity);

    int freight;
    var handling = 0;
    if (loadType == 'full_load') {
      final truck = kTruckCatalogue.firstWhere(
        (t) => t['id'] == truckTypeId,
        orElse: () => throw ArgumentError('Select a truck type.'),
      );
      final capacity = truck['cap_kg'] as int;
      final reason = overweightReason(truck, weightKg);
      if (reason != null) throw OverweightError(reason);
      freight = _band(RateCard.ftlPerKm, capacity) * km;
      if (freight < RateCard.ftlMinimum) freight = RateCard.ftlMinimum;
    } else {
      final reason = partLoadOverweightReason(weightKg);
      if (reason != null) throw OverweightError(reason);
      freight = (_band(RateCard.ptlPerKg, km) * weightKg).round();
      if (freight < RateCard.ptlMinimum) freight = RateCard.ptlMinimum;
      handling = packages * RateCard.ptlHandlingPerPackage;
    }

    return PriceQuote(
      distanceKm: km,
      freight: freight,
      handling: handling,
      gstPercent: RateCard.gstPercent,
      gst: ((freight + handling) * RateCard.gstPercent / 100).round(),
    );
  }

  /// First band whose upper limit covers [value]; bands are in rising order.
  static int _band(Map<int, int> bands, int value) => bands.entries
      .firstWhere((e) => value <= e.key, orElse: () => bands.entries.last)
      .value;
}

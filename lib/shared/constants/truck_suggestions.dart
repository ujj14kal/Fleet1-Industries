import 'truck_catalogue.dart';

/// A truck of [kTruckCatalogue] and why it is suggested.
typedef TruckSuggestion = ({Map<String, dynamic> truck, String why});

/// The body length in the name of the type: 19 for `open_19ft`.
int truckLengthFt(Map<String, dynamic> truck) =>
    int.parse(RegExp(r'_(\d+)ft$').firstMatch(truck['id'] as String)![1]!);

int _cap(Map<String, dynamic> t) => t['cap_kg'] as int;
bool _closed(Map<String, dynamic> t) =>
    (t['id'] as String).startsWith('container');

/// Full trucks, the smallest first, then the shortest. Equal ones keep the
/// order of the catalogue.
final _bySize = () {
  final list = [
    for (final t in kTruckCatalogue)
      if (t['cat'] == 'full_load') t,
  ].indexed.toList();
  list.sort((a, b) {
    final cap = _cap(a.$2).compareTo(_cap(b.$2));
    if (cap != 0) return cap;
    final long = truckLengthFt(a.$2).compareTo(truckLengthFt(b.$2));
    return long != 0 ? long : a.$1.compareTo(b.$1);
  });
  return [for (final (_, t) in list) t];
}();

/// Up to three trucks that take this weight and this longest piece (0 when it
/// is not known), the best first: the smallest that fits, the smallest with
/// the other kind of body, and one with more room. The web app has the same
/// rules in `web/src/lib/trucks.ts`.
List<TruckSuggestion> suggestTrucks(double weightKg, [int pieceFt = 0]) {
  if (weightKg <= 0) return const [];
  final fits = [
    for (final t in _bySize)
      if (_cap(t) >= weightKg && truckLengthFt(t) >= pieceFt) t,
  ];
  if (fits.isEmpty) return const [];
  final best = fits.first;
  final other = fits.where((t) => _closed(t) != _closed(best)).firstOrNull;
  final roomier = fits
      .where(
        (t) =>
            t != best &&
            t != other &&
            (_cap(t) > _cap(best) || truckLengthFt(t) > truckLengthFt(best)),
      )
      .firstOrNull;
  return [
    (truck: best, why: 'The smallest truck that fits your load'),
    if (other != null)
      (
        truck: other,
        why: _closed(other)
            ? 'Closed body, keeps off rain and dust'
            : 'Open body, easy to load from the side or top',
      ),
    if (roomier != null) (truck: roomier, why: 'More room if your load grows'),
  ];
}

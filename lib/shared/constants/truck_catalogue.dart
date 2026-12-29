/// Mirrors the web TRUCK_CATALOGUE exactly.
/// `cap_kg` is FLEET1's estimate of the load and `axles` the usual number for
/// this type; neither is a government figure (see weight_limits.dart).
/// [img] paths match the PNG files copied from Fleet-1/trucks/.
const List<Map<String, dynamic>> kTruckCatalogue = [
  {
    'id': 'tata_ace_7ft',
    'name': 'Tata Ace · 7ft',
    'cap_kg': 750,
    'axles': 2,
    'cat': 'part_load',
    'img': 'assets/images/tata_ace.webp',
  },
  {
    'id': 'bolero_8ft',
    'name': 'Bolero · 8ft',
    'cap_kg': 1000,
    'axles': 2,
    'cat': 'part_load',
    'img': 'assets/images/bolero.webp',
  },
  {
    'id': 'open_10ft',
    'name': 'Open · 10ft',
    'cap_kg': 2000,
    'axles': 2,
    'cat': 'part_load',
    'img': 'assets/images/open_small.webp',
  },
  {
    'id': 'open_14ft',
    'name': 'Open · 14ft',
    'cap_kg': 4000,
    'axles': 2,
    'cat': 'part_load',
    'img': 'assets/images/open_medium.webp',
  },
  {
    'id': 'container_10ft',
    'name': 'Container · 10ft',
    'cap_kg': 2000,
    'axles': 2,
    'cat': 'part_load',
    'img': 'assets/images/container_small.webp',
  },
  {
    'id': 'open_17ft',
    'name': 'Open · 17ft',
    'cap_kg': 7000,
    'axles': 2,
    'cat': 'full_load',
    'img': 'assets/images/open_large.webp',
  },
  {
    'id': 'open_19ft',
    'name': 'Open · 19ft',
    'cap_kg': 9000,
    'axles': 2,
    'cat': 'full_load',
    'img': 'assets/images/open_large.webp',
  },
  {
    'id': 'open_20ft',
    'name': 'Open · 20ft',
    'cap_kg': 10000,
    'axles': 2,
    'cat': 'full_load',
    'img': 'assets/images/open_large.webp',
  },
  {
    'id': 'open_22ft',
    'name': 'Open · 22ft',
    'cap_kg': 12000,
    'axles': 2,
    'cat': 'full_load',
    'img': 'assets/images/open_large.webp',
  },
  {
    'id': 'half_daala_32ft',
    'name': 'Half Daala · 32ft',
    'cap_kg': 15000,
    'axles': 3,
    'cat': 'full_load',
    'img': 'assets/images/daala.webp',
  },
  {
    'id': 'container_14ft',
    'name': 'Container · 14ft',
    'cap_kg': 5000,
    'axles': 2,
    'cat': 'full_load',
    'img': 'assets/images/container_large.webp',
  },
  {
    'id': 'container_17ft',
    'name': 'Container · 17ft',
    'cap_kg': 7000,
    'axles': 2,
    'cat': 'full_load',
    'img': 'assets/images/container_large.webp',
  },
  {
    'id': 'container_19ft',
    'name': 'Container · 19ft',
    'cap_kg': 9000,
    'axles': 2,
    'cat': 'full_load',
    'img': 'assets/images/container_large.webp',
  },
  {
    'id': 'container_20ft',
    'name': 'Container · 20ft',
    'cap_kg': 10000,
    'axles': 2,
    'cat': 'full_load',
    'img': 'assets/images/container_large.webp',
  },
  {
    'id': 'container_22ft',
    'name': 'Container · 22ft',
    'cap_kg': 12000,
    'axles': 2,
    'cat': 'full_load',
    'img': 'assets/images/container_large.webp',
  },
  {
    'id': 'container_32ft',
    'name': 'Container · 32ft',
    'cap_kg': 20000,
    'axles': 3,
    'cat': 'full_load',
    'img': 'assets/images/container_large.webp',
  },
  {
    'id': 'trailer_20ft',
    'name': 'Trailer · 20ft',
    'cap_kg': 15000,
    'axles': 3,
    'cat': 'full_load',
    'img': 'assets/images/trailer.webp',
  },
  {
    'id': 'trailer_22ft',
    'name': 'Trailer · 22ft',
    'cap_kg': 18000,
    'axles': 3,
    'cat': 'full_load',
    'img': 'assets/images/trailer.webp',
  },
  {
    'id': 'trailer_24ft',
    'name': 'Trailer · 24ft',
    'cap_kg': 20000,
    'axles': 4,
    'cat': 'full_load',
    'img': 'assets/images/trailer.webp',
  },
  {
    'id': 'trailer_28ft',
    'name': 'Trailer · 28ft',
    'cap_kg': 25000,
    'axles': 4,
    'cat': 'full_load',
    'img': 'assets/images/trailer.webp',
  },
  {
    'id': 'trailer_32ft',
    'name': 'Trailer · 32ft',
    'cap_kg': 30000,
    'axles': 5,
    'cat': 'full_load',
    'img': 'assets/images/trailer.webp',
  },
];

const double kFullLoadThresholdKg = 5000;

/// Returns the image asset path for any truck_type string from Supabase.
String truckImage(String? truckType) {
  if (truckType == null) return 'assets/images/open_large.webp';
  final match = kTruckCatalogue.firstWhere(
    (t) => t['id'] == truckType,
    orElse: () => <String, dynamic>{},
  );
  return (match['img'] as String?) ?? 'assets/images/open_large.webp';
}

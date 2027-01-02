/// Mirrors the web TRUCK_CATALOGUE exactly.
/// `cap_kg` is FLEET1's estimate of the load and `axles` the usual number for
/// this type; neither is a government figure (see weight_limits.dart).
const List<Map<String, dynamic>> kTruckCatalogue = [
  {
    'id': 'tata_ace_7ft',
    'name': 'Tata Ace · 7ft',
    'cap_kg': 600,
    'axles': 2,
    'cat': 'part_load',
  },
  {
    'id': 'bolero_8ft',
    'name': 'Bolero · 8ft',
    'cap_kg': 1000,
    'axles': 2,
    'cat': 'part_load',
  },
  {
    'id': 'open_10ft',
    'name': 'Open · 10ft',
    'cap_kg': 1250,
    'axles': 2,
    'cat': 'part_load',
  },
  {
    'id': 'open_14ft',
    'name': 'Open · 14ft',
    'cap_kg': 3000,
    'axles': 2,
    'cat': 'part_load',
  },
  {
    'id': 'container_10ft',
    'name': 'Container · 10ft',
    'cap_kg': 1000,
    'axles': 2,
    'cat': 'part_load',
  },
  {
    'id': 'open_17ft',
    'name': 'Open · 17ft',
    'cap_kg': 3500,
    'axles': 2,
    'cat': 'full_load',
  },
  {
    'id': 'open_19ft',
    'name': 'Open · 19ft',
    'cap_kg': 7000,
    'axles': 2,
    'cat': 'full_load',
  },
  {
    'id': 'open_20ft',
    'name': 'Open · 20ft',
    'cap_kg': 7000,
    'axles': 2,
    'cat': 'full_load',
  },
  {
    'id': 'open_22ft',
    'name': 'Open · 22ft',
    'cap_kg': 7000,
    'axles': 2,
    'cat': 'full_load',
  },
  {
    'id': 'half_daala_32ft',
    'name': 'Half Daala · 32ft',
    'cap_kg': 15000,
    'axles': 3,
    'cat': 'full_load',
  },
  {
    'id': 'container_14ft',
    'name': 'Container · 14ft',
    'cap_kg': 3000,
    'axles': 2,
    'cat': 'full_load',
  },
  {
    'id': 'container_17ft',
    'name': 'Container · 17ft',
    'cap_kg': 3000,
    'axles': 2,
    'cat': 'full_load',
  },
  {
    'id': 'container_19ft',
    'name': 'Container · 19ft',
    'cap_kg': 5000,
    'axles': 2,
    'cat': 'full_load',
  },
  {
    'id': 'container_20ft',
    'name': 'Container · 20ft',
    'cap_kg': 5000,
    'axles': 2,
    'cat': 'full_load',
  },
  {
    'id': 'container_22ft',
    'name': 'Container · 22ft',
    'cap_kg': 5000,
    'axles': 2,
    'cat': 'full_load',
  },
  {
    'id': 'container_32ft',
    'name': 'Container · 32ft',
    'cap_kg': 15000,
    'axles': 3,
    'cat': 'full_load',
  },
  {
    'id': 'trailer_20ft',
    'name': 'Trailer · 20ft',
    'cap_kg': 15000,
    'axles': 3,
    'cat': 'full_load',
  },
  {
    'id': 'trailer_22ft',
    'name': 'Trailer · 22ft',
    'cap_kg': 18000,
    'axles': 3,
    'cat': 'full_load',
  },
  {
    'id': 'trailer_24ft',
    'name': 'Trailer · 24ft',
    'cap_kg': 20000,
    'axles': 4,
    'cat': 'full_load',
  },
  {
    'id': 'trailer_28ft',
    'name': 'Trailer · 28ft',
    'cap_kg': 25000,
    'axles': 4,
    'cat': 'full_load',
  },
  {
    'id': 'trailer_32ft',
    'name': 'Trailer · 32ft',
    'cap_kg': 30000,
    'axles': 5,
    'cat': 'full_load',
  },
];

const double kFullLoadThresholdKg = 5000;

/// The picture of a truck type, the same one as on quotations, the website and
/// the web app. A type that is not in the list gets a usual open truck.
String truckImage(String? truckType) {
  final known = kTruckCatalogue.any((t) => t['id'] == truckType);
  return 'assets/images/${known ? truckType : 'open_22ft'}.webp';
}

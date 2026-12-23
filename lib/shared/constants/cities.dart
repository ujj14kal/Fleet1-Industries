import 'package:latlong2/latlong.dart';

class CityInfo {
  final String state;
  final LatLng position;
  const CityInfo(this.state, this.position);
}

/// Cities FLEET1 serves, with approximate city-centre coordinates.
const Map<String, CityInfo> kCities = {
  'Agra': CityInfo('Uttar Pradesh', LatLng(27.18, 78.01)),
  'Ahmedabad': CityInfo('Gujarat', LatLng(23.02, 72.57)),
  'Ajmer': CityInfo('Rajasthan', LatLng(26.45, 74.64)),
  'Amritsar': CityInfo('Punjab', LatLng(31.63, 74.87)),
  'Bengaluru': CityInfo('Karnataka', LatLng(12.97, 77.59)),
  'Bhopal': CityInfo('Madhya Pradesh', LatLng(23.26, 77.41)),
  'Chandigarh': CityInfo('Chandigarh', LatLng(30.73, 76.78)),
  'Chennai': CityInfo('Tamil Nadu', LatLng(13.08, 80.27)),
  'Coimbatore': CityInfo('Tamil Nadu', LatLng(11.02, 76.96)),
  'Dehradun': CityInfo('Uttarakhand', LatLng(30.32, 78.03)),
  'Delhi': CityInfo('Delhi', LatLng(28.61, 77.21)),
  'Gurgaon': CityInfo('Haryana', LatLng(28.46, 77.03)),
  'Guwahati': CityInfo('Assam', LatLng(26.14, 91.74)),
  'Hyderabad': CityInfo('Telangana', LatLng(17.39, 78.49)),
  'Indore': CityInfo('Madhya Pradesh', LatLng(22.72, 75.86)),
  'Jaipur': CityInfo('Rajasthan', LatLng(26.91, 75.79)),
  'Jodhpur': CityInfo('Rajasthan', LatLng(26.24, 73.02)),
  'Kanpur': CityInfo('Uttar Pradesh', LatLng(26.45, 80.33)),
  'Kochi': CityInfo('Kerala', LatLng(9.93, 76.27)),
  'Kolkata': CityInfo('West Bengal', LatLng(22.57, 88.36)),
  'Lucknow': CityInfo('Uttar Pradesh', LatLng(26.85, 80.95)),
  'Ludhiana': CityInfo('Punjab', LatLng(30.90, 75.86)),
  'Mumbai': CityInfo('Maharashtra', LatLng(19.08, 72.88)),
  'Nagpur': CityInfo('Maharashtra', LatLng(21.15, 79.09)),
  'Nashik': CityInfo('Maharashtra', LatLng(20.00, 73.79)),
  'Noida': CityInfo('Uttar Pradesh', LatLng(28.54, 77.39)),
  'Patna': CityInfo('Bihar', LatLng(25.59, 85.14)),
  'Pune': CityInfo('Maharashtra', LatLng(18.52, 73.86)),
  'Raipur': CityInfo('Chhattisgarh', LatLng(21.25, 81.63)),
  'Rajkot': CityInfo('Gujarat', LatLng(22.30, 70.80)),
  'Surat': CityInfo('Gujarat', LatLng(21.17, 72.83)),
  'Vadodara': CityInfo('Gujarat', LatLng(22.31, 73.18)),
  'Varanasi': CityInfo('Uttar Pradesh', LatLng(25.32, 82.97)),
  'Visakhapatnam': CityInfo('Andhra Pradesh', LatLng(17.69, 83.22)),
};

/// Estimated road distance: straight line plus 25%, never below 25 km.
int estimatedRoadKm(String from, String to) {
  final a = kCities[from], b = kCities[to];
  if (a == null || b == null) {
    throw ArgumentError('No route available for $from to $to');
  }
  final km =
      const Distance().as(LengthUnit.Meter, a.position, b.position) / 1000;
  final road = (km * 1.25).round();
  return road < 25 ? 25 : road;
}
